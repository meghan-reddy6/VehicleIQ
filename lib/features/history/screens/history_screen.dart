import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:intl/intl.dart';
import '../controllers/history_controller.dart';
import '../models/scan_log_model.dart';

final historyFilterProvider = StateProvider<String>((ref) => 'All');
final historyDateFilterProvider = StateProvider<DateTime?>((ref) => null);

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyState = ref.watch(historyControllerProvider);
    final activeFilter = ref.watch(historyFilterProvider);
    final activeDate = ref.watch(historyDateFilterProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan History'),
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: 'Share Filtered List',
            onPressed: () {
              historyState.whenData((logs) {
                final filteredLogs = logs.where((log) {
                  bool matchesStatus = true;
                  if (activeFilter == 'Registered') matchesStatus = log.scanResult == 'REGISTERED';
                  if (activeFilter == 'Unregistered') matchesStatus = log.scanResult == 'UNKNOWN';
                  
                  bool matchesDate = true;
                  if (activeDate != null) {
                    final dateStr = DateFormat('dd-MM-yyyy').format(activeDate);
                    matchesDate = log.scanDate.startsWith(dateStr);
                  }
                  return matchesStatus && matchesDate;
                }).toList();
                
                if (filteredLogs.isNotEmpty) {
                  _shareBulkList(context, filteredLogs, activeDate, activeFilter);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('No logs to share!')),
                  );
                }
              });
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.read(historyControllerProvider.notifier).loadLogs();
            },
          )
        ],
      ),
      body: Column(
        children: [
          // Filter Section
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.calendar_month, color: Colors.blue),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: activeDate ?? DateTime.now(),
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now().add(const Duration(days: 1)),
                      );
                      if (picked != null) {
                        ref.read(historyDateFilterProvider.notifier).state = picked;
                      }
                    },
                  ),
                  if (activeDate != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: InputChip(
                        label: Text(DateFormat('dd-MM-yyyy').format(activeDate)),
                        onDeleted: () {
                          ref.read(historyDateFilterProvider.notifier).state = null;
                        },
                        deleteIcon: const Icon(Icons.close, size: 18),
                      ),
                    ),
                  ...['All', 'Registered', 'Unregistered'].map((filter) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: FilterChip(
                        label: Text(filter),
                        selected: activeFilter == filter,
                        onSelected: (selected) {
                          if (selected) {
                            ref.read(historyFilterProvider.notifier).state = filter;
                          }
                        },
                      ),
                    );
                  }).toList(),
                ],
              ),
            ),
          ),
          
          // List Section
          Expanded(
            child: historyState.when(
              data: (logs) {
                // Apply filter
                final filteredLogs = logs.where((log) {
                  bool matchesStatus = true;
                  if (activeFilter == 'Registered') matchesStatus = log.scanResult == 'REGISTERED';
                  if (activeFilter == 'Unregistered') matchesStatus = log.scanResult == 'UNKNOWN';
                  
                  bool matchesDate = true;
                  if (activeDate != null) {
                    final dateStr = DateFormat('dd-MM-yyyy').format(activeDate);
                    matchesDate = log.scanDate.startsWith(dateStr);
                  }
                  
                  return matchesStatus && matchesDate;
                }).toList();

                if (filteredLogs.isEmpty) {
                  return const Center(child: Text('No scan logs match the filter.'));
                }

                return ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  itemCount: filteredLogs.length,
                  itemBuilder: (context, index) {
                    final log = filteredLogs[index];
                    final isUnknown = log.scanResult == 'UNKNOWN';
                    
                    return Card(
                      elevation: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4.0, horizontal: 8.0),
                      child: ListTile(
                        leading: Icon(
                          isUnknown ? Icons.warning : Icons.check_circle,
                          color: isUnknown ? Colors.orange : Colors.green,
                          size: 32,
                        ),
                        title: Text(log.vehicleNumber, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: isUnknown 
                            ? Text('Unknown Vehicle\n${log.scanDate}')
                            : Text('${log.ownerName ?? "Unknown"} • ${log.employeeId ?? "N/A"}\n${log.scanDate}'),
                        isThreeLine: true,
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) => _handleAction(context, value, log),
                          itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                            const PopupMenuItem<String>(
                              value: 'view',
                              child: ListTile(
                                leading: Icon(Icons.visibility, size: 20),
                                title: Text('View Details'),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                            const PopupMenuItem<String>(
                              value: 'copy',
                              child: ListTile(
                                leading: Icon(Icons.copy, size: 20),
                                title: Text('Copy Info'),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                            const PopupMenuItem<String>(
                              value: 'share',
                              child: ListTile(
                                leading: Icon(Icons.share, size: 20),
                                title: Text('Share'),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, stack) => Center(child: Text('Error: $err')),
            ),
          ),
        ],
      ),
    );
  }

  void _handleAction(BuildContext context, String action, ScanLog log) {
    final String logSummary = _generateLogSummary(log);
    
    switch (action) {
      case 'view':
        _showDetailsDialog(context, log);
        break;
      case 'copy':
        Clipboard.setData(ClipboardData(text: logSummary));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Copied to clipboard')),
        );
        break;
      case 'share':
        Share.share(logSummary, subject: 'Vehicle Scan Log - ${log.vehicleNumber}');
        break;
    }
  }

  String _generateLogSummary(ScanLog log) {
    final buffer = StringBuffer();
    buffer.writeln('--- Vehicle Scan Log ---');
    buffer.writeln('Number: ${log.vehicleNumber}');
    buffer.writeln('Status: ${log.scanResult}');
    buffer.writeln('Date: ${log.scanDate}');
    if (log.scanResult == 'REGISTERED') {
      buffer.writeln('Owner: ${log.ownerName ?? "N/A"}');
      buffer.writeln('Employee ID: ${log.employeeId ?? "N/A"}');
      if (log.phoneNumber != null && log.phoneNumber!.isNotEmpty) {
        buffer.writeln('Phone: ${log.phoneNumber}');
      }
    }
    return buffer.toString();
  }

  void _showDetailsDialog(BuildContext context, ScanLog log) {
    showDialog(
      context: context,
      builder: (context) {
        final isUnknown = log.scanResult == 'UNKNOWN';
        return AlertDialog(
          title: Text(log.vehicleNumber),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Status: ${log.scanResult}', style: TextStyle(
                color: isUnknown ? Colors.red : Colors.green,
                fontWeight: FontWeight.bold,
              )),
              const SizedBox(height: 8),
              Text('Date: ${log.scanDate}'),
              if (!isUnknown) ...[
                const Divider(),
                Text('Owner: ${log.ownerName ?? "Unknown"}'),
                Text('Employee ID: ${log.employeeId ?? "N/A"}'),
                if (log.phoneNumber != null && log.phoneNumber!.isNotEmpty)
                  Text('Phone: ${log.phoneNumber}'),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      }
    );
  }

  void _shareBulkList(BuildContext context, List<ScanLog> logs, DateTime? dateFilter, String statusFilter) {
    final buffer = StringBuffer();
    
    // Header
    buffer.writeln('📋 Vehicle Scan Report');
    if (dateFilter != null) {
      buffer.writeln('Date: ${DateFormat('dd MMM yyyy').format(dateFilter)}');
    } else {
      buffer.writeln('Date: All Time');
    }
    buffer.writeln('Filter: $statusFilter');
    buffer.writeln('Total Scans: ${logs.length}');
    buffer.writeln('----------------------------------------\n');

    for (var log in logs) {
      buffer.writeln('• ${log.vehicleNumber} [${log.scanResult}]');
      buffer.writeln('  Time: ${log.scanDate}');
      if (log.scanResult == 'REGISTERED') {
        buffer.writeln('  Owner: ${log.ownerName ?? "Unknown"} (Emp ID: ${log.employeeId ?? "N/A"})');
        if (log.phoneNumber != null && log.phoneNumber!.isNotEmpty) {
          buffer.writeln('  Phone: ${log.phoneNumber}');
        }
      }
      buffer.writeln('');
    }

    buffer.writeln('----------------------------------------');
    buffer.writeln('Generated via VehicleIQ');

    Share.share(buffer.toString(), subject: 'Vehicle Scan Report');
  }
}
