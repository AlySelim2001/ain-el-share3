import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/report.dart';

/// Local outbox queue for offline-first reporting.
/// Stores reports on device; sync worker uploads when network is available.
/// IMPORTANT: no PII fields (name/phone/national id) are stored here.
class OfflineQueueService {
  static final OfflineQueueService instance = OfflineQueueService._internal();
  factory OfflineQueueService() => instance;
  OfflineQueueService._internal();

  static const _dbName = 'ain_el_share3_outbox.db';
  static const _table = 'outbox_reports';
  Database? _db;

  Future<Database> _open() async {
    if (_db != null) return _db!;
    final dir = await getApplicationDocumentsDirectory();
    final dbPath = p.join(dir.path, _dbName);
    _db = await openDatabase(
      dbPath,
      version: 1,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE $_table (
            id TEXT PRIMARY KEY,
            tenant_id TEXT NOT NULL,
            sector_id TEXT,
            service_code TEXT,
            description TEXT,
            local_image_path TEXT,
            exif_stripped INTEGER NOT NULL DEFAULT 0,
            lat REAL,
            lng REAL,
            location_source TEXT NOT NULL,
            landmark TEXT,
            created_at TEXT NOT NULL,
            status TEXT NOT NULL
          )
        ''');
        await db.execute(
            'CREATE INDEX idx_outbox_status ON $_table(status, created_at)');
      },
    );
    return _db!;
  }

  Future<void> enqueue(ReportDraft report) async {
    final db = await _open();
    await db.insert(_table, report.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<ReportDraft>> pending() async {
    final db = await _open();
    final rows = await db.query(
      _table,
      where: 'status = ?',
      whereArgs: [ReportStatus.pendingSync.name],
      orderBy: 'created_at DESC',
    );
    return rows.map(ReportDraft.fromMap).toList();
  }

  Future<List<ReportDraft>> all() async {
    final db = await _open();
    final rows = await db.query(_table, orderBy: 'created_at DESC');
    return rows.map(ReportDraft.fromMap).toList();
  }

  Future<void> markSynced(String id) async {
    final db = await _open();
    await db.update(_table, {'status': ReportStatus.synced.name},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<int> pendingCount() async {
    final db = await _open();
    final rows = await db.rawQuery(
        'SELECT COUNT(*) c FROM $_table WHERE status = ?',
        [ReportStatus.pendingSync.name]);
    return (rows.first['c'] as int?) ?? 0;
  }

  // close() removed: singleton lives for the app lifetime; main() should dispose it once on exit.
}
