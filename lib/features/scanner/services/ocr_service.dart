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

  // List of valid Indian state codes + TG (Telangana new code)
  static const String _stateRegexStr = r'(AP|AR|AS|BR|CG|GA|GJ|HR|HP|JH|KA|KL|MP|MH|MN|ML|MZ|NL|OD|PB|RJ|SK|TN|TS|TG|TR|UP|UK|WB)';
  
  // Standard plate: State (2) + District (2) + Series (0-2) + Number (1-4)
  static const String _standardPlateRegexStr = _stateRegexStr + r'[0-9]{2}[A-Z]{0,2}[0-9]{1,4}';
  
  // Bharat Series: Year (2) + BH + Number (4) + Letters (1-2)
  static const String _bhSeriesRegexStr = r'[0-9]{2}BH[0-9]{4}[A-Z]{1,2}';
  
  /// Validates if the string matches a valid number plate format.
  bool isValidPlate(String plate) {
    if (plate.length < 4 || plate.length > 11) return false;
    
    final RegExp exactPlateRegex = RegExp('^($_standardPlateRegexStr|$_bhSeriesRegexStr)\$');
    return exactPlateRegex.hasMatch(plate);
  }

  /// Cleans the OCR string and extracts the actual number plate.
  String? cleanPlateNumber(String input) {
    String cleaned = input.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    
    if (cleaned.startsWith('IND')) {
      cleaned = cleaned.substring(3);
    }
    
    // Detect if this is likely a BH series plate
    bool isLikelyBH = cleaned.length >= 4 && (
      cleaned.substring(2, 4) == 'BH' || 
      cleaned.substring(2, 4) == '8H' || 
      cleaned.substring(2, 4) == 'B4' || 
      cleaned.substring(2, 4) == '84' ||
      RegExp(r'^[0-9OISBGZ]{2}BH').hasMatch(cleaned)
    );

    if (isLikelyBH) {
      // Fix YY (Year) -> digits
      String year = cleaned.substring(0, 2)
          .replaceAll('O', '0')
          .replaceAll('I', '1')
          .replaceAll('S', '5')
          .replaceAll('B', '8')
          .replaceAll('G', '6')
          .replaceAll('Z', '2');
          
      // Force 'BH'
      String series = 'BH';
      
      // Fix NNNN (Numbers) -> digits, and LL (Letters) -> letters
      String rest = cleaned.substring(4);
      if (rest.length >= 4) {
        String numbers = rest.substring(0, 4)
            .replaceAll('O', '0')
            .replaceAll('I', '1')
            .replaceAll('S', '5')
            .replaceAll('B', '8')
            .replaceAll('G', '6')
            .replaceAll('Z', '2');
            
        String letters = rest.substring(4)
            .replaceAll('0', 'O')
            .replaceAll('1', 'I')
            .replaceAll('5', 'S')
            .replaceAll('8', 'B')
            .replaceAll('6', 'G')
            .replaceAll('7', 'T')
            .replaceAll('9', 'G');
            
        cleaned = year + series + numbers + letters;
      } else {
        cleaned = year + series + rest;
      }
    } 
    // Otherwise, assume it's a Standard Plate and fix state/district codes
    else if (cleaned.length >= 2) {
      String stateCode = cleaned.substring(0, 2)
          .replaceAll('0', 'O')
          .replaceAll('1', 'I')
          .replaceAll('5', 'S')
          .replaceAll('8', 'B')
          .replaceAll('6', 'G')
          .replaceAll('C', 'G')
          .replaceAll('7', 'T')
          .replaceAll('9', 'G');
          
      // Fix district code (should be numbers)
      String rest = cleaned.substring(2);
      if (rest.length >= 2) {
        String districtCode = rest.substring(0, 2)
            .replaceAll('O', '0')
            .replaceAll('I', '1')
            .replaceAll('S', '5')
            .replaceAll('B', '8')
            .replaceAll('G', '6')
            .replaceAll('Z', '2');
        cleaned = stateCode + districtCode + rest.substring(2);
      } else {
        cleaned = stateCode + rest;
      }
    }

    final RegExp extractRegex = RegExp('($_standardPlateRegexStr|$_bhSeriesRegexStr)');
    
    // First, try to match normally
    var match = extractRegex.firstMatch(cleaned);
    if (match != null) {
      return match.group(0)!;
    }
    
    // Smart State Code Recovery
    // If it didn't match, maybe the first letter was cut off by the 'IND' blue strip.
    // E.g., 'S04FK...' -> 'SO4FK...'. We test prepending common missing letters.
    const List<String> possibleMissingFirstLetters = ['T', 'M', 'A', 'K', 'U', 'H', 'P', 'R', 'G', 'C', 'O', 'N', 'D', 'J', 'S', 'W'];
    
    for (String letter in possibleMissingFirstLetters) {
      String testStr = letter + cleaned;
      var testMatch = extractRegex.firstMatch(testStr);
      // Ensure the match actually starts exactly at the beginning of our test string
      // so we don't accidentally match something deep inside.
      if (testMatch != null && testMatch.start == 0) {
        return testMatch.group(0)!;
      }
    }
    
    // If still no valid state plate found, maybe it's BH series missing the first digit?
    // Hard to guess digits safely without false positives, so we just return cleaned.
    return cleaned;
  }
}
