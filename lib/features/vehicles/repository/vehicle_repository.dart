import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import '../../../core/database/database_helper.dart';
import '../models/vehicle_model.dart';
import '../../history/models/scan_log_model.dart';

final vehicleRepositoryProvider = Provider<VehicleRepository>((ref) {
  return VehicleRepository();
});

class VehicleRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<int> insertVehicle(Vehicle vehicle) async {
    Database db = await _dbHelper.database;
    return await db.insert(
      DatabaseHelper.tableVehicles,
      vehicle.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> insertVehiclesBatch(List<Vehicle> vehicles) async {
    Database db = await _dbHelper.database;
    Batch batch = db.batch();
    for (var vehicle in vehicles) {
      batch.insert(
        DatabaseHelper.tableVehicles,
        vehicle.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<int> updateVehicle(Vehicle vehicle) async {
    Database db = await _dbHelper.database;
    return await db.update(
      DatabaseHelper.tableVehicles,
      vehicle.toMap(),
      where: 'id = ?',
      whereArgs: [vehicle.id],
    );
  }

  Future<List<Vehicle>> getVehicles() async {
    Database db = await _dbHelper.database;
    List<Map<String, dynamic>> maps = await db.query(DatabaseHelper.tableVehicles);
    return List.generate(maps.length, (i) {
      return Vehicle.fromMap(maps[i]);
    });
  }

  Future<Vehicle?> getVehicleByNumber(String vehicleNumber) async {
    Database db = await _dbHelper.database;
    List<Map<String, dynamic>> maps = await db.query(
      DatabaseHelper.tableVehicles,
      where: 'vehicle_number = ?',
      whereArgs: [vehicleNumber],
    );
    if (maps.isNotEmpty) {
      return Vehicle.fromMap(maps.first);
    }
    return null;
  }

  Future<int> deleteVehicle(int id) async {
    Database db = await _dbHelper.database;
    return await db.delete(
      DatabaseHelper.tableVehicles,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // Scan Logs
  Future<int> insertScanLog(ScanLog log) async {
    Database db = await _dbHelper.database;
    
    // Extract just the date part (dd-MM-yyyy) from the full date-time string
    String datePart = log.scanDate.substring(0, 10);
    
    // Check if a log for this vehicle already exists on this specific day WITH THE SAME STATUS
    List<Map<String, dynamic>> existingLogs = await db.query(
      DatabaseHelper.tableScanLogs,
      where: 'vehicle_number = ? AND scan_date LIKE ? AND scan_result = ?',
      whereArgs: [log.vehicleNumber, '$datePart%', log.scanResult],
    );

    if (existingLogs.isNotEmpty) {
      // Update the existing record with the new, latest time, but preserve the original scan_result
      return await db.update(
        DatabaseHelper.tableScanLogs,
        {
          'scan_date': log.scanDate,
          'owner_name': log.ownerName,
          'employee_id': log.employeeId,
          'phone_number': log.phoneNumber,
        },
        where: 'id = ?',
        whereArgs: [existingLogs.first['id']],
      );
    } else {
      // Insert a brand new log
      return await db.insert(
        DatabaseHelper.tableScanLogs,
        log.toMap(),
      );
    }
  }

  Future<List<ScanLog>> getScanLogs() async {
    Database db = await _dbHelper.database;
    List<Map<String, dynamic>> maps = await db.query(
      DatabaseHelper.tableScanLogs,
      orderBy: 'id DESC',
    );
    return List.generate(maps.length, (i) {
      return ScanLog.fromMap(maps[i]);
    });
  }
}
