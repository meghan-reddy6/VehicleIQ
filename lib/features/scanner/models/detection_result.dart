class DetectionResult {
  final double confidence;
  final double x;
  final double y;
  final double width;
  final double height;
  final int inferenceTimeMs;
  final String? recognizedText; // Optional, added after OCR
  final int? ocrTimeMs; // Optional, added after OCR

  DetectionResult({
    required this.confidence,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.inferenceTimeMs,
    this.recognizedText,
    this.ocrTimeMs,
  });

  DetectionResult copyWith({
    double? confidence,
    double? x,
    double? y,
    double? width,
    double? height,
    int? inferenceTimeMs,
    String? recognizedText,
    int? ocrTimeMs,
  }) {
    return DetectionResult(
      confidence: confidence ?? this.confidence,
      x: x ?? this.x,
      y: y ?? this.y,
      width: width ?? this.width,
      height: height ?? this.height,
      inferenceTimeMs: inferenceTimeMs ?? this.inferenceTimeMs,
      recognizedText: recognizedText ?? this.recognizedText,
      ocrTimeMs: ocrTimeMs ?? this.ocrTimeMs,
    );
  }
}
