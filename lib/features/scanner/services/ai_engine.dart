import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:camera/camera.dart';
import 'plate_detection_service.dart';
import 'ocr_service.dart';
import 'image_preprocessing_service.dart';
import '../models/detection_result.dart';
import 'package:intl/intl.dart';

final aiEngineProvider = Provider<AIEngine>((ref) {
  return AIEngine(
    plateDetectionService: ref.read(plateDetectionServiceProvider),
    ocrService: ref.read(ocrServiceProvider),
    preprocessingService: ref.read(imagePreprocessingServiceProvider),
  );
});

class AIEngine {
  final PlateDetectionService plateDetectionService;
  final OcrService ocrService;
  final ImagePreprocessingService preprocessingService;
  
  String? _previousPlate;
  int _consecutiveFrames = 0;
  static const int requiredConsecutiveMatches = 2; // Reduced for faster capture

  AIEngine({
    required this.plateDetectionService,
    required this.ocrService,
    required this.preprocessingService,
  });

  int _calculateDistance(String s1, String s2) {
    if (s1 == s2) return 0;
    if (s1.isEmpty) return s2.length;
    if (s2.isEmpty) return s1.length;

    List<int> v0 = List<int>.generate(s2.length + 1, (i) => i);
    List<int> v1 = List<int>.filled(s2.length + 1, 0);

    for (int i = 0; i < s1.length; i++) {
      v1[0] = i + 1;
      for (int j = 0; j < s2.length; j++) {
        int cost = (s1[i] == s2[j]) ? 0 : 1;
        v1[j + 1] = [
          v1[j] + 1,
          v0[j + 1] + 1,
          v0[j] + cost
        ].reduce((curr, next) => curr < next ? curr : next);
      }
      for (int j = 0; j < v0.length; j++) {
        v0[j] = v1[j];
      }
    }
    return v1[s2.length];
  }

  List<String> _knownPlates = [];

  void updateKnownPlates(List<String> plates) {
    _knownPlates = plates;
  }

  int _lastLogTimeMs = 0;

  /// Processes a single camera frame to detect and read a number plate.
  /// Returns a DetectionResult if a stable plate is found, null otherwise.
  Future<DetectionResult?> processFrame(CameraImage image) async {
    final int nowMs = DateTime.now().millisecondsSinceEpoch;
    final bool shouldLog = (nowMs - _lastLogTimeMs) >= 1000;
    if (shouldLog) {
      _lastLogTimeMs = nowMs;
      print('SCANNER_DEBUG: [${DateFormat('HH:mm:ss.SSS').format(DateTime.now())}] Camera detected frame (Auto Mode)');
    }
    
    // 1. Detect plate in the frame using TFLite
    DetectionResult? detection = await plateDetectionService.detectPlate(image);
    
    if (detection != null) {
      if (shouldLog) {
        print('SCANNER_DEBUG: [${DateFormat('HH:mm:ss.SSS').format(DateTime.now())}] AI inference completed (${detection.inferenceTimeMs} ms)');
      }
      
      // 2. Preprocess: Crop and enhance image for OCR
      final croppedBytes = await preprocessingService.preparePlateForOcr(
        image, 
        detection.x, 
        detection.y, 
        detection.width, 
        detection.height
      );
      
      if (croppedBytes != null) {
        if (shouldLog) {
          print('SCANNER_DEBUG: [${DateFormat('HH:mm:ss.SSS').format(DateTime.now())}] OCR process started');
        }
        
        // 3. Extract text from the plate using ML Kit OCR
        final ocrStartTime = DateTime.now().millisecondsSinceEpoch;
        final extractedText = await ocrService.extractNumber(croppedBytes);
        final ocrTimeMs = DateTime.now().millisecondsSinceEpoch - ocrStartTime;
        
        if (shouldLog) {
          print('SCANNER_DEBUG: [${DateFormat('HH:mm:ss.SSS').format(DateTime.now())}] OCR process completed ($ocrTimeMs ms)');
        }
        
        if (extractedText != null && ocrService.isValidPlate(extractedText)) {
          
          String snappedText = extractedText;
          // Attempt Database Ground Truth Snapping (Fuzzy Matching)
          if (_knownPlates.isNotEmpty) {
            int minDistance = 999;
            String? bestMatch;
            
            for (String knownPlate in _knownPlates) {
              int dist = _calculateDistance(extractedText, knownPlate);
              if (dist < minDistance) {
                minDistance = dist;
                bestMatch = knownPlate;
              }
            }
            
            // Safely snap only if the best match is extremely close (<= 2 edits)
            // This prevents false positives if multiple fleet vehicles have similar plates.
            if (minDistance > 0 && minDistance <= 2 && bestMatch != null) {
              snappedText = bestMatch;
            }
          }

          // Stability Check using Similarity Matching (Levenshtein Distance)
          if (_previousPlate != null && _calculateDistance(snappedText, _previousPlate!) <= 2) {
            _consecutiveFrames++;
            // If the new text is longer, we might have caught a missed character, so update it.
            if (snappedText.length > _previousPlate!.length) {
              _previousPlate = snappedText;
            }
          } else {
            _previousPlate = snappedText;
            _consecutiveFrames = 1;
          }

          if (_consecutiveFrames >= requiredConsecutiveMatches) {
            _consecutiveFrames = 0; // Reset after a successful stable read
            final resultText = _previousPlate!;
            _previousPlate = null;
            
            return detection.copyWith(
              recognizedText: resultText,
              ocrTimeMs: ocrTimeMs,
            );
          }
        }
      }
    } else {
      // Reset stability counter if no plate found in this frame
      _consecutiveFrames = 0;
    }
    
    // Return detection without recognized text (for drawing bounding box)
    return detection;
  }
}
