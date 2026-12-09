import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 音高曲线（自绘，不依赖图表库）。
///
/// 为什么横轴用时间、纵轴用"对数频率"：
/// 音高感知是对数的，线性 Hz 画出来低音全挤在底部，看不出旋律走向。
/// 对数刻度下，音阶的每一级在图上间距相等，一眼能看出是五声还是七声。
class PitchCurve extends StatelessWidget {
  const PitchCurve({
    super.key,
    required this.time,
    required this.f0,
    this.height = 180,
  });

  final List<double> time; // 秒
  final List<double> f0; // Hz，0 表示该帧无音高
  final double height;

  @override
  Widget build(BuildContext context) {
    if (f0.isEmpty) {
      return SizedBox(
        height: height,
        child: const Center(child: Text('没有可画的音高数据')),
      );
    }
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _PitchPainter(
          time: time,
          f0: f0,
          line: Theme.of(context).colorScheme.primary,
          grid: Colors.black.withValues(alpha: 0.06),
          axisText: Colors.black.withValues(alpha: 0.45),
        ),
      ),
    );
  }
}

class _PitchPainter extends CustomPainter {
  _PitchPainter({
    required this.time,
    required this.f0,
    required this.line,
    required this.grid,
    required this.axisText,
  });

  final List<double> time;
  final List<double> f0;
  final Color line;
  final Color grid;
  final Color axisText;

  // 显示范围固定成 80–1200Hz，覆盖人声与南音主要乐器
  static const _minHz = 80.0;
  static const _maxHz = 1200.0;

  @override
  void paint(Canvas canvas, Size size) {
    const padL = 34.0, padB = 18.0, padT = 8.0, padR = 8.0;
    final w = size.width - padL - padR;
    final h = size.height - padB - padT;
    if (w <= 0 || h <= 0) return;

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    final textStyle = TextStyle(color: axisText, fontSize: 9);

    // 横向参考线：每个八度一条（C2/C3/C4/C5）
    for (final base in [130.8, 261.6, 523.3, 1046.5]) {
      final y = padT + h * (1 - _norm(base));
      canvas.drawLine(Offset(padL, y), Offset(padL + w, y), gridPaint);
      _drawText(canvas, '${(base).round()}', Offset(0, y - 5), textStyle);
    }

    final tMax = time.isEmpty ? 1.0 : math.max(time.last, 0.001);

    // 把连续有声帧连成线；遇到无声帧（0）断开，不要跨过静音硬连
    final path = Path();
    var penDown = false;
    for (var i = 0; i < f0.length; i++) {
      final v = f0[i];
      if (v <= 0) {
        penDown = false;
        continue;
      }
      final x = padL + w * ((i < time.length ? time[i] : i * 0.02) / tMax).clamp(0.0, 1.0);
      final y = padT + h * (1 - _norm(v));
      if (!penDown) {
        path.moveTo(x, y);
        penDown = true;
      } else {
        path.lineTo(x, y);
      }
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round,
    );

    // 底部时间轴
    _drawText(canvas, '0s', Offset(padL, padT + h + 3), textStyle);
    _drawText(canvas, '${tMax.toStringAsFixed(0)}s',
        Offset(padL + w - 20, padT + h + 3), textStyle);
  }

  /// 对数归一化到 0~1
  double _norm(double hz) {
    final v = (math.log(hz / _minHz) / math.log(_maxHz / _minHz)).clamp(0.0, 1.0);
    return v;
  }

  void _drawText(Canvas canvas, String s, Offset at, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at);
  }

  @override
  bool shouldRepaint(covariant _PitchPainter old) =>
      old.f0 != f0 || old.time != time || old.line != line;
}
