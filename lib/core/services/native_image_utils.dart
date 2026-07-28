import 'dart:ffi';
import 'dart:io';

// Define the C function signature
typedef PreprocessYuvForTfliteC = Void Function(
  Pointer<Uint8> yBytes,
  Pointer<Uint8> uBytes,
  Pointer<Uint8> vBytes,
  Int32 width,
  Int32 height,
  Int32 yRowStride,
  Int32 uvRowStride,
  Int32 uvPixelStride,
  Int32 targetWidth,
  Int32 targetHeight,
  Int32 isNCHW,
  Pointer<Float> outputBuffer,
);

// Define the Dart function signature
typedef PreprocessYuvForTfliteDart = void Function(
  Pointer<Uint8> yBytes,
  Pointer<Uint8> uBytes,
  Pointer<Uint8> vBytes,
  int width,
  int height,
  int yRowStride,
  int uvRowStride,
  int uvPixelStride,
  int targetWidth,
  int targetHeight,
  int isNCHW,
  Pointer<Float> outputBuffer,
);

class NativeImageUtils {
  static final DynamicLibrary _nativeLib = Platform.isAndroid
      ? DynamicLibrary.open("libnative_image_utils.so")
      : DynamicLibrary.process(); // Fallback (won't work on iOS without proper setup)

  static late final PreprocessYuvForTfliteDart preprocessYuvForTflite =
      _nativeLib.lookup<NativeFunction<PreprocessYuvForTfliteC>>('preprocess_yuv_for_tflite').asFunction();
}
