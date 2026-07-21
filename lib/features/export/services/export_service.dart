import 'dart:io';
import 'package:csv/csv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../vehicles/repository/vehicle_repository.dart';

final exportServiceProvider = Provider<ExportService>((ref) {
  return ExportService(
    vehicleRepository: ref.read(vehicleRepositoryProvider),
  );
});

class ExportService {
  final VehicleRepository vehicleRepository;

  ExportService({required this.vehicleRepository});

  Future<String?> exportScanLogsToCsv() async {
    // Request storage permissions
    var status = await Permission.storage.status;
    if (!status.isGranted) {
      status = await Permission.storage.request();
      if (!status.isGranted) {
        return null; // Permission denied
      }
    }

    final logs = await vehicleRepository.getScanLogs();
    
    List<List<dynamic>> rows = [];
    // Header
    rows.add(["Scan Date", "Vehicle Number", "Owner Name", "Employee ID", "Scan Result"]);

    // Data rows
    for (var log in logs) {
      rows.add([
        log.scanDate,
        log.vehicleNumber,
        log.ownerName ?? "-",
        log.employeeId ?? "-",
        log.scanResult,
      ]);
    }

    String csv = const ListToCsvConverter().convert(rows);

    final directory = await getExternalStorageDirectory();
    if (directory == null) return null;

    final String path = "${directory.path}/VehicleIQ_Export_${DateTime.now().millisecondsSinceEpoch}.csv";
    final File file = File(path);
    
    await file.writeAsString(csv);
    return path;
  }
}
