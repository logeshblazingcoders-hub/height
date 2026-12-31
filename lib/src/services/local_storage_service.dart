import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import '../models/measurement_record.dart';

class LocalStorageService {
  static final LocalStorageService instance = LocalStorageService._();
  LocalStorageService._();

  Database? _db;

  Future<Database> _getDb() async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dbPath, 'smart_height_history.db'),
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE measurements (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            label TEXT NOT NULL,
            height_cm REAL NOT NULL,
            feet INTEGER NOT NULL,
            inches REAL NOT NULL,
            confidence_percent REAL NOT NULL,
            std_dev_cm REAL NOT NULL,
            device_tier TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
      },
    );
    return _db!;
  }

  Future<int> insertMeasurement(MeasurementRecord record) async {
    final db = await _getDb();
    return db.insert('measurements', record.toMap());
  }

  Future<List<MeasurementRecord>> getMeasurements() async {
    final db = await _getDb();
    final rows = await db.query('measurements', orderBy: 'created_at DESC');
    return rows.map(MeasurementRecord.fromMap).toList();
  }

  Future<void> deleteMeasurement(int id) async {
    final db = await _getDb();
    await db.delete('measurements', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> clearAllMeasurements() async {
    final db = await _getDb();
    await db.delete('measurements');
  }

  Future<AppSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return AppSettings(
      targetCamHeightM: prefs.getDouble('targetCamHeightM') ?? 1.0,
      targetDistanceM: prefs.getDouble('targetDistanceM') ?? 3.0,
      maxTiltDeg: prefs.getDouble('maxTiltDeg') ?? 4.5,
      confidenceThreshold: prefs.getDouble('confidenceThreshold') ?? 70.0,
      preferMetric: prefs.getBool('preferMetric') ?? true,
      autoCapture: prefs.getBool('autoCapture') ?? true,
      voiceGuidance: prefs.getBool('voiceGuidance') ?? true,
      hapticFeedback: prefs.getBool('hapticFeedback') ?? true,
    );
  }

  Future<void> saveSettings(AppSettings s) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('targetCamHeightM', s.targetCamHeightM);
    await prefs.setDouble('targetDistanceM', s.targetDistanceM);
    await prefs.setDouble('maxTiltDeg', s.maxTiltDeg);
    await prefs.setDouble('confidenceThreshold', s.confidenceThreshold);
    await prefs.setBool('preferMetric', s.preferMetric);
    await prefs.setBool('autoCapture', s.autoCapture);
    await prefs.setBool('voiceGuidance', s.voiceGuidance);
    await prefs.setBool('hapticFeedback', s.hapticFeedback);
  }
}
