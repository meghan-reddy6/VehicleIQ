import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:camera/camera.dart';
import 'plate_detection_service.dart';
import 'ocr_service.dart';
import 'image_preprocessing_service.dart';
import '../models/detection_result.dart';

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
  static const int requiredConsecutiveMatches = 1; // Instant read for prototyping

  AIEngine({
    required this.plateDetectionService,
    required this.ocrService,
    required this.preprocessingService,
  });

  /// Processes a single camera frame to detect and read a number plate.
  /// Returns a DetectionResult if a stable plate is found, null otherwise.
  Future<DetectionResult?> processFrame(CameraImage image) async {
    // 1. Detect plate in the frame using TFLite
    DetectionResult? detection = await plateDetectionService.detectPlate(image);
    
    if (detection != null) {
      // 2. Preprocess: Crop and enhance image for OCR
      final croppedBytes = await preprocessingService.preparePlateForOcr(
        image, 
        detection.x, 
        detection.y, 
        detection.width, 
        detection.height
      );
      
      if (croppedBytes != null) {
        // 3. Extract text from the plate using ML Kit OCR
        final ocrStartTime = DateTime.now().millisecondsSinceEpoch;
        final extractedText = await ocrService.extractNumber(croppedBytes);
        final ocrTimeMs = DateTime.now().millisecondsSinceEpoch - ocrStartTime;
        
        if (extractedText != null && ocrService.isValidPlate(extractedText)) {
          // Stability Check
          if (extractedText == _previousPlate) {
            _consecutiveFrames++;
          } else {
            _previousPlate = extractedText;
            _consecutiveFrames = 1;
          }

          if (_consecutiveFrames >= requiredConsecutiveMatches) {
            _consecutiveFrames = 0; // Reset after a successful stable read
            _previousPlate = null;
            
            return detection.copyWith(
              recognizedText: extractedText,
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
