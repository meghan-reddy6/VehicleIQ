import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:camera/camera.dart';
import '../services/ai_engine.dart';
import '../models/detection_result.dart';
import '../../vehicles/repository/vehicle_repository.dart';
import '../../history/models/scan_log_model.dart';
import '../../history/controllers/history_controller.dart';
import 'package:intl/intl.dart';
import '../../../core/services/performance_tracker.dart';

final scannerControllerProvider = StateNotifierProvider<ScannerController, ScannerState>((ref) {
  return ScannerController(
    ref.read(aiEngineProvider),
    ref.read(vehicleRepositoryProvider),
    ref,
  );
});

class DiagnosticsData {
  final bool modelLoaded;
  final String interpreterStatus;
  final String modelType;
  final String inputTensorShape;
  final String outputTensorShape;
  final int inferenceTime;
  final int ocrTime;
  final int totalTime;
  final int dbTime;
  final double fps;
  final double detectionConfidence;
  final String lastRecognizedPlate;

  DiagnosticsData({
    this.modelLoaded = false,
    this.interpreterStatus = 'Unknown',
    this.modelType = 'Unknown',
    this.inputTensorShape = 'N/A',
    this.outputTensorShape = 'N/A',
    this.inferenceTime = 0,
    this.ocrTime = 0,
    this.totalTime = 0,
    this.dbTime = 0,
    this.fps = 0.0,
    this.detectionConfidence = 0.0,
    this.lastRecognizedPlate = 'None',
  });

  DiagnosticsData copyWith({
    bool? modelLoaded,
    String? interpreterStatus,
    String? modelType,
    String? inputTensorShape,
    String? outputTensorShape,
    int? inferenceTime,
    int? ocrTime,
    int? totalTime,
    int? dbTime,
    double? fps,
    double? detectionConfidence,
    String? lastRecognizedPlate,
  }) {
    return DiagnosticsData(
      modelLoaded: modelLoaded ?? this.modelLoaded,
      interpreterStatus: interpreterStatus ?? this.interpreterStatus,
      modelType: modelType ?? this.modelType,
      inputTensorShape: inputTensorShape ?? this.inputTensorShape,
      outputTensorShape: outputTensorShape ?? this.outputTensorShape,
      inferenceTime: inferenceTime ?? this.inferenceTime,
      ocrTime: ocrTime ?? this.ocrTime,
      totalTime: totalTime ?? this.totalTime,
      dbTime: dbTime ?? this.dbTime,
      fps: fps ?? this.fps,
      detectionConfidence: detectionConfidence ?? this.detectionConfidence,
      lastRecognizedPlate: lastRecognizedPlate ?? this.lastRecognizedPlate,
    );
  }
}

class ScannerState {
  final bool isProcessing;
  final ScanLog? lastLogResult;
  final bool isUnknown;
  final bool isManualSearch;
  final DetectionResult? latestDetection;
  final DiagnosticsData diagnostics;
  
  ScannerState({
    this.isProcessing = false, 
    this.lastLogResult, 
    this.isUnknown = false,
    this.isManualSearch = false,
    this.latestDetection,
    DiagnosticsData? diagnostics,
  }) : diagnostics = diagnostics ?? DiagnosticsData();
  
  ScannerState copyWith({
    bool? isProcessing, 
    ScanLog? lastLogResult, 
    bool? isUnknown,
    bool? isManualSearch,
    DetectionResult? latestDetection,
    DiagnosticsData? diagnostics,
    bool clearLog = false,
    bool clearDetection = false,
  }) {
    return ScannerState(
      isProcessing: isProcessing ?? this.isProcessing,
      lastLogResult: clearLog ? null : (lastLogResult ?? this.lastLogResult),
      isUnknown: isUnknown ?? this.isUnknown,
      isManualSearch: isManualSearch ?? this.isManualSearch,
      latestDetection: clearDetection ? null : (latestDetection ?? this.latestDetection),
      diagnostics: diagnostics ?? this.diagnostics,
    );
  }
}

class ScannerController extends StateNotifier<ScannerState> {
  final AIEngine _aiEngine;
  final VehicleRepository _repository;
  final Ref _ref;
  
  bool _isProcessingFrame = false;
  bool _scannerActive = false;
  
  // Frame Throttling
  int _frameCount = 0;
  static const int framesToSkip = 2; // Process 1 out of every 3 frames
  int _lastFrameTimestamp = 0;
  int _lastRealtimeLog = 0;

  // Duplicate Prevention
  String? _lastLoggedPlate;
  DateTime? _lastLoggedTime;
  static const Duration duplicateCooldown = Duration(seconds: 5);

  ScannerController(this._aiEngine, this._repository, this._ref) : super(ScannerState());

  Future<void> startScanner() async {
    _scannerActive = true;
    _frameCount = 0;
    _lastFrameTimestamp = DateTime.now().millisecondsSinceEpoch;
    state = state.copyWith(
      isProcessing: false, 
      isUnknown: false, 
      clearLog: true, 
      clearDetection: true
    );
    
    // Fetch known plates and pass to AI Engine for fuzzy Ground Truth snapping
    final vehicles = await _repository.getVehicles();
    final knownPlates = vehicles.map((v) => v.vehicleNumber).toList();
    _aiEngine.updateKnownPlates(knownPlates);
  }

  Future<void> switchModel(String modelType) async {
    state = state.copyWith(isProcessing: true);
    await _aiEngine.plateDetectionService.switchModel(modelType);
    state = state.copyWith(
      isProcessing: false,
      diagnostics: state.diagnostics.copyWith(
        modelType: modelType.toUpperCase(),
      ),
    );
  }

  void stopScanner() {
    _scannerActive = false;
  }

  /// Triggers a verification flow for a manually entered license plate.
  Future<void> verifyManualEntry(String manualPlate) async {
    _scannerActive = false; // Pause scanner
    state = state.copyWith(isProcessing: true, clearDetection: true, clearLog: true);
    
    // Simulate slight delay for UI feedback
    await Future.delayed(const Duration(milliseconds: 300));

    print('SCANNER_DEBUG: Triggering manual database lookup for $manualPlate...');
    final dbStartTime = DateTime.now().millisecondsSinceEpoch;
    final vehicle = await _repository.getVehicleByNumber(manualPlate);
    final dbTime = DateTime.now().millisecondsSinceEpoch - dbStartTime;
    print('SCANNER_DEBUG: Manual Database Lookup Time: $dbTime ms');
    
    final isUnknown = (vehicle == null);

    final log = ScanLog(
      vehicleNumber: manualPlate,
      scanDate: DateFormat('dd-MM-yyyy HH:mm:ss').format(DateTime.now()),
      ownerName: vehicle?.ownerName,
      employeeId: vehicle?.employeeId,
      phoneNumber: vehicle?.phoneNumber,
      scanResult: isUnknown ? 'UNKNOWN' : 'REGISTERED',
    );

    await _repository.insertScanLog(log);
    
    // Refresh history
    _ref.read(historyControllerProvider.notifier).loadLogs();

    state = state.copyWith(
      isProcessing: false,
      lastLogResult: log,
      isUnknown: isUnknown,
      isManualSearch: true,
    );
  }

  void clearResult() {
    startScanner();
  }

  Future<void> processCameraFrame(CameraImage image) async {
    if (!_scannerActive || _isProcessingFrame) return;

    _frameCount++;
    if (_frameCount % framesToSkip != 0) {
      return; // Skip this frame
    }

    _isProcessingFrame = true;
    final int processStartTime = DateTime.now().millisecondsSinceEpoch;
    
    // Calculate simple FPS based on process calls
    double currentFps = 0.0;
    if (_lastFrameTimestamp > 0) {
      int deltaMs = processStartTime - _lastFrameTimestamp;
      if (deltaMs > 0) {
        currentFps = 1000.0 / deltaMs;
      }
    }
    _lastFrameTimestamp = processStartTime;

    state = state.copyWith(isProcessing: true);

    try {
      DetectionResult? detection;
      
      PerformanceTracker.instance.recordFirstInference();
      detection = await _aiEngine.processFrame(image);

      final int nowMs = DateTime.now().millisecondsSinceEpoch;
      bool shouldPrintRealtime = (nowMs - _lastRealtimeLog > 1000);
      
      if (shouldPrintRealtime) {
         _lastRealtimeLog = nowMs;
      }  
      
      final int processEndTime = DateTime.now().millisecondsSinceEpoch;
      final int totalTime = processEndTime - processStartTime;
      
      // Update Diagnostics (without dbTime yet)
      DiagnosticsData diag = DiagnosticsData(
        modelLoaded: true,
        interpreterStatus: 'OK',
        modelType: 'YOLOv11n',
        inputTensorShape: '[1, 640, 640, 3]',
        outputTensorShape: '[1, 5, 8400]',
        inferenceTime: detection?.inferenceTimeMs ?? 0,
        ocrTime: detection?.ocrTimeMs ?? 0,
        totalTime: totalTime,
        dbTime: state.diagnostics.dbTime, // Preserve last dbTime
        fps: currentFps,
        detectionConfidence: detection != null ? detection.confidence : 0.0,
        lastRecognizedPlate: detection?.recognizedText ?? state.diagnostics.lastRecognizedPlate,
      );

      // Update UI with the bounding box and diagnostics
      state = state.copyWith(
        latestDetection: detection,
        diagnostics: diag,
      );
      
      if (detection != null && detection.recognizedText != null && _scannerActive) {
        final String detectedNumber = detection.recognizedText!;
        
        // Check for duplicate scan within cooldown
        if (_lastLoggedPlate == detectedNumber && _lastLoggedTime != null) {
          final timeSinceLastScan = DateTime.now().difference(_lastLoggedTime!);
          if (timeSinceLastScan < duplicateCooldown) {
            _isProcessingFrame = false;
            state = state.copyWith(isProcessing: false);
            return; // Ignore duplicate
          }
        }

        _scannerActive = false; // Pause scanning while showing result
        PerformanceTracker.instance.recordFirstSuccessfulCapture();
        _lastLoggedPlate = detectedNumber;
        _lastLoggedTime = DateTime.now();

        print('SCANNER_DEBUG: Triggering database lookup for $detectedNumber...');
        final dbStartTime = DateTime.now().millisecondsSinceEpoch;
        
        // Lookup in database
        final vehicle = await _repository.getVehicleByNumber(detectedNumber);
        
        final dbTime = DateTime.now().millisecondsSinceEpoch - dbStartTime;
        
        // Print clean summary only on successful scans
        print('SCANNER_DEBUG: --- Successful Scan Pipeline ---');
        print('SCANNER_DEBUG: Plate: $detectedNumber');
        print('SCANNER_DEBUG: AI Inference: ${detection.inferenceTimeMs} ms');
        print('SCANNER_DEBUG: OCR Process: ${detection.ocrTimeMs} ms');
        print('SCANNER_DEBUG: DB Lookup: $dbTime ms');
        print('SCANNER_DEBUG: Total Pipeline Time: ${totalTime + dbTime} ms');
        print('SCANNER_DEBUG: -------------------------');

        // Update diag with dbTime
        diag = DiagnosticsData(
          modelLoaded: diag.modelLoaded,
          interpreterStatus: diag.interpreterStatus,
          modelType: diag.modelType,
          inputTensorShape: diag.inputTensorShape,
          outputTensorShape: diag.outputTensorShape,
          inferenceTime: diag.inferenceTime,
          ocrTime: diag.ocrTime,
          totalTime: diag.totalTime,
          dbTime: dbTime,
          fps: diag.fps,
          detectionConfidence: diag.detectionConfidence,
          lastRecognizedPlate: diag.lastRecognizedPlate,
        );
        
        final isUnknown = vehicle == null;
        
        final scanLog = ScanLog(
          vehicleNumber: detectedNumber,
          ownerName: vehicle?.ownerName,
          employeeId: vehicle?.employeeId,
          phoneNumber: vehicle?.phoneNumber,
          scanDate: DateFormat('dd-MM-yyyy HH:mm:ss').format(DateTime.now()),
          scanResult: isUnknown ? 'UNKNOWN' : 'REGISTERED',
        );

        // Save log
        await _repository.insertScanLog(scanLog);
        
        // Refresh history
        _ref.read(historyControllerProvider.notifier).loadLogs();

        state = state.copyWith(
          isProcessing: false,
          lastLogResult: scanLog,
          isUnknown: isUnknown,
          isManualSearch: false,
        );

        // Auto dismiss after 10 seconds for camera scan
        Future.delayed(const Duration(seconds: 10), () {
          if (mounted && state.lastLogResult?.vehicleNumber == detectedNumber) {
            clearResult();
          }
        });
      } else {
        _isProcessingFrame = false;
        state = state.copyWith(isProcessing: false);
      }
    } catch (e) {
      final diag = DiagnosticsData(
        modelLoaded: false,
        interpreterStatus: 'Error: $e',
        modelType: 'Unknown',
        fps: currentFps,
      );
      state = state.copyWith(isProcessing: false, diagnostics: diag);
    } finally {
      _isProcessingFrame = false;
    }
  }
}
