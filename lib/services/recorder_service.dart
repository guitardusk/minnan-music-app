import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// 现场录音（听辨工作台用）。
///
/// 录成 wav（16kHz 单声道）是刻意的选择：
///  - 分析引擎只需要 16k 就能覆盖到 8kHz，闽南音乐的主要能量都在这以下；
///  - 不做压缩，省掉一层编码损耗，基频估计更准。
/// 如果要保存高质量素材，把 sampleRate 改成 44100。
class RecorderService {
  RecorderService._();
  static final RecorderService instance = RecorderService._();

  final AudioRecorder _rec = AudioRecorder();
  String? _path;

  /// 是否有麦克风权限
  Future<bool> hasPermission() => _rec.hasPermission();

  Future<void> start() async {
    final dir = await getTemporaryDirectory();
    final path = p.join(
        dir.path, 'rec_${DateTime.now().millisecondsSinceEpoch}.wav');
    await _rec.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
        autoGain: true,
        echoCancel: false, // 听辨要保留原始音色，关掉回声消除
        noiseSuppress: false, // 同理，降噪会削掉乐器的高频泛音
      ),
      path: path,
    );
    _path = path;
  }

  /// 停止并返回录音文件路径（没有录音返回 null）
  Future<String?> stop() async {
    final out = await _rec.stop();
    final result = out ?? _path;
    _path = null;
    return (result != null && File(result).existsSync()) ? result : null;
  }

  Future<void> cancel() async {
    await _rec.cancel();
    _path = null;
  }

  Future<void> dispose() => _rec.dispose();
}
