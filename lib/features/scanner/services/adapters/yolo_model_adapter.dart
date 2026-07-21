import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:camera/camera.dart';
import '../../models/detection_result.dart';
import 'model_adapter.dart';
import '../image_preprocessing_service.dart';

class YoloModelAdapter implements ModelAdapter {
  Interpreter? _interpreter;
  final ImagePreprocessingService _preprocessingService;
  
  double _confidenceThreshold = 0.75;
  double _iouThreshold = 0.45;
  int _inputWidth = 320;
  int _inputHeight = 320;

  YoloModelAdapter(this._preprocessingService);

  @override
  Future<void> loadModel() async {
    try {
      final configString = await rootBundle.loadString('assets/models/model_config.json');
      final config = jsonDecode(configString);
      
      _confidenceThreshold = config['confidence_threshold']?.toDouble() ?? 0.75;
      _iouThreshold = config['iou_threshold']?.toDouble() ?? 0.45;
      _inputWidth = config['input_width'] ?? 320;
      _inputHeight = config['input_height'] ?? 320;

      try {
        _interpreter = await Interpreter.fromAsset('assets/models/plate_detector.tflite');
      } catch (e) {
        print("YOLO Model file missing or invalid. Operating in mock mode. Error: $e");
      }
    } catch (e) {
      print("Failed to initialize YOLO Model Adapter: $e");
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
      throw Exception("YOLO Model interpreter is not initialized. Ensure the .tflite file exists and is valid.");
    }

    // 1. Preprocess
    final inputImage = await _preprocessingService.preprocessForTflite(image, _inputWidth, _inputHeight);
    var input = [inputImage];
    
    // 2. Prepare Output Tensor
    // YOLOv8 usually outputs [1, 4 + classes, 8400] for 1 class -> [1, 5, 8400]
    // Or transposed: [1, 8400, 5]
    // We will allocate a flattened array to read safely.
    var outputTensor = _interpreter!.getOutputTensor(0);
    var outputShape = outputTensor.shape; // e.g. [1, 5, 8400] or [1, 8400, 5]
    
    // Allocate exactly the needed elements
    int totalElements = 1;
    for (int s in outputShape) totalElements *= s;
    var output = List.filled(totalElements, 0.0);
    
    // 3. Inference
    _interpreter!.run(input, output);

    // 4. Parse Tensor (Offloaded to Isolate to prevent UI jank)
    final detection = await compute(_parseYoloOutput, {
      'output': output,
      'shape': outputShape,
      'confidenceThreshold': _confidenceThreshold,
      'iouThreshold': _iouThreshold,
      'imageWidth': image.width,
      'imageHeight': image.height,
      'inputWidth': _inputWidth,
      'inputHeight': _inputHeight,
    });

    if (detection != null) {
      final endTime = DateTime.now().millisecondsSinceEpoch;
      return DetectionResult(
        confidence: detection['confidence'],
        x: detection['x'],
        y: detection['y'],
        width: detection['width'],
        height: detection['height'],
        inferenceTimeMs: endTime - startTime,
      );
    }

    return null;
  }
}

// Top-level function for Isolate
Map<String, dynamic>? _parseYoloOutput(Map<String, dynamic> params) {
  List<double> output = params['output'];
  List<int> shape = params['shape'];
  double confThresh = params['confidenceThreshold'];
  double iouThresh = params['iouThreshold'];
  int imgW = params['imageWidth'];
  int imgH = params['imageHeight'];
  int netW = params['inputWidth'];
  int netH = params['inputHeight'];

  bool isTransposed = shape.length == 3 && shape[1] == 5; // [1, 5, 8400]
  int numBoxes = isTransposed ? shape[2] : shape[1]; // typically 8400

  List<Map<String, dynamic>> boxes = [];

  for (int i = 0; i < numBoxes; i++) {
    double xC, yC, w, h, conf;
    if (isTransposed) {
      // format: [1, 5, 8400]
      xC = output[0 * numBoxes + i];
      yC = output[1 * numBoxes + i];
      w = output[2 * numBoxes + i];
      h = output[3 * numBoxes + i];
      conf = output[4 * numBoxes + i];
    } else {
      // format: [1, 8400, 5]
      xC = output[i * 5 + 0];
      yC = output[i * 5 + 1];
      w = output[i * 5 + 2];
      h = output[i * 5 + 3];
      conf = output[i * 5 + 4];
    }

    if (conf >= confThresh) {
      // Convert center-x, center-y, w, h to xmin, ymin, xmax, ymax (normalized)
      double xmin = (xC - w / 2) / netW;
      double ymin = (yC - h / 2) / netH;
      double xmax = (xC + w / 2) / netW;
      double ymax = (yC + h / 2) / netH;

      boxes.add({
        'xmin': xmin, 'ymin': ymin, 'xmax': xmax, 'ymax': ymax, 'conf': conf
      });
    }
  }

  if (boxes.isEmpty) return null;

  // Non-Maximum Suppression (NMS)
  boxes.sort((a, b) => b['conf'].compareTo(a['conf']));
  List<Map<String, dynamic>> nmsBoxes = [];

  for (var box in boxes) {
    bool keep = true;
    for (var nmsBox in nmsBoxes) {
      if (_calculateIou(box, nmsBox) > iouThresh) {
        keep = false;
        break;
      }
    }
    if (keep) nmsBoxes.add(box);
  }

  if (nmsBoxes.isNotEmpty) {
    var best = nmsBoxes.first;
    
    // Scale normalized coordinates to original image dimensions
    double realX = best['xmin'] * imgW;
    double realY = best['ymin'] * imgH;
    double realW = (best['xmax'] - best['xmin']) * imgW;
    double realH = (best['ymax'] - best['ymin']) * imgH;

    return {
      'confidence': best['conf'],
      'x': realX,
      'y': realY,
      'width': realW,
      'height': realH,
    };
  }

  return null;
}

double _calculateIou(Map<String, dynamic> b1, Map<String, dynamic> b2) {
  double xA = max(b1['xmin'], b2['xmin']);
  double yA = max(b1['ymin'], b2['ymin']);
  double xB = min(b1['xmax'], b2['xmax']);
  double yB = min(b1['ymax'], b2['ymax']);

  double interArea = max(0, xB - xA) * max(0, yB - yA);
  
  double b1Area = (b1['xmax'] - b1['xmin']) * (b1['ymax'] - b1['ymin']);
  double b2Area = (b2['xmax'] - b2['xmin']) * (b2['ymax'] - b2['ymin']);
  
  return interArea / (b1Area + b2Area - interArea);
}
