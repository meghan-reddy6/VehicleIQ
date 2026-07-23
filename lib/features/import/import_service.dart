import 'dart:io';
import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import '../vehicles/models/vehicle_model.dart';
import 'package:flutter/foundation.dart';

class ImportService {
  /// Prompts the user to pick a file and parses it into a list of Vehicle models.
  Future<List<Vehicle>?> pickAndParseFile() async {
    try {
      FilePickerResult? result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv', 'xlsx'],
      );

      if (result == null || result.files.single.path == null) {
        return null; // User canceled
      }

      final file = File(result.files.single.path!);
      final extension = result.files.single.extension?.toLowerCase();

      if (extension == 'csv') {
        return await compute(_parseCsvIsolate, file.path);
      } else if (extension == 'xlsx') {
        return await compute(_parseExcelIsolate, file.path);
      }
      return null;
    } catch (e) {
      print("Import error: $e");
      return null;
    }
  }
}

// ---- ISOLATE FUNCTIONS FOR PARSING ----

List<Vehicle> _parseCsvIsolate(String filePath) {
  final file = File(filePath);
  final input = file.readAsStringSync();
  final rows = const CsvToListConverter().convert(input);

  if (rows.isEmpty) return [];

  // Assume header is first row: Vehicle Number, Owner Name, Employee ID, Vehicle Type, Phone Number, Status
  List<Vehicle> vehicles = [];
  for (int i = 1; i < rows.length; i++) {
    final row = rows[i];
    if (row.isEmpty || row[0].toString().trim().isEmpty) continue;

    vehicles.add(Vehicle(
      vehicleNumber: row[0].toString().trim(),
      ownerName: row.length > 1 ? row[1].toString().trim() : null,
      employeeId: row.length > 2 ? row[2].toString().trim() : null,
      vehicleType: row.length > 3 ? row[3].toString().trim() : null,
      phoneNumber: row.length > 4 ? row[4].toString().trim() : null,
      status: row.length > 5 && row[5].toString().trim().isNotEmpty ? row[5].toString().trim() : 'Active',
      createdDate: DateTime.now().toIso8601String(),
    ));
  }
  return vehicles;
}

List<Vehicle> _parseExcelIsolate(String filePath) {
  final file = File(filePath);
  final bytes = file.readAsBytesSync();
  var excel = Excel.decodeBytes(bytes);

  List<Vehicle> vehicles = [];

  for (var table in excel.tables.keys) {
    final sheet = excel.tables[table]!;
    
    // Skip header row
    for (int i = 1; i < sheet.maxRows; i++) {
      final row = sheet.row(i);
      if (row.isEmpty || row[0] == null || row[0]?.value == null) continue;

      final vehicleNumber = row[0]?.value.toString().trim() ?? '';
      if (vehicleNumber.isEmpty) continue;

      final ownerName = row.length > 1 ? row[1]?.value?.toString().trim() : null;
      final employeeId = row.length > 2 ? row[2]?.value?.toString().trim() : null;
      final vehicleType = row.length > 3 ? row[3]?.value?.toString().trim() : null;
      final phoneNumber = row.length > 4 ? row[4]?.value?.toString().trim() : null;
      final statusVal = row.length > 5 ? row[5]?.value?.toString().trim() : null;
      final status = (statusVal != null && statusVal.isNotEmpty) ? statusVal : 'Active';

      vehicles.add(Vehicle(
        vehicleNumber: vehicleNumber,
        ownerName: ownerName,
        employeeId: employeeId,
        vehicleType: vehicleType,
        phoneNumber: phoneNumber,
        status: status,
        createdDate: DateTime.now().toIso8601String(),
      ));
    }
  }

  return vehicles;
}
