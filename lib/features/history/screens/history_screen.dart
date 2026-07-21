import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../controllers/history_controller.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyState = ref.watch(historyControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan History'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.read(historyControllerProvider.notifier).loadLogs();
            },
          )
        ],
      ),
      body: historyState.when(
        data: (logs) {
          if (logs.isEmpty) {
            return const Center(child: Text('No scan logs available.'));
          }
          return ListView.builder(
            itemCount: logs.length,
            itemBuilder: (context, index) {
              final log = logs[index];
              final isUnknown = log.scanResult == 'UNKNOWN';
              return ListTile(
                leading: Icon(
                  isUnknown ? Icons.warning : Icons.check_circle,
                  color: isUnknown ? Colors.orange : Colors.green,
                ),
                title: Text(log.vehicleNumber, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: isUnknown 
                    ? Text('Unknown Vehicle\n${log.scanDate}')
                    : Text('${log.ownerName ?? "Unknown"} • ${log.employeeId ?? "N/A"}\n${log.scanDate}'),
                isThreeLine: true,
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text('Error: $err')),
      ),
    );
  }
}
