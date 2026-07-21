import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'dart:typed_data';

final ocrServiceProvider = Provider<OcrService>((ref) {
  final service = OcrService();
  ref.onDispose(() => service.dispose());
  return service;
});

class OcrService {
  final TextRecognizer _textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);

  /// Extracts text from a cropped image byte array.
  Future<String?> extractNumber(Uint8List imageBytes) async {
    try {
      // Write bytes to a temporary file because ML Kit Flutter doesn't natively
      // support parsing a JPG byte array directly from memory without NV21 format.
      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/temp_plate.jpg');
      await file.writeAsBytes(imageBytes);

      final inputImage = InputImage.fromFilePath(file.path);
      final RecognizedText recognizedText = await _textRecognizer.processImage(inputImage);
      
      // Cleanup temp file
      if (await file.exists()) {
        await file.delete();
      }

      String text = recognizedText.text;
      if (text.isEmpty) return null;

      return cleanPlateNumber(text);
    } catch (e) {
      print("OCR Error: $e");
      return null;
    }
  }

  void dispose() {
    _textRecognizer.close();
  }

  /// Cleans the OCR string and applies corrections.
  String cleanPlateNumber(String input) {
    String cleaned = input.toUpperCase().replaceAll(RegExp(r'\s+'), '');
    
    // Replace common OCR mistakes
    cleaned = cleaned.replaceAll('O', '0');
    cleaned = cleaned.replaceAll('I', '1');
    cleaned = cleaned.replaceAll('S', '5');
    
    // Strip non-alphanumeric
    cleaned = cleaned.replaceAll(RegExp(r'[^A-Z0-9]'), '');
    
    return cleaned;
  }

  /// Validates if the string matches a valid number plate format.
  /// Example: 2 letters, 1-2 digits, 1-2 letters, 4 digits (e.g., AP39AB1234)
  bool isValidPlate(String plate) {
    if (plate.length < 6 || plate.length > 10) return false;
    
    // Simple Indian number plate regex: ^[A-Z]{2}[0-9]{1,2}[A-Z]{1,2}[0-9]{4}$
    final RegExp plateRegex = RegExp(r'^[A-Z]{2}[0-9]{1,2}[A-Z]{1,2}[0-9]{4}$');
    return plateRegex.hasMatch(plate);
  }
}
