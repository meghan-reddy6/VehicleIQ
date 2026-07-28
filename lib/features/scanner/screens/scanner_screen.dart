import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../controllers/scanner_controller.dart';
import 'diagnostics_screen.dart';
import '../widgets/manual_search_dialog.dart';
import '../../vehicles/screens/add_vehicle_screen.dart';
import '../../../core/services/performance_tracker.dart';
import '../../vehicles/screens/edit_vehicle_screen.dart';
import '../../vehicles/repository/vehicle_repository.dart';
import 'package:permission_handler/permission_handler.dart';

class ScannerScreen extends ConsumerStatefulWidget {
  const ScannerScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends ConsumerState<ScannerScreen> with WidgetsBindingObserver {
  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  bool _isCameraInitialized = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(scannerControllerProvider.notifier).startScanner();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return;
    }
    
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _cameraController?.stopImageStream().catchError((_) {});
      _cameraController?.dispose();
      _cameraController = null;
      setState(() => _isCameraInitialized = false);
    } else if (state == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  Future<void> _initCamera() async {
    final status = await Permission.camera.request();
    if (status.isGranted) {
      _cameras = await availableCameras();
      if (_cameras != null && _cameras!.isNotEmpty) {
        _cameraController = CameraController(
          _cameras![0],
          ResolutionPreset.medium,
          enableAudio: false,
          imageFormatGroup: ImageFormatGroup.yuv420,
        );

        await _cameraController!.initialize();
        if (mounted) {
          setState(() {
            _isCameraInitialized = true;
          });
          PerformanceTracker.instance.recordCameraInitComplete();
        }
        _cameraController!.startImageStream((CameraImage image) {
          if (!mounted) return;
          ref.read(scannerControllerProvider.notifier).processCameraFrame(image);
        });
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_cameraController?.value.isStreamingImages ?? false) {
      try {
        _cameraController?.stopImageStream();
      } catch (e) {
        // ignore
      }
    }
    _cameraController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scannerState = ref.watch(scannerControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scanner'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.model_training),
            tooltip: 'Switch AI Model',
            onSelected: (String result) {
              ref.read(scannerControllerProvider.notifier).switchModel(result);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Switched to ${result.toUpperCase()} model')),
              );
            },
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              CheckedPopupMenuItem<String>(
                value: 'yolo',
                checked: scannerState.diagnostics.modelType.toLowerCase() == 'yolo',
                child: const Text('YOLOv11n Model'),
              ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.bug_report),
            tooltip: 'Detailed Diagnostics',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const DiagnosticsScreen()),
              );
            },
          )
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Camera Preview
          if (_isCameraInitialized && _cameraController != null)
            CameraPreview(_cameraController!)
          else
            const Center(child: CircularProgressIndicator()),
            
          // Performance Overlay
          if (_isCameraInitialized && _cameraController != null)
            Positioned(
              top: 80, // Moved down to make room for toggle
              left: 10,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Model: ${scannerState.diagnostics.modelType.toUpperCase()}', style: const TextStyle(color: Colors.greenAccent, fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 2),
                    Text('Infer: ${scannerState.diagnostics.inferenceTime}ms', style: const TextStyle(color: Colors.white, fontSize: 12)),
                    Text('OCR: ${scannerState.diagnostics.ocrTime}ms', style: const TextStyle(color: Colors.white, fontSize: 12)),
                    Text('DB: ${scannerState.diagnostics.dbTime}ms', style: const TextStyle(color: Colors.white, fontSize: 12)),
                    const SizedBox(height: 2),
                    Text('Total: ${scannerState.diagnostics.totalTime}ms', style: const TextStyle(color: Colors.yellowAccent, fontSize: 12, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
            
          // Dynamic Bounding Box
            
          // Dynamic Bounding Box
          if (scannerState.latestDetection != null && _cameraController != null)
            Positioned(
              left: scannerState.latestDetection!.x * (MediaQuery.of(context).size.width / (_cameraController!.value.previewSize?.height ?? 1080.0)), 
              top: scannerState.latestDetection!.y * (MediaQuery.of(context).size.height / (_cameraController!.value.previewSize?.width ?? 1920.0)),
              child: Container(
                width: scannerState.latestDetection!.width * (MediaQuery.of(context).size.width / (_cameraController!.value.previewSize?.height ?? 1080.0)),
                height: scannerState.latestDetection!.height * (MediaQuery.of(context).size.height / (_cameraController!.value.previewSize?.width ?? 1920.0)),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.yellowAccent, width: 3),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Align(
                  alignment: Alignment.topRight,
                  child: Container(
                    color: Colors.black54,
                    padding: const EdgeInsets.all(2),
                    child: Text(
                      '${(scannerState.latestDetection!.confidence * 100).toStringAsFixed(0)}%',
                      style: const TextStyle(color: Colors.yellowAccent, fontSize: 10),
                    ),
                  ),
                ),
              ),
            ),
            
          // (Removed static center guide to avoid confusion with AI bounding box)
          // Show processing indicator at the bottom if processing
          if (scannerState.isProcessing)
            const Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(color: Colors.green),
            ),
          
          // Result Dialog Overlay
          if (scannerState.lastLogResult != null)
            if (scannerState.isManualSearch)
              Container(
                color: Colors.black54,
                child: Center(
                  child: Card(
                    margin: const EdgeInsets.all(32),
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            scannerState.isUnknown ? Icons.warning : Icons.check_circle,
                            color: scannerState.isUnknown ? Colors.orange : Colors.green,
                            size: 64,
                          ),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: scannerState.isUnknown ? Colors.red.withValues(alpha: 0.2) : Colors.green.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              scannerState.isUnknown ? 'UNKNOWN VEHICLE' : 'REGISTERED VEHICLE',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: scannerState.isUnknown ? Colors.red[800] : Colors.green[800],
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          Text('Vehicle Number: ${scannerState.lastLogResult!.vehicleNumber}',
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          if (!scannerState.isUnknown) ...[
                            Text('Owner Name: ${scannerState.lastLogResult!.ownerName ?? "-"}',
                                style: const TextStyle(fontSize: 16)),
                            Text('Employee ID: ${scannerState.lastLogResult!.employeeId ?? "-"}',
                                style: const TextStyle(fontSize: 16)),
                            if (scannerState.lastLogResult!.phoneNumber != null && 
                                scannerState.lastLogResult!.phoneNumber!.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                onPressed: () async {
                                  final url = Uri.parse('tel:${scannerState.lastLogResult!.phoneNumber!}');
                                  if (await canLaunchUrl(url)) {
                                    await launchUrl(url);
                                  }
                                },
                                icon: const Icon(Icons.call),
                                label: Text('Call ${scannerState.lastLogResult!.phoneNumber!}'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.green,
                                  foregroundColor: Colors.white,
                                ),
                              ),
                            ],
                          ],
                          const SizedBox(height: 8),
                          Text('Scan Date: ${scannerState.lastLogResult!.scanDate}',
                              style: const TextStyle(fontSize: 14, color: Colors.grey)),
                          const SizedBox(height: 16),
                          
                          // Performance Metrics
                          if (scannerState.latestDetection != null)
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.grey[200],
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Column(
                                children: [
                                  const Text('AI Performance Metrics', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                  Text('Detection: ${scannerState.latestDetection!.inferenceTimeMs}ms', style: const TextStyle(fontSize: 11)),
                                  if (scannerState.latestDetection!.ocrTimeMs != null)
                                    Text('OCR + Preprocess: ${scannerState.latestDetection!.ocrTimeMs}ms', style: const TextStyle(fontSize: 11)),
                                ],
                              ),
                            ),
                            
                          const SizedBox(height: 24),
                          ElevatedButton(
                            onPressed: () {
                              ref.read(scannerControllerProvider.notifier).clearResult();
                            },
                            child: const Text('Continue Scanning'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
            else
              Positioned(
                bottom: 80,
                left: 16,
                right: 16,
                child: GestureDetector(
                  onTap: () async {
                    // Clear the scanner UI first
                    ref.read(scannerControllerProvider.notifier).clearResult();

                    if (scannerState.isUnknown) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => AddVehicleScreen(
                            initialVehicleNumber: scannerState.lastLogResult!.vehicleNumber,
                          ),
                        ),
                      );
                    } else {
                      final repo = ref.read(vehicleRepositoryProvider);
                      final vehicle = await repo.getVehicleByNumber(scannerState.lastLogResult!.vehicleNumber);
                      if (vehicle != null && mounted) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => EditVehicleScreen(vehicle: vehicle),
                          ),
                        );
                      }
                    }
                  },
                  child: Card(
                    elevation: 8,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: scannerState.isUnknown ? Colors.orange.withValues(alpha: 0.1) : Colors.green.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            scannerState.isUnknown ? Icons.warning_rounded : Icons.check_circle_rounded,
                            color: scannerState.isUnknown ? Colors.orange : Colors.green,
                            size: 32,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                scannerState.isUnknown ? 'UNKNOWN' : 'REGISTERED',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.2,
                                  color: scannerState.isUnknown ? Colors.red[700] : Colors.green[700],
                                ),
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  scannerState.lastLogResult!.vehicleNumber,
                                  style: const TextStyle(
                                    fontSize: 20, 
                                    fontWeight: FontWeight.bold, 
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              if (!scannerState.isUnknown && scannerState.lastLogResult!.ownerName != null) ...[
                                const SizedBox(height: 2),
                                Text(scannerState.lastLogResult!.ownerName!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 14, color: Colors.grey[700])),
                              ],
                            ],
                          ),
                        ),
                        if (!scannerState.isUnknown &&
                            scannerState.lastLogResult!.phoneNumber != null &&
                            scannerState.lastLogResult!.phoneNumber!.isNotEmpty)
                          Container(
                            margin: const EdgeInsets.only(left: 8, right: 8),
                            decoration: BoxDecoration(
                              color: Colors.green.withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                            ),
                            child: IconButton(
                              icon: const Icon(Icons.call, color: Colors.green, size: 24),
                              onPressed: () async {
                                final url = Uri.parse('tel:${scannerState.lastLogResult!.phoneNumber!}');
                                if (await canLaunchUrl(url)) {
                                  await launchUrl(url);
                                }
                              },
                            ),
                          ),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          icon: const Icon(Icons.arrow_forward_ios, color: Colors.grey, size: 20),
                          onPressed: () {
                            ref.read(scannerControllerProvider.notifier).clearResult();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          showDialog(
            context: context,
            barrierDismissible: false,
            builder: (context) => const ManualSearchDialog(),
          );
        },
        icon: const Icon(Icons.search),
        label: const Text('Manual Search'),
        backgroundColor: Colors.blueAccent,
      ),
    );
  }
}
