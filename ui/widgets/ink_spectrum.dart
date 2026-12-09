import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// 水墨声纹：把平均频谱画成一排"墨点晕染"，而不是标准柱状图。
///
/// 做法：每个频段画一个半透明的圆，低频偏靛蓝（洞箫、三弦的底音区），
/// 高频偏朱砂淡色（琵琶、拍板的泛音与瞬态），圆点叠在一起自然形成墨迹感。
/// 比柱状图更贴近"在宣纸上留下的声纹"这个意象，也更容易看出能量重心。
class InkSpectrum extends StatelessWidget {
  const InkSpectrum({
    super.key,
    required this.spectrum,
    this.height = 132,
  });

  final List<double> spectrum;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (spectrum.isEmpty) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text('无频谱数据',
              style: TextStyle(fontSize: 12, color: AppTheme.inkSoft)),
        ),
      );
    }
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _InkPainter(spectrum)),
    );
  }
}

class _InkPainter extends CustomPainter {
  _InkPainter(this.spectrum);

  final List<double> spectrum;

  @override
  void paint(Canvas canvas, Size size) {
    const padL = 10.0, padR = 10.0, padT = 12.0, padB = 18.0;
    final w = size.width - padL - padR;
    final h = size.height - padT - padB;
    if (w <= 0 || h <= 0) return;

    final maxV = spectrum.reduce(math.max);
    final n = spectrum.length;
    final stepX = w / math.max(n - 1, 1);
    final baseY = padT + h;

    // ---- 基线上的淡墨扫笔：给整张图一个"纸面" ----
    canvas.drawLine(
      Offset(padL, baseY),
      Offset(padL + w, baseY),
      Paint()
        ..color = AppTheme.ink.withValues(alpha: 0.12)
        ..strokeWidth = 1,
    );

    // ---- 墨点 ----
    for (var i = 0; i < n; i++) {
      final v = maxV <= 0 ? 0.0 : spectrum[i] / maxV;
      final x = padL + i * stepX;
      final r = 1.6 + 11.0 * v; // 半径随能量
      final y = baseY - (h * 0.86) * v;

      // 低频→靛蓝，中段→墨，高频→朱砂淡
      final t = i / math.max(n - 1, 1);
      Color core;
      if (t < 0.34) {
        core = AppTheme.indigo;
      } else if (t < 0.67) {
        core = AppTheme.ink;
      } else {
        core = AppTheme.cinnabar;
      }

      // 外层晕：大一圈的极淡色
      canvas.drawCircle(
        Offset(x, y),
        r * 2.1,
        Paint()..color = core.withValues(alpha: 0.055 + 0.10 * v),
      );
      // 中层
      canvas.drawCircle(
        Offset(x, y),
        r,
        Paint()..color = core.withValues(alpha: 0.16 + 0.30 * v),
      );
      // 芯：只有强能量处才点实，弱的地方保持"飞白"
      if (v > 0.55) {
        canvas.drawCircle(
          Offset(x, y),
          r * 0.42,
          Paint()..color = core.withValues(alpha: 0.55 + 0.3 * v),
        );
      }

      // 从圆点垂到基线的淡墨丝，像墨滴拖出的痕
      if (v > 0.3) {
        canvas.drawLine(
          Offset(x, y + r * 1.2),
          Offset(x, baseY),
          Paint()
            ..color = core.withValues(alpha: 0.06)
            ..strokeWidth = math.max(1, r * 0.5),
        );
      }
    }

    // ---- 频段标注 ----
    _text(canvas, '低', Offset(padL, baseY + 4), 8.5,
        AppTheme.inkSoft.withValues(alpha: 0.55));
    _text(canvas, '高', Offset(padL + w - 8, baseY + 4), 8.5,
        AppTheme.inkSoft.withValues(alpha: 0.55));
  }

  void _text(Canvas canvas, String s, Offset at, double size, Color color) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontSize: size, color: color)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at);
  }

  @override
  bool shouldRepaint(covariant _InkPainter old) => old.spectrum != spectrum;
}
