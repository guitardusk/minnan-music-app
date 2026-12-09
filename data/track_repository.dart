import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/models.dart';
import 'app_database.dart';

/// 数据访问层：曲库的增删改查、搜索、示例数据灌入。
/// 页面只跟这一层打交道，不直接写 SQL。
class TrackRepository {
  TrackRepository(this._db);
  final AppDatabase _db;

  factory TrackRepository.instance() => TrackRepository(AppDatabase.instance);

  // ---------------- 查询 ----------------

  Future<List<Track>> list({
    String? genre,
    String? men,
    String? instrument,
    String? region,
    String? keyword,
    int limit = 500,
  }) async {
    final d = await _db.db;
    final where = <String>[];
    final args = <Object?>[];

    if (genre != null && genre.isNotEmpty) {
      where.add('genre = ?');
      args.add(genre);
    }
    if (men != null && men.isNotEmpty) {
      where.add('men = ?');
      args.add(men);
    }
    if (region != null && region.isNotEmpty) {
      where.add('region = ?');
      args.add(region);
    }
    // instruments 存成 "洞箫|二弦" 这种，用 LIKE 做包含匹配足够用
    if (instrument != null && instrument.isNotEmpty) {
      where.add('instruments LIKE ?');
      args.add('%$instrument%');
    }
    if (keyword != null && keyword.trim().isNotEmpty) {
      // 曲名 / 演奏者 / 备注 / 乐种 全部参与模糊搜索
      final k = '%${keyword.trim()}%';
      where.add(
          '(title LIKE ? OR IFNULL(performer,\'\') LIKE ? OR IFNULL(note,\'\') LIKE ? OR genre LIKE ? OR IFNULL(men,\'\') LIKE ?)');
      args.addAll([k, k, k, k, k]);
    }

    final rows = await d.query(
      'tracks',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: where.isEmpty ? null : args,
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return rows.map(Track.fromMap).toList();
  }

  Future<Track?> byId(int id) async {
    final d = await _db.db;
    final rows = await d.query('tracks', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return Track.fromMap(rows.first);
  }

  Future<int> count() async {
    final d = await _db.db;
    final r = await d.rawQuery('SELECT COUNT(*) AS c FROM tracks');
    return (r.first['c'] as int?) ?? 0;
  }

  /// 首页乐种分布：返回 {乐种: 数量}
  Future<Map<String, int>> genreCounts() async {
    final d = await _db.db;
    final r = await d.rawQuery(
        'SELECT genre, COUNT(*) AS c FROM tracks GROUP BY genre ORDER BY c DESC');
    return {
      for (final row in r) (row['genre'] as String? ?? '其他'): (row['c'] as int? ?? 0)
    };
  }

  // ---------------- 写入 ----------------

  Future<int> insert(Track t) async {
    final d = await _db.db;
    final map = t.toMap()..remove('id');
    return d.insert('tracks', map);
  }

  Future<void> update(Track t) async {
    final d = await _db.db;
    await d.update('tracks', t.toMap(), where: 'id = ?', whereArgs: [t.id]);
  }

  Future<void> delete(int id) async {
    final d = await _db.db;
    await d.delete('tracks', where: 'id = ?', whereArgs: [id]);
    await _db.clearAnalysis(id);
  }

  Future<void> setStatus(int id, String status) async {
    final d = await _db.db;
    await d.update('tracks', {'analysis_status': status},
        where: 'id = ?', whereArgs: [id]);
  }

  // ---------------- 分析结果缓存 ----------------

  Future<void> saveAnalysis(AnalysisResult r) =>
      _db.saveAnalysisPayload(r.trackId, r.toMap());

  Future<AnalysisResult?> loadAnalysis(int trackId) async {
    final payload = await _db.loadAnalysisPayload(trackId);
    if (payload == null) return null;
    return AnalysisResult.fromMap(trackId, payload);
  }

  // ---------------- 示例数据 ----------------

  /// 首次启动时灌入示例曲目元数据。
  ///
  /// 注意：这里只灌"元数据占位"，音频文件需要用户自己导入后关联，
  /// 因为示例音频的版权必须一条条核实（见 README 的素材清单）。
  Future<int> seedIfEmpty() async {
    if (await count() > 0) return 0;
    final raw = await rootBundle.loadString('assets/seed/seed_tracks.json');
    final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    var n = 0;
    for (final item in list) {
      // 占位条目没有音频，filePath 留空，界面会显示"待导入音频"
      await insert(Track(
        title: item['title'] as String,
        genre: item['genre'] as String,
        subtype: item['subtype'] as String?,
        men: item['men'] as String?,
        instruments: ((item['instruments'] as List?) ?? const []).cast<String>(),
        performer: item['performer'] as String?,
        region: item['region'] as String?,
        source: item['source'] as String?,
        license: item['license'] as String?,
        filePath: '',
        note: item['note'] as String?,
        createdAt: DateTime.now(),
        analysisStatus: 'none',
      ));
      n++;
    }
    return n;
  }

  /// 把用户选的文件"复制"进 App 私有目录再入库。
  ///
  /// 为什么不在原地引用：用户从微信/相册选的文件常放在临时目录，
  /// 系统清理后路径就失效，曲目会变成"文件丢失"。
  Future<String> copyIntoAppStorage(String srcPath) async {
    final dir = await getApplicationDocumentsDirectory();
    final audioDir = Directory(p.join(dir.path, 'audio'));
    if (!await audioDir.exists()) {
      await audioDir.create(recursive: true);
    }
    final name =
        '${DateTime.now().millisecondsSinceEpoch}_${p.basename(srcPath)}';
    final dest = p.join(audioDir.path, name);
    await File(srcPath).copy(dest);
    return dest;
  }
}
