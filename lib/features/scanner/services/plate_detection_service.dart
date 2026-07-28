import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:camera/camera.dart';
import '../models/detection_result.dart';
import 'adapters/model_adapter.dart';
import 'adapters/ssd_model_adapter.dart';
import 'adapters/yolo_model_adapter.dart';
import 'image_preprocessing_service.dart';

final plateDetectionServiceProvider = Provider<PlateDetectionService>((ref) {
  final service = PlateDetectionService(ref.read(imagePreprocessingServiceProvider));
  ref.onDispose(() => service.dispose());
  return service;
});

class PlateDetectionService {
  ModelAdapter? _modelAdapter;
  bool _isInitialized = false;
  final ImagePreprocessingService _preprocessingService;

  String _currentModelType = 'ssd';

  PlateDetectionService(this._preprocessingService);

  Future<void> initialize() async {
    if (!_isInitialized) {
      try {
        final configString = await rootBundle.loadString('assets/models/model_config.json');
        final config = jsonDecode(configString);
        
        _currentModelType = config['model_type'] ?? 'ssd';
        
        if (_currentModelType.toLowerCase() == 'yolo') {
          _modelAdapter = YoloModelAdapter(_preprocessingService);
        } else {
          _modelAdapter = SsdModelAdapter(_preprocessingService);
        }
        
        await _modelAdapter!.loadModel();
        _isInitialized = true;
      } catch (e) {
        print("Failed to initialize PlateDetectionService: $e");
      }
    }
  }

  Future<void> switchModel(String modelType) async {
    if (modelType.toLowerCase() == _currentModelType.toLowerCase() && _isInitialized) return;
    
    await dispose();
    _currentModelType = modelType.toLowerCase();
    
    if (_currentModelType == 'yolo') {
      _modelAdapter = YoloModelAdapter(_preprocessingService);
    } else {
      _modelAdapter = SsdModelAdapter(_preprocessingService);
    }
    
    await _modelAdapter!.loadModel();
    _isInitialized = true;
  }

  String get currentModelType => _currentModelType;

  Future<void> dispose() async {
    await _modelAdapter?.dispose();
    _isInitialized = false;
  }

  /// Runs inference on the frame to detect a plate.
  Future<DetectionResult?> detectPlate(CameraImage image) async {
    if (!_isInitialized) await initialize();
    return await _modelAdapter?.detect(image);
  }
}
