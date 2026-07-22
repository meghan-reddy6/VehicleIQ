  import 'dart:math';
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
  Future<List<List<List<double>>>> preprocessForTflite(CameraImage image, int targetWidth, int targetHeight, bool isNCHW) async {
    // Deep copy planes synchronously to avoid use-after-free segfaults when CameraImage is recycled
    final planesCopy = image.planes.map((p) => {
      'bytes': Uint8List.fromList(p.bytes),
      'bytesPerRow': p.bytesPerRow,
      'bytesPerPixel': p.bytesPerPixel,
    }).toList();

    // Offload to isolate
    return await compute(_processForTfliteIsolate, {
      'planes': planesCopy,
      'width': image.width,
      'height': image.height,
      'targetWidth': targetWidth,
      'targetHeight': targetHeight,
      'isNCHW': isNCHW,
    });
  }

  /// Extracts the plate region, crops, enhances contrast, and converts to grayscale.
  Future<Uint8List?> preparePlateForOcr(CameraImage cameraImage, double x, double y, double width, double height) async {
    final planesCopy = cameraImage.planes.map((p) => {
      'bytes': Uint8List.fromList(p.bytes),
      'bytesPerRow': p.bytesPerRow,
      'bytesPerPixel': p.bytesPerPixel,
    }).toList();

    // Offload to isolate
    return await compute(_processForOcrIsolate, {
      'planes': planesCopy,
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
  bool isNCHW = params['isNCHW'] ?? false;

  img.Image rgbImage = _convertToImage(planes, width, height);
  img.Image rotatedImage = img.copyRotate(rgbImage, angle: 90);
  
  // Apply YOLO letterboxing
  double scale = targetWidth / max(rotatedImage.width, rotatedImage.height);
  int newW = (rotatedImage.width * scale).round();
  int newH = (rotatedImage.height * scale).round();
  
  img.Image resized = img.copyResize(rotatedImage, width: newW, height: newH);
  img.Image square = img.Image(width: targetWidth, height: targetHeight, numChannels: 3);
  // Fill with standard YOLO grey padding (114, 114, 114)
  for (var p in square) {
    p.r = 114;
    p.g = 114;
    p.b = 114;
  }
  
  int offsetX = (targetWidth - newW) ~/ 2;
  int offsetY = (targetHeight - newH) ~/ 2;
  
  img.compositeImage(square, resized, dstX: offsetX, dstY: offsetY);

  final bytes = square.getBytes(order: img.ChannelOrder.rgb);

  if (isNCHW) {
    // [3, H, W]
    return List.generate(
      3,
      (c) => List.generate(
        targetHeight,
        (y) {
          var row = Float32List(targetWidth);
          int offset = y * targetWidth * 3 + c;
          for (int x = 0; x < targetWidth; x++) {
            row[x] = bytes[offset] / 255.0;
            offset += 3;
          }
          return row;
        },
        growable: false
      ),
      growable: false
    );
  } else {
    // [H, W, 3]
    return List.generate(
      targetHeight,
      (y) => List.generate(
        targetWidth,
        (x) {
          var px = Float32List(3);
          int offset = (y * targetWidth + x) * 3;
          px[0] = bytes[offset] / 255.0;
          px[1] = bytes[offset + 1] / 255.0;
          px[2] = bytes[offset + 2] / 255.0;
          return px;
        },
        growable: false
      ),
      growable: false
    );
  }
}

Uint8List? _processForOcrIsolate(Map<String, dynamic> params) {
  List<dynamic> planes = params['planes'];
  int width = params['width'];
  int height = params['height'];
  int x = params['x'];
  int y = params['y'];
  int cropW = params['cropW'];
  int cropH = params['cropH'];

  img.Image rgbImage = _convertToImage(planes, width, height);
  img.Image rotatedImage = img.copyRotate(rgbImage, angle: 90);
  
  // Add margin around the plate to improve OCR and ensure it meets 32x32 minimum
  int marginW = (cropW * 0.2).round();
  int marginH = (cropH * 0.5).round();
  
  int targetX = x - marginW;
  int targetY = y - marginH;
  int targetW = cropW + marginW * 2;
  int targetH = cropH + marginH * 2;

  if (targetW < 32) {
    targetX -= (32 - targetW) ~/ 2;
    targetW = 32;
  }
  if (targetH < 32) {
    targetY -= (32 - targetH) ~/ 2;
    targetH = 32;
  }

  int safeX = targetX.clamp(0, rotatedImage.width - 32);
  int safeY = targetY.clamp(0, rotatedImage.height - 32);
  int safeW = targetW.clamp(32, rotatedImage.width - safeX);
  int safeH = targetH.clamp(32, rotatedImage.height - safeY);

  img.Image cropped = img.copyCrop(rotatedImage, x: safeX, y: safeY, width: safeW, height: safeH);

  // Return the cropped image directly to ML Kit. ML Kit has its own robust internal 
  // binarization and contrast enhancement for text recognition.
  return Uint8List.fromList(img.encodeJpg(cropped));
}

img.Image _convertToImage(List<dynamic> planes, int width, int height) {
  if (planes.length == 1) {
    // JPEG format
    final bytes = planes[0]['bytes'] as Uint8List;
    return img.decodeJpg(bytes) ?? img.Image(width: width, height: height);
  }

  // YUV420 format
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
