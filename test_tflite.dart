import 'dart:io';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

void main() async {
  // Load model
  final interpreter = await Interpreter.fromFile(File('assets/models/plate_detector.tflite'));
  
  // Load image
  final imageBytes = File(r'C:\Users\megha\.gemini\antigravity-ide\brain\1bc46cc5-ffc7-4a72-a464-d91cb3e88aba\media__1784706440618.jpg').readAsBytesSync();
  final image = img.decodeJpg(imageBytes)!;
  
  // Resize to 640x640
  final resized = img.copyResize(image, width: 640, height: 640);
  final bytes = resized.getBytes(order: img.ChannelOrder.rgb);
  
  // Create NCHW input
  var input = List.generate(
    1, 
    (_) => List.generate(
      3,
      (c) => List.generate(
        640,
        (y) {
          var row = Float32List(640);
          int offset = y * 640 * 3 + c;
          for (int x = 0; x < 640; x++) {
            row[x] = bytes[offset] / 255.0;
            offset += 3;
          }
          return row;
        },
      )
    )
  );

  var output = List.generate(
    1,
    (_) => List.generate(
      5,
      (_) => List.filled(8400, 0.0)
    )
  );

  interpreter.run(input, output);

  int detected = 0;
  for (int i = 0; i < 8400; i++) {
    double conf = output[0][4][i];
    if (conf > 0.1) {
      print('Detected with confidence: $conf');
      detected++;
    }
  }
  
  if (detected == 0) {
    print('No plate detected above 0.1 confidence!');
  }
}
