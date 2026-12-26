import 'dart:io';

import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'label_parser.dart';

/// Reads a product barcode from a photo with ML Kit, on the device. Null if none was found.
Future<String?> readBarcode(File photo) async {
  final scanner = BarcodeScanner(formats: [
    BarcodeFormat.ean13,
    BarcodeFormat.ean8,
    BarcodeFormat.upca,
    BarcodeFormat.upce,
    BarcodeFormat.code128,
  ]);
  try {
    final barcodes = await scanner.processImage(InputImage.fromFile(photo));
    for (final b in barcodes) {
      final value = b.rawValue?.trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  } finally {
    await scanner.close();
  }
}

/// Reads a nutrition label with ML Kit text recognition v2. The Devanagari model also reads Latin text,
/// so it handles English, Nepali and mixed labels.
Future<LabelReading> readNutritionLabel(File photo) async {
  final recognizer = TextRecognizer(script: TextRecognitionScript.devanagiri);
  try {
    final text = await recognizer.processImage(InputImage.fromFile(photo));
    final lines = [
      for (final block in text.blocks)
        for (final line in block.lines)
          OcrLine(
            line.text,
            left: line.boundingBox.left,
            top: line.boundingBox.top,
            right: line.boundingBox.right,
            bottom: line.boundingBox.bottom,
          ),
    ];
    return parseLabel(lines);
  } finally {
    await recognizer.close();
  }
}
