import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 平均频谱包络（自绘柱状）。
/// 归一化后画出来，看的是"能量集中在低音区还是高频泛音多"，
/// 这正是区分洞箫（低频、泛音少）和拍板（宽带瞬态）的直观依据。
class SpectrumView extends StatelessWidget {
  const SpectrumView({
    super.key,
    required this.spectrum,
    this.height = 120,
    this.maxFreqLabel = '8k',
  });

  final List<double> spectrum;
  final double height;
  final String maxFreqLabel;

  @override
  Widget build(BuildContext context) {
    if (spectrum.isEmpty) {
      return SizedBox(height: height, child: const Center(child: Text('无频谱数据')));
    }
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _SpectrumPainter(
          spectrum: spectrum,
          color: Theme.of(context).colorScheme.tertiary,
          grid: Colors.black.withValues(alpha: 0.06),
        ),
      ),
    );
  }
}

class _SpectrumPainter extends CustomPainter {
  _SpectrumPainter({required this.spectrum, required this.color, required this.grid});

  final List<double> spectrum;
  final Color color;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    const padL = 6.0, padB = 6.0, padT = 6.0, padR = 6.0;
    final w = size.width - padL - padR;
    final h = size.height - padB - padT;
    if (w <= 0 || h <= 0) return;

    final maxV = spectrum.reduce(math.max);
    final barW = w / spectrum.length;

    for (var i = 0; i < spectrum.length; i++) {
      final v = maxV <= 0 ? 0.0 : (spectrum[i] / maxV).clamp(0.0, 1.0);
      final barH = h * v;
      final rect = Rect.fromLTWH(
        padL + i * barW,
        padT + h - barH,
        math.max(barW - 1, 1),
        barH,
      );
      // 低频用主色、高频用辅助色，视觉上区分"基音 vs 泛音"
      final isLow = i < spectrum.length / 3;
      canvas.drawRect(
        rect,
        Paint()
          ..color = isLow
              ? color
              : color.withValues(alpha: 0.55),
      );
    }

    canvas.drawLine(
      Offset(padL, padT + h),
      Offset(padL + w, padT + h),
      Paint()
        ..color = grid
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _SpectrumPainter old) =>
      old.spectrum != spectrum || old.color != color;
}
