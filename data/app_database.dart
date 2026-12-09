import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// 本地 SQLite 数据库。
///
/// 两张表：
///  - tracks   曲目元数据
///  - analyses 听辨结果（1 曲 1 结果，用 track_id 做主键，重跑就覆盖）
///
/// 为什么单独存 analyses：音频分析一次要几秒到几十秒，
/// 结果必须缓存，不能每次打开详情页都重算。
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  Database? _db;

  Future<Database> get db async {
    if (_db != null) return _db!;
    final dir = await getDatabasesPath();
    final path = p.join(dir, 'minnan_music.db');
    _db = await openDatabase(
      path,
      version: 1,
      onCreate: (d, v) async {
        await d.execute('''
          CREATE TABLE tracks (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            genre TEXT NOT NULL,
            subtype TEXT,
            men TEXT,
            instruments TEXT,
            performer TEXT,
            region TEXT,
            source TEXT,
            license TEXT,
            file_path TEXT NOT NULL,
            duration_ms INTEGER DEFAULT 0,
            note TEXT,
            created_at TEXT NOT NULL,
            analysis_status TEXT DEFAULT 'none'
          )
        ''');
        await d.execute('''
          CREATE TABLE analyses (
            track_id INTEGER PRIMARY KEY,
            payload TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
        await d.execute('CREATE INDEX idx_tracks_genre ON tracks(genre)');
        await d.execute('CREATE INDEX idx_tracks_men ON tracks(men)');
      },
    );
    return _db!;
  }

  /// 分析结果存成一条 JSON 文本，读时再解析。
  /// 用 TEXT 存而不是拆列，是为了 V2 加字段时不用改表结构。
  Future<void> saveAnalysisPayload(int trackId, Map<String, Object?> payload) async {
    final d = await db;
    await d.insert(
      'analyses',
      {
        'track_id': trackId,
        'payload': jsonEncode(payload),
        'created_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, Object?>?> loadAnalysisPayload(int trackId) async {
    final d = await db;
    final rows = await d.query('analyses',
        where: 'track_id = ?', whereArgs: [trackId], limit: 1);
    if (rows.isEmpty) return null;
    return Map<String, Object?>.from(
        jsonDecode(rows.first['payload'] as String) as Map);
  }

  Future<void> clearAnalysis(int trackId) async {
    final d = await db;
    await d.delete('analyses', where: 'track_id = ?', whereArgs: [trackId]);
  }
}
