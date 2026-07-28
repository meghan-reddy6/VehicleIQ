import 'package:flutter/foundation.dart';

class PerformanceTracker {
  // Singleton pattern
  PerformanceTracker._privateConstructor();
  static final PerformanceTracker _instance = PerformanceTracker._privateConstructor();
  static PerformanceTracker get instance => _instance;

  // Timestamps
  int? appLaunchTime;
  int? cameraInitCompleteTime;
  int? firstInferenceTime;
  int? firstSuccessfulCaptureTime;

  // Methods to set timestamps (only set once)
  void recordAppLaunch() {
    if (appLaunchTime == null) {
      final now = DateTime.now();
      appLaunchTime = now.millisecondsSinceEpoch;
      debugPrint('PERF_TRACK: At ${now.toIso8601String().substring(11, 23)}, the app was launched.');
    }
  }

  void recordCameraInitComplete() {
    if (cameraInitCompleteTime == null) {
      final now = DateTime.now();
      cameraInitCompleteTime = now.millisecondsSinceEpoch;
      debugPrint('PERF_TRACK: At ${now.toIso8601String().substring(11, 23)}, the camera opened successfully.');
    }
  }

  void recordFirstInference() {
    if (firstInferenceTime == null) {
      final now = DateTime.now();
      firstInferenceTime = now.millisecondsSinceEpoch;
      debugPrint('PERF_TRACK: At ${now.toIso8601String().substring(11, 23)}, the AI started detecting the numberplate.');
    }
  }

  void recordFirstSuccessfulCapture() {
    if (firstSuccessfulCaptureTime == null) {
      final now = DateTime.now();
      firstSuccessfulCaptureTime = now.millisecondsSinceEpoch;
      debugPrint('PERF_TRACK: At ${now.toIso8601String().substring(11, 23)}, the first numberplate was successfully captured!');
    }
  }

  // Calculate durations
  int? get launchToCameraMs {
    if (appLaunchTime != null && cameraInitCompleteTime != null) {
      return cameraInitCompleteTime! - appLaunchTime!;
    }
    return null;
  }

  int? get cameraToInferenceMs {
    if (cameraInitCompleteTime != null && firstInferenceTime != null) {
      return firstInferenceTime! - cameraInitCompleteTime!;
    }
    return null;
  }

  int? get launchToCaptureMs {
    if (appLaunchTime != null && firstSuccessfulCaptureTime != null) {
      return firstSuccessfulCaptureTime! - appLaunchTime!;
    }
    return null;
  }

  void reset() {
    appLaunchTime = null;
    cameraInitCompleteTime = null;
    firstInferenceTime = null;
    firstSuccessfulCaptureTime = null;
  }
}
