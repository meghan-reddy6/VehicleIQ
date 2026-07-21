import '../../models/detection_result.dart';
import 'package:camera/camera.dart';

abstract class ModelAdapter {
  /// Loads the underlying model.
  Future<void> loadModel();

  /// Unloads the model and frees resources.
  Future<void> dispose();

  /// Runs inference on the given frame and returns the best detection result.
  Future<DetectionResult?> detect(CameraImage image);
}
