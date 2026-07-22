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

  /// Validates if the string matches a valid number plate format.
  bool isValidPlate(String plate) {
    // Basic length check for a typical Indian plate
    if (plate.length < 6 || plate.length > 11) return false;
    
    // Indian number plate regex: 2 Letters, 1-2 digits, 0-3 letters, 4 digits
    final RegExp plateRegex = RegExp(r'^[A-Z]{2}[0-9]{1,2}[A-Z]{0,3}[0-9]{4}$');
    return plateRegex.hasMatch(plate);
  }

  /// Cleans the OCR string and extracts the actual number plate.
  String? cleanPlateNumber(String input) {
    String cleaned = input.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    
    // Often OCR reads 'IND' on Indian plates. Strip it if it's at the beginning.
    if (cleaned.startsWith('IND')) {
      cleaned = cleaned.substring(3);
    }
    
    // Attempt to fix common OCR mistakes based on position
    if (cleaned.length >= 2) {
      // First two chars should be letters (State code)
      String stateCode = cleaned.substring(0, 2)
          .replaceAll('0', 'O')
          .replaceAll('1', 'I')
          .replaceAll('5', 'S')
          .replaceAll('8', 'B');
      cleaned = stateCode + cleaned.substring(2);
    }

    // Attempt to extract the plate using a regex if there's trailing garbage
    final RegExp extractRegex = RegExp(r'[A-Z]{2}[0-9]{1,2}[A-Z]{0,3}[0-9]{4}');
    final match = extractRegex.firstMatch(cleaned);
    
    if (match != null) {
      return match.group(0)!;
    }
    
    // If it doesn't match perfectly, just return the cleaned string 
    // It might still fail isValidPlate, which is intended.
    return cleaned;
  }
}
