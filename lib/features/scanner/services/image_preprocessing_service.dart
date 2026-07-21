import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;

final imagePreprocessingServiceProvider = Provider<ImagePreprocessingService>((ref) {
  return ImagePreprocessingService();
});

class ImagePreprocessingService {
  
  /// Preprocesses the CameraImage for TFLite inference.
  Future<List<List<List<double>>>> preprocessForTflite(CameraImage image, int targetWidth, int targetHeight) async {
    // Offload to isolate
    return await compute(_processForTfliteIsolate, {
      'planes': image.planes.map((p) => {
        'bytes': p.bytes,
        'bytesPerRow': p.bytesPerRow,
        'bytesPerPixel': p.bytesPerPixel,
      }).toList(),
      'width': image.width,
      'height': image.height,
      'targetWidth': targetWidth,
      'targetHeight': targetHeight,
    });
  }

  /// Extracts the plate region, crops, enhances contrast, and converts to grayscale.
  Future<Uint8List?> preparePlateForOcr(CameraImage cameraImage, double x, double y, double width, double height) async {
    // Offload to isolate
    return await compute(_processForOcrIsolate, {
      'planes': cameraImage.planes.map((p) => {
        'bytes': p.bytes,
        'bytesPerRow': p.bytesPerRow,
        'bytesPerPixel': p.bytesPerPixel,
      }).toList(),
      'width': cameraImage.width,
      'height': cameraImage.height,
      'x': x.toInt(),
      'y': y.toInt(),
      'cropW': width.toInt(),
      'cropH': height.toInt(),
    });
  }
}

// --- ISOLATE FUNCTIONS ---

List<List<List<double>>> _processForTfliteIsolate(Map<String, dynamic> params) {
  List<dynamic> planes = params['planes'];
  int width = params['width'];
  int height = params['height'];
  int targetWidth = params['targetWidth'];
  int targetHeight = params['targetHeight'];

  img.Image rgbImage = _convertYUV420ToImage(planes, width, height);
  img.Image resized = img.copyResize(rgbImage, width: targetWidth, height: targetHeight);

  // Convert to [1, targetHeight, targetWidth, 3] normalized [0, 1] for YOLO
  List<List<List<double>>> tensor = List.generate(
    targetHeight,
    (y) => List.generate(
      targetWidth,
      (x) {
        final pixel = resized.getPixel(x, y);
        return [
          pixel.r / 255.0,
          pixel.g / 255.0,
          pixel.b / 255.0,
        ];
      },
    ),
  );

  return tensor;
}

Uint8List? _processForOcrIsolate(Map<String, dynamic> params) {
  List<dynamic> planes = params['planes'];
  int width = params['width'];
  int height = params['height'];
  int x = params['x'];
  int y = params['y'];
  int cropW = params['cropW'];
  int cropH = params['cropH'];

  img.Image rgbImage = _convertYUV420ToImage(planes, width, height);
  
  int safeX = x.clamp(0, rgbImage.width - 1);
  int safeY = y.clamp(0, rgbImage.height - 1);
  int safeW = cropW.clamp(1, rgbImage.width - safeX);
  int safeH = cropH.clamp(1, rgbImage.height - safeY);

  img.Image cropped = img.copyCrop(rgbImage, x: safeX, y: safeY, width: safeW, height: safeH);
  img.Image contrastEnhanced = img.adjustColor(cropped, contrast: 1.5);
  img.Image grayscale = img.grayscale(contrastEnhanced);

  return Uint8List.fromList(img.encodeJpg(grayscale));
}

img.Image _convertYUV420ToImage(List<dynamic> planes, int width, int height) {
  final yPlane = planes[0];
  final uPlane = planes[1];
  final vPlane = planes[2];

  final int uvRowStride = uPlane['bytesPerRow'];
  final int uvPixelStride = uPlane['bytesPerPixel'] ?? 1;

  final image = img.Image(width: width, height: height);

  for (int y = 0; y < height; y++) {
    int pY = y * (yPlane['bytesPerRow'] as int);
    int pUV = (y >> 1) * uvRowStride;

    for (int x = 0; x < width; x++) {
      int uvOffset = pUV + (x >> 1) * uvPixelStride;

      final yp = yPlane['bytes'][pY + x];
      final up = uPlane['bytes'][uvOffset];
      final vp = vPlane['bytes'][uvOffset];

      int r = (yp + vp * 1436 / 1024 - 179).round().clamp(0, 255);
      int g = (yp - up * 46549 / 131072 + 44 - vp * 93604 / 131072 + 91).round().clamp(0, 255);
      int b = (yp + up * 1814 / 1024 - 227).round().clamp(0, 255);

      image.setPixelRgb(x, y, r, g, b);
    }
  }
  return image;
}
