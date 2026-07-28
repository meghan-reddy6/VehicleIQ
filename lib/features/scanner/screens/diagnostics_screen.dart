import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../controllers/scanner_controller.dart';
import '../../../core/services/performance_tracker.dart';

class DiagnosticsScreen extends ConsumerWidget {
  const DiagnosticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(scannerControllerProvider);
    final diag = state.diagnostics;
    final tracker = PerformanceTracker.instance;

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Diagnostics'),
        backgroundColor: Colors.blueGrey,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          _buildCard('App Startup Metrics', [
            _buildRow('Launch to Camera Ready', tracker.launchToCameraMs != null ? '${tracker.launchToCameraMs} ms' : 'N/A'),
            _buildRow('Camera to First Inference', tracker.cameraToInferenceMs != null ? '${tracker.cameraToInferenceMs} ms' : 'N/A'),
            _buildRow('Total Launch to Capture', tracker.launchToCaptureMs != null ? '${tracker.launchToCaptureMs} ms' : 'Waiting...'),
          ]),
          const SizedBox(height: 16),
          _buildCard('Model Info', [
            _buildRow('Model Loaded', diag.modelLoaded ? 'Yes' : 'No', diag.modelLoaded ? Colors.green : Colors.red),
            _buildRow('Interpreter Status', diag.interpreterStatus, diag.interpreterStatus == 'OK' ? Colors.green : Colors.red),
            _buildRow('Model Type', diag.modelType),
          ]),
          const SizedBox(height: 16),
          _buildCard('Tensor Configuration', [
            _buildRow('Input Tensor Shape', diag.inputTensorShape),
            _buildRow('Output Tensor Shape', diag.outputTensorShape),
          ]),
          const SizedBox(height: 16),
          _buildCard('Performance Metrics', [
            _buildRow('Inference Time', '${diag.inferenceTime} ms'),
            _buildRow('OCR Time', '${diag.ocrTime} ms'),
            _buildRow('DB Lookup Time', '${diag.dbTime} ms'),
            _buildRow('Total Processing Time', '${diag.totalTime} ms'),
            _buildRow('Current FPS', '${diag.fps.toStringAsFixed(1)} FPS'),
          ]),
          const SizedBox(height: 16),
          _buildCard('Latest Detection', [
            _buildRow('Detection Confidence', '${(diag.detectionConfidence * 100).toStringAsFixed(1)}%'),
            _buildRow('Last Recognized Plate', diag.lastRecognizedPlate),
          ]),
        ],
      ),
    );
  }

  Widget _buildCard(String title, List<Widget> children) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
            const Divider(),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildRow(String label, String value, [Color? valueColor]) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
          Flexible(
            child: Text(
              value, 
              style: TextStyle(fontWeight: FontWeight.bold, color: valueColor ?? Colors.black87),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}
