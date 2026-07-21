import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DatabaseHelper {
  static const _databaseName = "VehicleIQ.db";
  static const _databaseVersion = 1;

  static const tableVehicles = 'vehicles';
  static const tableScanLogs = 'scan_logs';

  // Singleton instance
  DatabaseHelper._privateConstructor();
  static final DatabaseHelper instance = DatabaseHelper._privateConstructor();

  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    String path = join(await getDatabasesPath(), _databaseName);
    return await openDatabase(
      path,
      version: _databaseVersion,
      onCreate: _onCreate,
    );
  }

  Future _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $tableVehicles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        vehicle_number TEXT UNIQUE NOT NULL,
        owner_name TEXT,
        employee_id TEXT,
        status TEXT,
        created_date TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE $tableScanLogs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        vehicle_number TEXT NOT NULL,
        owner_name TEXT,
        employee_id TEXT,
        scan_date TEXT NOT NULL,
        scan_result TEXT NOT NULL
      )
    ''');
  }

  Future<void> clearHistory() async {
    Database db = await instance.database;
    await db.delete(tableScanLogs);
  }
}
