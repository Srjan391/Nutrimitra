import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

class ClassifierUnavailable implements Exception {
  const ClassifierUnavailable();

  @override
  String toString() => "The dish recognition model isn't installed in this build.";
}

/// On-device MobileNetV2 dish classifier (TensorFlow Lite).
///
/// The model and its class list come from ml/train_dish_classifier.py, copied to assets/models/.
/// The model contains its own preprocessing, so it takes raw RGB values 0–255 at 224×224.
class DishClassifier {
  static const modelAsset = 'assets/models/dish_classifier.tflite';
  static const labelsAsset = 'assets/models/labels.txt';
  static const inputSize = 224;

  Interpreter? _interpreter;
  List<String> _labels = const [];

  Future<void> _load() async {
    if (_interpreter != null) return;
    try {
      final labels = await rootBundle.loadString(labelsAsset);
      _labels = [for (final l in labels.split('\n')) if (l.trim().isNotEmpty) l.trim()];
      _interpreter = await Interpreter.fromAsset(modelAsset);
    } on Exception {
      // Asset missing: the model hasn't been trained and copied into the app yet.
      throw const ClassifierUnavailable();
    }
  }

  /// The top 3 dish labels for the photo, best first, with confidences 0–1.
  Future<List<({String label, double confidence})>> classify(File photo) async {
    await _load();
    final bytes = await photo.readAsBytes();
    final input = await Isolate.run(() => _preprocess(bytes));

    final output = [List<double>.filled(_labels.length, 0)];
    _interpreter!.run(input.reshape([1, inputSize, inputSize, 3]), output);

    final scores = output.first;
    final ranked = List.generate(scores.length, (i) => i)..sort((a, b) => scores[b].compareTo(scores[a]));
    return [for (final i in ranked.take(3)) (label: _labels[i], confidence: scores[i])];
  }

  static Float32List _preprocess(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) throw const FormatException("Couldn't read the photo");
    // Centre-crop to a square first so the dish isn't squashed.
    final upright = img.bakeOrientation(decoded);
    final side = upright.width < upright.height ? upright.width : upright.height;
    final square = img.copyCrop(upright,
        x: (upright.width - side) ~/ 2, y: (upright.height - side) ~/ 2, width: side, height: side);
    final resized = img.copyResize(square, width: inputSize, height: inputSize);

    final input = Float32List(inputSize * inputSize * 3);
    var i = 0;
    for (var y = 0; y < inputSize; y++) {
      for (var x = 0; x < inputSize; x++) {
        final p = resized.getPixel(x, y);
        input[i++] = p.r.toDouble();
        input[i++] = p.g.toDouble();
        input[i++] = p.b.toDouble();
      }
    }
    return input;
  }

  void close() => _interpreter?.close();
}
