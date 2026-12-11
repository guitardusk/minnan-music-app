import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// 宣纸纹理层：铺在页面最底下的一层极淡噪点与纤维。
///
/// 为什么不直接用一张纹理图：
/// 图片在深色/浅色主题下都要调，而且要额外占几百 KB；
/// 用 CustomPainter 画固定种子的噪点，只消耗一次绘制，
/// 尺寸再大也不会糊，体积为零。
///
/// 参数刻意压得很低（alpha 0.015–0.045）：
/// 目的是"看起来像纸"，而不是"看到一堆点"。
class PaperTexture extends StatelessWidget {
  const PaperTexture({super.key, this.density = 1.0});

  final double density;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        painter: _PaperPainter(density: density),
        size: Size.infinite,
      ),
    );
  }
}

class _PaperPainter extends CustomPainter {
  _PaperPainter({required this.density});

  final double density;

  /// 固定种子：每次启动纹理位置一致，不会"闪烁"
  static final List<_Speck> _specks = _genSpecks();
  static final List<_Fiber> _fibers = _genFibers();

  static List<_Speck> _genSpecks() {
    final r = math.Random(20261209);
    return List.generate(900, (_) {
      return _Speck(
        x: r.nextDouble(),
        y: r.nextDouble(),
        radius: 0.5 + r.nextDouble() * 1.5,
        alpha: 0.012 + r.nextDouble() * 0.030,
      );
    });
  }

  static List<_Fiber> _genFibers() {
    final r = math.Random(7788);
    return List.generate(46, (_) {
      return _Fiber(
        x: r.nextDouble(),
        y: r.nextDouble(),
        len: 0.04 + r.nextDouble() * 0.16,
        vertical: r.nextBool(),
        alpha: 0.010 + r.nextDouble() * 0.016,
      );
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    // 纤维：极淡的短线段，模拟纸的帘纹
    final fiberPaint = Paint()..strokeCap = StrokeCap.round;
    for (final f in _fibers) {
      fiberPaint
        ..color = AppTheme.ink.withValues(alpha: f.alpha * density)
        ..strokeWidth = 0.8;
      final x = f.x * size.width;
      final y = f.y * size.height;
      final d = f.len * (f.vertical ? size.height : size.width);
      canvas.drawLine(
        Offset(x, y),
        f.vertical ? Offset(x, y + d) : Offset(x + d, y),
        fiberPaint,
      );
    }

    // 噪点：像纸浆里的小杂质
    final speckPaint = Paint();
    for (final s in _specks) {
      speckPaint.color = AppTheme.ink.withValues(alpha: s.alpha * density);
      canvas.drawCircle(
        Offset(s.x * size.width, s.y * size.height),
        s.radius,
        speckPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PaperPainter old) =>
      old.density != density;
}

class _Speck {
  const _Speck({
    required this.x,
    required this.y,
    required this.radius,
    required this.alpha,
  });
  final double x;
  final double y;
  final double radius;
  final double alpha;
}

class _Fiber {
  const _Fiber({
    required this.x,
    required this.y,
    required this.len,
    required this.vertical,
    required this.alpha,
  });
  final double x;
  final double y;
  final double len;
  final bool vertical;
  final double alpha;
}

/// 背景水印大字：一枚极淡的毛笔字压在页面上。
///
/// 古籍、碑帖常见"底纹大字"，作用是把空白填出层次，
/// 又不干扰前景。这里把 alpha 压到 0.035，只在余光里能看见。
class InkWatermark extends StatelessWidget {
  const InkWatermark({
    super.key,
    required this.text,
    this.size = 210,
    this.alpha = 0.035,
    this.angle = -0.12,
    this.alignment = Alignment.centerRight,
  });

  final String text;
  final double size;
  final double alpha;
  final double angle;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Align(
        alignment: alignment,
        child: Transform.rotate(
          angle: angle,
          child: Transform.translate(
            offset: Offset(size * 0.24, 0),
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'MaShanZheng',
                fontSize: size,
                height: 1,
                color: AppTheme.ink.withValues(alpha: alpha),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 卷终：列表末尾的收束题字。
///
/// 中文古书卷末常有"卷终""终"字样，用来告诉读者"到头了"。
/// 移动端列表通常什么也不放，滚到底突然没了；
/// 这里放两个字，比一句"到底了"更有味道也更安静。
class ScrollEnd extends StatelessWidget {
  const ScrollEnd({super.key, this.text = '卷终'});

  final String text;

  @override
  Widget build(BuildContext context) {
    // 两端各加一个"轴头"：像手卷收拢时的木轴，
    // 让这行题字有"卷到此为止"的实体感
    Widget axle() => Container(
          width: 5,
          height: 5,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppTheme.cinnabar.withValues(alpha: 0.28),
          ),
        );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 26),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          axle(),
          const SizedBox(width: 8),
          Container(
            width: 34,
            height: 1,
            color: AppTheme.ink.withValues(alpha: 0.10),
          ),
          const SizedBox(width: 12),
          Text(
            text,
            style: TextStyle(
              fontFamily: 'MaShanZheng',
              fontSize: 15,
              letterSpacing: 4,
              color: AppTheme.ink.withValues(alpha: 0.28),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 34,
            height: 1,
            color: AppTheme.ink.withValues(alpha: 0.10),
          ),
          const SizedBox(width: 8),
          axle(),
        ],
      ),
    );
  }
}
