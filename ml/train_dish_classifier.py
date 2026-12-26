"""Train the on-device Nepali dish classifier (MobileNetV2 transfer learning) and export it for the app.

Data layout, one folder per dish, folder name = model label (must match ml/../mobile/assets/models/labels.txt
and the dish's "model label" in the admin panel):

    ml/data/momo/IMG_001.jpg
    ml/data/dal_bhat/...
    ...

Run:
    pip install -r ml/requirements.txt
    python ml/train_dish_classifier.py

Outputs:
    mobile/assets/models/dish_classifier.tflite   the model the app loads
    mobile/assets/models/labels.txt               class names, one per line, in output order
    ml/models/report.json                         held-out accuracy (target: 80% top-3)

The exported model takes raw RGB 0–255 at 224×224 and does its own MobileNetV2 scaling, which is what
mobile/lib/services/dish_classifier.dart sends it.
"""

import json
import random
from pathlib import Path

import tensorflow as tf

ROOT = Path(__file__).resolve().parent
DATA_DIR = ROOT / "data"
OUT_DIR = ROOT / "models"
APP_ASSETS = ROOT.parent / "mobile" / "assets" / "models"

IMG_SIZE = 224
BATCH = 32
SEED = 42
SPLIT = (0.70, 0.15, 0.15)  # train / validation / held-out test
HEAD_EPOCHS = 10
FINE_TUNE_EPOCHS = 10
FINE_TUNE_LAYERS = 30
MIN_IMAGES_PER_CLASS = 20
IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".webp"}


def split_files() -> tuple[list[str], dict[str, list[tuple[str, int]]]]:
    classes = sorted(d.name for d in DATA_DIR.iterdir() if d.is_dir())
    if len(classes) < 2:
        raise SystemExit(f"Need at least 2 dish folders in {DATA_DIR}")

    splits = {"train": [], "val": [], "test": []}
    rng = random.Random(SEED)
    for index, name in enumerate(classes):
        files = sorted(str(p) for p in (DATA_DIR / name).iterdir() if p.suffix.lower() in IMAGE_SUFFIXES)
        if len(files) < MIN_IMAGES_PER_CLASS:
            raise SystemExit(f"'{name}' has {len(files)} images; need at least {MIN_IMAGES_PER_CLASS}")
        rng.shuffle(files)
        n_train = int(len(files) * SPLIT[0])
        n_val = int(len(files) * SPLIT[1])
        splits["train"] += [(f, index) for f in files[:n_train]]
        splits["val"] += [(f, index) for f in files[n_train:n_train + n_val]]
        splits["test"] += [(f, index) for f in files[n_train + n_val:]]
    return classes, splits


def load_image(path, label):
    image = tf.io.decode_image(tf.io.read_file(path), channels=3, expand_animations=False)
    # Centre-crop to square then resize, the same as the app does.
    shape = tf.shape(image)
    side = tf.minimum(shape[0], shape[1])
    image = tf.image.resize_with_crop_or_pad(image, side, side)
    image = tf.image.resize(image, (IMG_SIZE, IMG_SIZE))
    return tf.cast(image, tf.float32), label


augment = tf.keras.Sequential([
    tf.keras.layers.RandomFlip("horizontal"),
    tf.keras.layers.RandomRotation(0.08),
    tf.keras.layers.RandomZoom(0.15),
    tf.keras.layers.RandomBrightness(0.15, value_range=(0, 255)),
    tf.keras.layers.RandomContrast(0.15),
])


def dataset(items, training: bool) -> tf.data.Dataset:
    paths, labels = zip(*items)
    ds = tf.data.Dataset.from_tensor_slices((list(paths), list(labels)))
    if training:
        ds = ds.shuffle(len(items), seed=SEED)
    ds = ds.map(load_image, num_parallel_calls=tf.data.AUTOTUNE).batch(BATCH)
    if training:
        # Augment in the input pipeline so the exported model has no random layers.
        ds = ds.map(lambda x, y: (augment(x, training=True), y), num_parallel_calls=tf.data.AUTOTUNE)
    return ds.prefetch(tf.data.AUTOTUNE)


def build_model(num_classes: int) -> tuple[tf.keras.Model, tf.keras.Model]:
    base = tf.keras.applications.MobileNetV2(input_shape=(IMG_SIZE, IMG_SIZE, 3), include_top=False, weights="imagenet")
    base.trainable = False
    inputs = tf.keras.Input((IMG_SIZE, IMG_SIZE, 3))
    x = tf.keras.layers.Rescaling(1 / 127.5, offset=-1)(inputs)  # MobileNetV2 expects [-1, 1]
    x = base(x, training=False)
    x = tf.keras.layers.GlobalAveragePooling2D()(x)
    x = tf.keras.layers.Dropout(0.2)(x)
    outputs = tf.keras.layers.Dense(num_classes, activation="softmax")(x)
    return tf.keras.Model(inputs, outputs), base


def compile_model(model: tf.keras.Model, learning_rate: float) -> None:
    model.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate),
        loss="sparse_categorical_crossentropy",
        metrics=["accuracy", tf.keras.metrics.SparseTopKCategoricalAccuracy(k=3, name="top3")],
    )


def main() -> None:
    classes, splits = split_files()
    print(f"{len(classes)} dishes; train {len(splits['train'])}, val {len(splits['val'])}, test {len(splits['test'])}")
    train, val, test = dataset(splits["train"], True), dataset(splits["val"], False), dataset(splits["test"], False)

    model, base = build_model(len(classes))
    early_stop = tf.keras.callbacks.EarlyStopping(monitor="val_top3", mode="max", patience=3, restore_best_weights=True)

    # 1. Train only the new classification head.
    compile_model(model, 1e-3)
    model.fit(train, validation_data=val, epochs=HEAD_EPOCHS, callbacks=[early_stop])

    # 2. Unfreeze the top of MobileNetV2 and fine-tune with a small learning rate.
    base.trainable = True
    for layer in base.layers[:-FINE_TUNE_LAYERS]:
        layer.trainable = False
    compile_model(model, 1e-5)
    model.fit(train, validation_data=val, epochs=FINE_TUNE_EPOCHS, callbacks=[early_stop])

    _, top1, top3 = model.evaluate(test)
    report = {"classes": len(classes), "test_images": len(splits["test"]), "top1": round(top1, 4), "top3": round(top3, 4),
              "meets_80pct_top3_target": top3 >= 0.80}
    print(json.dumps(report, indent=2))

    OUT_DIR.mkdir(exist_ok=True)
    model.save(OUT_DIR / "dish_classifier.keras")
    (OUT_DIR / "report.json").write_text(json.dumps(report, indent=2))

    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]  # dynamic-range quantisation: ~4x smaller
    APP_ASSETS.mkdir(parents=True, exist_ok=True)
    (APP_ASSETS / "dish_classifier.tflite").write_bytes(converter.convert())
    (APP_ASSETS / "labels.txt").write_text("\n".join(classes) + "\n", encoding="utf-8")
    print(f"Exported to {APP_ASSETS}")


if __name__ == "__main__":
    main()
