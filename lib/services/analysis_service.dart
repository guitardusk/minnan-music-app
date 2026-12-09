import 'package:flutter/services.dart';

import '../models/models.dart';

/// 听辨引擎的 Flutter 侧入口。
///
/// 真正的计算在原生（Kotlin / Swift）里做，原因：
///  FFT、基频估计、色谱这些是逐帧数值运算，Dart 跑起来会慢十几倍，
///  而且拿不到硬件加速。
///
/// 通讯协议：MethodChannel('minnan/analysis')
///  method: analyzeFile  args: { path: String }  → 返回 Map（字段见 AnalysisResult）
///  method: cancel      无参数（分析中途取消）
class AnalysisService {
  AnalysisService._();
  static final AnalysisService instance = AnalysisService._();

  static const _channel = MethodChannel('minnan/analysis');

  /// 分析一个本地音频文件。失败抛 [AnalysisException]。
  Future<AnalysisResult> analyzeFile(int trackId, String path) async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'analyzeFile',
        {'path': path},
      );
      if (raw == null) {
        throw const AnalysisException('引擎没有返回结果，请确认音频文件可读。');
      }
      return AnalysisResult.fromMap(trackId, raw);
    } on PlatformException catch (e) {
      throw AnalysisException(_humanize(e));
    } on MissingPluginException {
      throw const AnalysisException(
          '听辨引擎未注册：请确认原生侧已注册 minnan/analysis 通道（见 README 第 4 节）。');
    }
  }

  Future<void> cancel() async {
    try {
      await _channel.invokeMethod('cancel');
    } catch (_) {
      // 取消失败不影响主流程，忽略
    }
  }

  /// 把原生的英文错误转成用户能看懂的话。
  String _humanize(PlatformException e) {
    switch (e.code) {
      case 'DECODE_FAILED':
        return '这个音频文件解不开，换 wav 或 m4a 再试一次。';
      case 'NO_AUDIO_STREAM':
        return '文件里没有音轨（可能是视频或图片）。';
      case 'TOO_SHORT':
        return '音频太短，至少要有 3 秒才能分析。';
      case 'NO_PITCH':
        return '这段音频里几乎听不到稳定音高（可能全是打击乐或环境噪声），只能给出频谱和乐器判断。';
      default:
        return '分析失败：${e.message ?? e.code}';
    }
  }
}

class AnalysisException implements Exception {
  const AnalysisException(this.message);
  final String message;
  @override
  String toString() => message;
}
