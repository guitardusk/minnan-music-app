import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// 十二律圆盘：把 12 音级色谱画成古代"律管"式的环形排布。
///
/// 为什么不用柱状图：色谱本质是"十二个音级各占多少能量"，
/// 它天然是一个轮回的环（十二律），画成环形既符合中国乐律的传统，
/// 也一眼能看出"用了哪几个音、哪几个音没出现"——五声调式会明显缺五个扇区。
///
/// 交互：点/拖任意扇区，中心切换显示该音级的律名、音名与占比。
class ChromaDial extends StatefulWidget {
  const ChromaDial({
    super.key,
    required this.chroma,
    this.tonic = 'D',
    this.scaleType = '',
    this.size = 216,
  });

  final List<double> chroma;
  final String tonic;
  final String scaleType;
  final double size;

  @override
  State<ChromaDial> createState() => _ChromaDialState();
}

class _ChromaDialState extends State<ChromaDial> {
  int? _selected;

  static const _names = [
    'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'
  ];

  /// 十二律名（黄钟为 C，依次相生）
  static const _lvl = [
    '黄钟', '大吕', '太簇', '夹钟', '姑洗', '仲吕',
    '蕤宾', '林钟', '夷则', '南吕', '无射', '应钟'
  ];

  @override
  Widget build(BuildContext context) {
    if (widget.chroma.length < 12) return const SizedBox.shrink();
    final tonicPc = math.max(0, _names.indexOf(widget.tonic));
    // 五声音级（相对主音）：宫 商 角 徵 羽
    const pent = [0, 2, 4, 7, 9];
    final isPent = <int>{
      for (final p in pent) (tonicPc + p) % 12,
    };

    return GestureDetector(
      onTapDown: (d) => _pick(d.localPosition, tonicPc, isPent),
      onHorizontalDragUpdate: (d) => _pick(d.localPosition, tonicPc, isPent),
      onHorizontalDragEnd: (_) => setState(() => _selected = null),
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: CustomPaint(
          painter: _DialPainter(
            chroma: widget.chroma,
            tonicPc: tonicPc,
            pentSet: isPent,
            selected: _selected,
            names: _names,
            lvl: _lvl,
            scaleType: widget.scaleType,
          ),
        ),
      ),
    );
  }

  void _pick(Offset p, int tonicPc, Set<int> isPent) {
    final c = Offset(widget.size / 2, widget.size / 2);
    final v = p - c;
    final dist = v.distance;
    if (dist < widget.size * 0.16 || dist > widget.size * 0.5) {
      setState(() => _selected = null);
      return;
    }
    // atan2 的 0 在右侧，圆盘从 12 点方向起算，所以 +90°
    var deg = (math.atan2(v.dy, v.dx) * 180 / math.pi) + 90;
    if (deg < 0) deg += 360;
    setState(() => _selected = ((deg / 30).floor()) % 12);
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter({
    required this.chroma,
    required this.tonicPc,
    required this.pentSet,
    required this.selected,
    required this.names,
    required this.lvl,
    required this.scaleType,
  });

  final List<double> chroma;
  final int tonicPc;
  final Set<int> pentSet;
  final int? selected;
  final List<String> names;
  final List<String> lvl;
  final String scaleType;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final maxR = size.width * 0.36; // 扇区外缘
    final innerR = size.width * 0.155; // 扇区内缘（留出中心文字区）
    final maxV = chroma.reduce(math.max);

    // ---- 12 个扇区 ----
    for (var i = 0; i < 12; i++) {
      final v = maxV <= 0 ? 0.0 : chroma[i] / maxV;
      // 半径：即使能量很小也留一点，避免看起来"断掉"
      final len = (maxR - innerR) * (0.12 + 0.88 * v);
      final mid = innerR + len / 2;

      final isTonic = i == tonicPc;
      final inPent = pentSet.contains(i);
      final isSel = selected == i;

      Color color;
      if (isTonic) {
        color = AppTheme.cinnabar;
      } else if (inPent) {
        color = AppTheme.indigo.withValues(alpha: 0.30 + 0.45 * v);
      } else {
        color = AppTheme.ink.withValues(alpha: 0.06 + 0.10 * v);
      }
      if (isSel) color = color.withValues(alpha: 0.95);

      final start = (-90 + i * 30) * math.pi / 180;
      const sweep = 28 * math.pi / 180; // 留 2° 缝
      final rect = Rect.fromCircle(center: c, radius: mid);

      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = len
          ..strokeCap = StrokeCap.round
          ..color = color,
      );

      // 主音：外圈加一道朱砂细弧，像标了"宫"的律管
      if (isTonic) {
        canvas.drawArc(
          Rect.fromCircle(center: c, radius: maxR + 7),
          start,
          sweep,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..strokeCap = StrokeCap.round
            ..color = AppTheme.cinnabar.withValues(alpha: 0.55),
        );
      }

      // 外侧音名
      final labelR = maxR + 18;
      final ang = (-90 + i * 30 + 14) * math.pi / 180;
      final lp = c + Offset(math.cos(ang) * labelR, math.sin(ang) * labelR);
      _text(
        canvas,
        names[i],
        lp,
        7.5,
        isTonic
            ? AppTheme.cinnabar
            : (inPent
                ? AppTheme.inkSoft.withValues(alpha: 0.75)
                : AppTheme.inkSoft.withValues(alpha: 0.3)),
        center: true,
      );
    }

    // ---- 中心文字 ----
    if (selected == null) {
      _text(canvas, names[tonicPc], c + const Offset(0, -10), 26,
          AppTheme.cinnabar, center: true, bold: true);
      _text(canvas, '主音', c + const Offset(0, 12), 8.5,
          AppTheme.inkSoft.withValues(alpha: 0.8), center: true);
      if (scaleType.isNotEmpty) {
        _text(canvas, scaleType, c + const Offset(0, 26), 9,
            AppTheme.indigo.withValues(alpha: 0.85), center: true);
      }
    } else {
      final i = selected!;
      _text(canvas, lvl[i], c + const Offset(0, -14), 15,
          i == tonicPc ? AppTheme.cinnabar : AppTheme.ink,
          center: true, bold: true);
      _text(canvas, names[i], c + const Offset(0, 6), 10,
          AppTheme.inkSoft.withValues(alpha: 0.85), center: true);
      _text(canvas, '${(chroma[i] * 100).toStringAsFixed(1)}%',
          c + const Offset(0, 22), 11, AppTheme.ink, center: true, bold: true);
    }
  }

  void _text(Canvas canvas, String s, Offset at, double size, Color color,
      {bool center = false, bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontSize: size,
          color: color,
          fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
          height: 1.1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center ? at - Offset(tp.width / 2, tp.height / 2) : at);
  }

  @override
  bool shouldRepaint(covariant _DialPainter old) =>
      old.chroma != chroma || old.selected != selected || old.tonicPc != tonicPc;
}
