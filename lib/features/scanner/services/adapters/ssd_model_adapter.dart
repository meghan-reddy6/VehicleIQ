import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:camera/camera.dart';
import '../../models/detection_result.dart';
import 'model_adapter.dart';
import '../image_preprocessing_service.dart';

class SsdModelAdapter implements ModelAdapter {
  Interpreter? _interpreter;
  final ImagePreprocessingService _preprocessingService;
  
  double _confidenceThreshold = 0.80;
  int _inputWidth = 300;
  int _inputHeight = 300;

  SsdModelAdapter(this._preprocessingService);

  @override
  Future<void> loadModel() async {
    try {
      // Load config
      final configString = await rootBundle.loadString('assets/models/model_config.json');
      final config = jsonDecode(configString);
      
      _confidenceThreshold = config['confidence_threshold'] ?? 0.80;
      _inputWidth = config['input_width'] ?? 300;
      _inputHeight = config['input_height'] ?? 300;

      // Try loading interpreter
      try {
        _interpreter = await Interpreter.fromAsset('assets/models/plate_detector.tflite');
      } catch (e) {
        print("SSD Model file missing or invalid. Error: $e");
        throw Exception("SSD Model file missing or invalid.");
      }
    } catch (e) {
      print("Failed to initialize SSD Model Adapter: $e");
    }
  }

  @override
  Future<void> dispose() async {
    _interpreter?.close();
    _interpreter = null;
  }

  @override
  Future<DetectionResult?> detect(CameraImage image) async {
    final startTime = DateTime.now().millisecondsSinceEpoch;
    
    if (_interpreter == null) {
      throw Exception("SSD Model interpreter is not initialized. Ensure the .tflite file exists and is valid.");
    }
    // -- Real TFLite Pipeline --
    // 1. Convert YUV to RGB and resize
    var inputTensorShape = _interpreter!.getInputTensor(0).shape;
    bool isNCHW = inputTensorShape.length == 4 && inputTensorShape[1] == 3;
    final inputImage = await _preprocessingService.preprocessForTflite(image, _inputWidth, _inputHeight, isNCHW);
    
    // 2. Prepare I/O Tensors
    var input = [inputImage];
    // SSD models typically output: [1, 10, 4] for locations, [1, 10] for classes, [1, 10] for scores, [1] for count
    var outputLocations = List.filled(1 * 10 * 4, 0.0).reshape([1, 10, 4]);
    var outputClasses = List.filled(1 * 10, 0.0).reshape([1, 10]);
    var outputScores = List.filled(1 * 10, 0.0).reshape([1, 10]);
    var numDetections = List.filled(1, 0.0).reshape([1]);

    Map<int, Object> outputs = {
      0: outputLocations,
      1: outputClasses,
      2: outputScores,
      3: numDetections,
    };

    // 3. Run Inference
    _interpreter!.runForMultipleInputs([input], outputs);

    // 4. Parse Results
    double maxScore = 0.0;
    int maxIndex = -1;
    
    for (int i = 0; i < 10; i++) {
      double score = outputScores[0][i];
      if (score > maxScore && score >= _confidenceThreshold) {
        maxScore = score;
        maxIndex = i;
      }
    }

    if (maxIndex != -1) {
      var location = outputLocations[0][maxIndex];
      // Convert normalized coordinates [ymin, xmin, ymax, xmax] to actual pixels
      // Note: Assuming CameraImage dimensions are accessible or passed
      double ymin = location[0];
      double xmin = location[1];
      double ymax = location[2];
      double xmax = location[3];
      
      final endTime = DateTime.now().millisecondsSinceEpoch;
      
      return DetectionResult(
        confidence: maxScore,
        x: xmin * image.width,
        y: ymin * image.height,
        width: (xmax - xmin) * image.width,
        height: (ymax - ymin) * image.height,
        inferenceTimeMs: endTime - startTime,
      );
    }

    return null;
  }
}
