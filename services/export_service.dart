import 'dart:convert';
import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/models.dart';

/// 导出：曲库 CSV / JSON，单曲听辨报告（Markdown 文本）。
///
/// V1 不做 PDF：PDF 需要拖一个字体子集进包（否则中文变方框），
/// 体积和坑都不小。Markdown 报告在手机上一键分享到微信/邮件，实用性一样。
/// V2 再加 PDF。
class ExportService {
  ExportService._();
  static final ExportService instance = ExportService._();

  static const _csvHead =
      'id,曲名,乐种,分类,管门,乐器,演奏者,地区,来源,授权,时长秒,听辨状态,创建时间';

  /// 导出全库曲目为 CSV（UTF-8 BOM，Excel 打开不乱码）
  Future<File> exportLibraryCsv(List<Track> tracks) async {
    final sb = StringBuffer();
    sb.write('\uFEFF');
    sb.writeln(_csvHead);
    for (final t in tracks) {
      sb.writeln([
        t.id ?? '',
        _csv(t.title),
        _csv(t.genre),
        _csv(t.subtype ?? ''),
        _csv(t.men ?? ''),
        _csv(t.instruments.join('/')),
        _csv(t.performer ?? ''),
        _csv(t.region ?? ''),
        _csv(t.source ?? ''),
        _csv(t.license ?? ''),
        (t.durationMs / 1000).toStringAsFixed(1),
        t.analysisStatus,
        DateFormat('yyyy-MM-dd HH:mm').format(t.createdAt),
      ].join(','));
    }
    final f = await _newFile('闽南乐库_${_stamp()}.csv');
    await f.writeAsString(sb.toString(), flush: true);
    return f;
  }

  Future<File> exportLibraryJson(List<Track> tracks) async {
    final f = await _newFile('闽南乐库_${_stamp()}.json');
    await f.writeAsString(
      const JsonEncoder.withIndent('  ').convert(tracks.map((e) => e.toMap()).toList()),
      flush: true,
    );
    return f;
  }

  /// 单曲听辨报告（给人看的 Markdown）
  Future<File> exportAnalysisReport(Track track, AnalysisResult r) async {
    final sb = StringBuffer();
    sb.writeln('# 听辨报告 · ${track.title}');
    sb.writeln();
    sb.writeln('- 乐种：${track.genre}${track.subtype == null ? '' : '（${track.subtype}）'}');
    sb.writeln('- 管门（元数据）：${track.men ?? '未填'}');
    sb.writeln('- 演奏/演唱：${track.performer ?? '未填'}');
    sb.writeln('- 时长：${r.durationSec.toStringAsFixed(1)} 秒');
    sb.writeln('- 分析时间：${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())}');
    sb.writeln();
    sb.writeln('## 乐理判定');
    sb.writeln();
    sb.writeln('| 项目 | 结果 |');
    sb.writeln('| --- | --- |');
    sb.writeln('| 主音 | ${r.tonic} |');
    sb.writeln('| 音阶类型 | ${r.scaleType} |');
    sb.writeln('| 推测管门 | ${r.menGuess}（置信度 ${(r.menConfidence * 100).toStringAsFixed(0)}%） |');
    sb.writeln('| 速度 | ${r.tempo.toStringAsFixed(1)} BPM |');
    sb.writeln();
    sb.writeln('## 乐器识别');
    sb.writeln();
    sb.writeln('| 乐器 | 置信度 | 判定依据 |');
    sb.writeln('| --- | --- | --- |');
    for (final i in r.instruments) {
      sb.writeln(
          '| ${i.name} | ${(i.score * 100).toStringAsFixed(0)}% | ${i.evidence} |');
    }
    sb.writeln();
    sb.writeln('## 说明');
    sb.writeln();
    sb.writeln('> 本报告由设备端离线分析生成。V1 的乐器识别基于频谱特征规则，');
    sb.writeln('> 准确率受录音质量、乐器编制、混响影响，仅供参考；');
    sb.writeln('> 管门判定需结合谱字与传承习惯核对。');
    sb.writeln();
    sb.writeln('### 色谱（12 音级相对能量）');
    sb.writeln();
    const names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
    for (var i = 0; i < r.chroma.length && i < 12; i++) {
      final bar = '█' * (r.chroma[i] * 40).round().clamp(0, 40);
      sb.writeln('- ${names[i].padRight(3)} $bar ${(r.chroma[i] * 100).toStringAsFixed(1)}%');
    }

    final f = await _newFile(
        '听辨报告_${track.title}_${_stamp()}.md');
    await f.writeAsString(sb.toString(), flush: true);
    return f;
  }

  /// 弹系统分享面板
  Future<void> share(File file) async {
    await Share.shareXFiles([XFile(file.path)],
        subject: p.basename(file.path));
  }

  Future<File> _newFile(String name) async {
    final dir = await getTemporaryDirectory();
    final exportDir = Directory(p.join(dir.path, 'exports'));
    if (!await exportDir.exists()) await exportDir.create(recursive: true);
    final safe = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final f = File(p.join(exportDir.path, safe));
    if (await f.exists()) await f.delete();
    return f;
  }

  String _csv(String v) {
    final s = v.replaceAll('"', '""');
    return '"$s"';
  }

  String _stamp() => DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
}
