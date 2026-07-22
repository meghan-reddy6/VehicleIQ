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

  final yPlane = planes[0];
  final uPlane = planes[1];
  final vPlane = planes[2];
  final int yRowStride = yPlane['bytesPerRow'];
  final int uvRowStride = uPlane['bytesPerRow'];
  final int uvPixelStride = uPlane['bytesPerPixel'] ?? 1;
  final yBytes = yPlane['bytes'] as Uint8List;
  final uBytes = uPlane['bytes'] as Uint8List;
  final vBytes = vPlane['bytes'] as Uint8List;

  int rotW = height;
  int rotH = width;

  double scale = targetWidth / max(rotW, rotH);
  int newW = (rotW * scale).round();
  int newH = (rotH * scale).round();
  
  int offsetX = (targetWidth - newW) ~/ 2;
  int offsetY = (targetHeight - newH) ~/ 2;

  List<List<List<double>>> result;
  if (isNCHW) {
    result = List.generate(3, (c) => List.generate(targetHeight, (y) => Float32List(targetWidth), growable: false), growable: false);
  } else {
    result = List.generate(targetHeight, (y) => List.generate(targetWidth, (x) => Float32List(3), growable: false), growable: false);
  }

  for (int ty = 0; ty < targetHeight; ty++) {
    int imgY = ty - offsetY;
    for (int tx = 0; tx < targetWidth; tx++) {
      int imgX = tx - offsetX;
      double r = 114.0, g = 114.0, b = 114.0; 

      if (imgX >= 0 && imgX < newW && imgY >= 0 && imgY < newH) {
        int rotX = (imgX / scale).floor().clamp(0, rotW - 1);
        int rotY = (imgY / scale).floor().clamp(0, rotH - 1);

        int origX = rotY.clamp(0, width - 1);
        int origY = (height - 1 - rotX).clamp(0, height - 1);

        int pY = origY * yRowStride + origX;
        int pUV = (origY >> 1) * uvRowStride + (origX >> 1) * uvPixelStride;

        int yp = yBytes[pY];
        int up = uBytes[pUV];
        int vp = vBytes[pUV];

        int ri = (yp + vp * 1436 / 1024 - 179).round().clamp(0, 255);
        int gi = (yp - up * 46549 / 131072 + 44 - vp * 93604 / 131072 + 91).round().clamp(0, 255);
        int bi = (yp + up * 1814 / 1024 - 227).round().clamp(0, 255);
        
        r = ri.toDouble();
        g = gi.toDouble();
        b = bi.toDouble();
      }

      if (isNCHW) {
        result[0][ty][tx] = r / 255.0;
        result[1][ty][tx] = g / 255.0;
        result[2][ty][tx] = b / 255.0;
      } else {
        result[ty][tx][0] = r / 255.0;
        result[ty][tx][1] = g / 255.0;
        result[ty][tx][2] = b / 255.0;
      }
    }
  }

  return result;
}

Uint8List? _processForOcrIsolate(Map<String, dynamic> params) {
  List<dynamic> planes = params['planes'];
  int width = params['width'];
  int height = params['height'];
  int x = params['x'];
  int y = params['y'];
  int cropW = params['cropW'];
  int cropH = params['cropH'];

  final yPlane = planes[0];
  final uPlane = planes[1];
  final vPlane = planes[2];
  final int yRowStride = yPlane['bytesPerRow'];
  final int uvRowStride = uPlane['bytesPerRow'];
  final int uvPixelStride = uPlane['bytesPerPixel'] ?? 1;
  final yBytes = yPlane['bytes'] as Uint8List;
  final uBytes = uPlane['bytes'] as Uint8List;
  final vBytes = vPlane['bytes'] as Uint8List;

  int rotW = height;
  int rotH = width;
  
  int marginW = (cropW * 0.4).round();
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

  int safeX = targetX.clamp(0, rotW - 32);
  int safeY = targetY.clamp(0, rotH - 32);
  int safeW = targetW.clamp(32, rotW - safeX);
  int safeH = targetH.clamp(32, rotH - safeY);

  img.Image cropped = img.Image(width: safeW, height: safeH, numChannels: 3);

  for (int cy = 0; cy < safeH; cy++) {
    for (int cx = 0; cx < safeW; cx++) {
      int rotX = safeX + cx;
      int rotY = safeY + cy;

      int origX = rotY.clamp(0, width - 1);
      int origY = (height - 1 - rotX).clamp(0, height - 1);

      int pY = origY * yRowStride + origX;
      int yp = yBytes[pY];

      // Use Luma (yp) for R, G, and B to natively generate a Grayscale image
      // This massively improves contrast for ML Kit, especially on Green EV plates.
      cropped.setPixelRgb(cx, cy, yp, yp, yp);
    }
  }

  return Uint8List.fromList(img.encodeJpg(cropped));
}
