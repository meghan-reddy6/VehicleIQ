import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DatabaseHelper {
  static const _databaseName = "VehicleIQ.db";
  static const _databaseVersion = 3;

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
      onUpgrade: _onUpgrade,
    );
  }

  Future _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $tableVehicles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        vehicle_number TEXT UNIQUE NOT NULL,
        owner_name TEXT,
        employee_id TEXT,
        vehicle_type TEXT,
        phone_number TEXT,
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
        phone_number TEXT,
        scan_date TEXT NOT NULL,
        scan_result TEXT NOT NULL
      )
    ''');
  }

  Future _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('DROP TABLE IF EXISTS $tableVehicles');
      await db.execute('DROP TABLE IF EXISTS $tableScanLogs');
      await _onCreate(db, newVersion);
    } else if (oldVersion == 2 && newVersion == 3) {
      await db.execute('ALTER TABLE $tableVehicles ADD COLUMN phone_number TEXT;');
      await db.execute('ALTER TABLE $tableScanLogs ADD COLUMN phone_number TEXT;');
    }
  }

  Future<void> clearHistory() async {
    Database db = await instance.database;
    await db.delete(tableScanLogs);
  }
}
