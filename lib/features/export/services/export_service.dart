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
    try {
      final logs = await vehicleRepository.getScanLogs();
      
      List<List<dynamic>> rows = [];
      // Header
      rows.add(["Scan Date", "Vehicle Number", "Owner Name", "Employee ID", "Phone Number", "Scan Result"]);

      // Data rows
      for (var log in logs) {
        rows.add([
          log.scanDate,
          log.vehicleNumber,
          log.ownerName ?? "-",
          log.employeeId ?? "-",
          log.phoneNumber ?? "-",
          log.scanResult,
        ]);
      }

      String csv = const ListToCsvConverter().convert(rows);

      Directory? directory;
      if (Platform.isAndroid) {
        // Direct path to Android public Downloads folder
        directory = Directory('/storage/emulated/0/Download');
        if (!await directory.exists()) {
          directory = await getExternalStorageDirectory();
        }
      } else {
        directory = await getDownloadsDirectory();
      }

      if (directory == null) return null;

      final String path = "${directory.path}/VehicleIQ_Export_${DateTime.now().millisecondsSinceEpoch}.csv";
      final File file = File(path);
      
      await file.writeAsString(csv);
      return path;
    } catch (e) {
      print("Export error: $e");
      return null;
    }
  }
}
