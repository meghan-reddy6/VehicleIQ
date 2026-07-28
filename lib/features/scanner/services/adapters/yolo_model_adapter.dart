import 'dart:convert';
import 'dart:math';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:camera/camera.dart';
import '../../models/detection_result.dart';
import 'model_adapter.dart';
import '../image_preprocessing_service.dart';

class YoloModelAdapter implements ModelAdapter {
  Interpreter? _interpreter;
  IsolateInterpreter? _isolateInterpreter;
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
        bool modelLoaded = false;

        // 1. Try NNAPI (NPU)
        if (Platform.isAndroid && !modelLoaded) {
          try {
            final nnapiOptions = InterpreterOptions()..threads = 4;
            nnapiOptions.useNnApiForAndroid = true;
            _interpreter = await Interpreter.fromAsset('assets/models/plate_detector.tflite', options: nnapiOptions);
            modelLoaded = true;
            print('Successfully loaded model using NNAPI (NPU).');
          } catch (e) {
            print('NNAPI (NPU) Failed: $e');
          }
        }

        // 2. Try GPU Delegate V2
        if (!modelLoaded) {
          try {
            final gpuOptions = InterpreterOptions()..threads = 4;
            if (Platform.isAndroid) {
              gpuOptions.addDelegate(GpuDelegateV2(
                options: GpuDelegateOptionsV2(
                  isPrecisionLossAllowed: true, // Allow precision loss for speed/compatibility
                ),
              ));
            } else if (Platform.isIOS) {
              gpuOptions.addDelegate(GpuDelegate());
            }
            _interpreter = await Interpreter.fromAsset('assets/models/plate_detector.tflite', options: gpuOptions);
            modelLoaded = true;
            print('Successfully loaded model using GPU Delegate.');
          } catch (e) {
            print('GPU Delegate Failed: $e');
          }
        }

        // 3. Try XNNPack CPU Delegate
        if (!modelLoaded) {
          try {
            final xnnOptions = InterpreterOptions()..threads = 4;
            xnnOptions.addDelegate(XNNPackDelegate());
            _interpreter = await Interpreter.fromAsset('assets/models/plate_detector.tflite', options: xnnOptions);
            modelLoaded = true;
            print('Successfully loaded model using XNNPack CPU Delegate.');
          } catch (e) {
            print('XNNPack Delegate Failed: $e');
          }
        }

        // 4. Fallback to Standard CPU
        if (!modelLoaded) {
          final cpuOptions = InterpreterOptions()..threads = 4;
          _interpreter = await Interpreter.fromAsset('assets/models/plate_detector.tflite', options: cpuOptions);
          print('Successfully loaded model using Standard CPU.');
        }
        
        _isolateInterpreter = await IsolateInterpreter.create(address: _interpreter!.address);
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
    _isolateInterpreter = null;
  }

  @override
  Future<DetectionResult?> detect(CameraImage image) async {
    final startTime = DateTime.now().millisecondsSinceEpoch;
    
    if (_interpreter == null) {
      throw Exception("YOLO Model interpreter is not initialized. Ensure the .tflite file exists and is valid.");
    }

    // Dynamically check what the loaded TFLite model expects (NHWC vs NCHW)
    var inputTensorShape = _interpreter!.getInputTensor(0).shape;
    bool isNCHW = inputTensorShape.length == 4 && inputTensorShape[1] == 3;
    
    // 1. Preprocess (returns flat Float32List instantly)
    final flatInputImage = await _preprocessingService.preprocessForTflite(image, _inputWidth, _inputHeight, isNCHW);
    
    // Reshape locally to avoid Isolate JSON serialization overhead while keeping tflite happy
    int idx = 0;
    Object finalInput;
    if (isNCHW) {
      finalInput = [List.generate(3, (c) => List.generate(_inputHeight, (y) => List.generate(_inputWidth, (x) => flatInputImage[idx++], growable: false), growable: false), growable: false)];
    } else {
      finalInput = [List.generate(_inputHeight, (y) => List.generate(_inputWidth, (x) {
        double r = flatInputImage[idx++];
        double g = flatInputImage[idx++];
        double b = flatInputImage[idx++];
        return [r, g, b];
      }, growable: false), growable: false)];
    }
    
    // 2. Prepare Output Tensor
    // YOLOv11n usually outputs [1, 4 + classes, 8400] for 1 class -> [1, 5, 8400]
    // Or transposed: [1, 8400, 5]
    // We will allocate a flattened array to read safely.
    var outputTensor = _interpreter!.getOutputTensor(0);
    var outputShape = outputTensor.shape; // e.g. [1, 5, 8400] or [1, 8400, 5]
    
    // Allocate exact multidimensional shape for TFLite
    Object output;
    if (outputShape.length == 3) {
      output = List.generate(
        outputShape[0],
        (_) => List.generate(
          outputShape[1],
          (_) => List.filled(outputShape[2], 0.0)
        )
      );
    } else {
      output = List.filled(outputShape.fold(1, (a, b) => a * b as int), 0.0);
    }
    
    // 3. Inference
    await _isolateInterpreter!.run(finalInput, output);

    // Flatten output for the isolate parser
    List<double> flatOutput = [];
    if (output is List<List<List<double>>>) {
      for (var i in output[0]) {
        flatOutput.addAll(i);
      }
    } else {
      flatOutput = output as List<double>;
    }

    // 4. Parse Tensor (Offloaded to Isolate to prevent UI jank)
    // Note: The image is rotated 90 degrees in the preprocessor, so we swap width and height here
    final detection = await compute(_parseYoloOutput, {
      'output': flatOutput,
      'shape': outputShape,
      'confidenceThreshold': _confidenceThreshold,
      'iouThreshold': _iouThreshold,
      'imageWidth': image.height,
      'imageHeight': image.width,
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
      // The YOLOv11n TFLite export is outputting normalized coordinates (0.0 to 1.0)
      double xmin = xC - w / 2;
      double ymin = yC - h / 2;
      double xmax = xC + w / 2;
      double ymax = yC + h / 2;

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
    
    // Scale normalized coordinates to original image dimensions based on letterboxing
    // AI coordinates represent pixels in the normalized 0..1 space of the 640x640 padded square
    double aiX = best['xmin'] * 640.0;
    double aiY = best['ymin'] * 640.0;
    double aiW = (best['xmax'] - best['xmin']) * 640.0;
    double aiH = (best['ymax'] - best['ymin']) * 640.0;

    // Remove the padding offset
    double scale = 640.0 / max(imgW, imgH);
    double newW = imgW * scale;
    double newH = imgH * scale;

    double padX = (640.0 - newW) / 2.0;
    double padY = (640.0 - newH) / 2.0;

    double scaledX = aiX - padX;
    double scaledY = aiY - padY;

    // Scale back to original image
    double realX = scaledX / scale;
    double realY = scaledY / scale;
    double realW = aiW / scale;
    double realH = aiH / scale;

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
