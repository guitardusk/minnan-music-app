import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// 音高绢带：把音高曲线画成一条带墨的绢，并在稳定音高上落下**工乂谱字**。
///
/// 和普通折线图的区别有三点：
///  1. 曲线下方有一层朱砂渐变的"墨晕"，视觉上像毛笔拖过宣纸
///  2. 每段稳定音高会标出对应的工尺谱字（工 / 六 / 士 / 一 / 乂），
///     这样看到的不是"Hz 数字"，而是南音自己的记谱语言
///  3. 可以用手指在图上拖动，实时读出那一刻的时间、音名、谱字与频率
///
/// 谱字映射按南音工乂谱的惯例：以"工"为宫，六为商、士为角、一为徵、乂为羽。
class PitchRibbon extends StatefulWidget {
  const PitchRibbon({
    super.key,
    required this.time,
    required this.f0,
    this.tonic = 'D',
    this.height = 210,
  });

  final List<double> time;
  final List<double> f0;

  /// 主音音名（C/D/E/F/G/A/B），决定谱字与音级的对应
  final String tonic;
  final double height;

  @override
  State<PitchRibbon> createState() => _PitchRibbonState();
}

class _PitchRibbonState extends State<PitchRibbon> {
  double? _cursorT; // 游标所在的时间（秒）

  static const _noteNames = [
    'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'
  ];

  /// 南音工乂谱：相对音级 → 谱字
  /// 0=宫(工) 2=商(六) 4=角(士) 7=徵(一) 9=羽(乂)
  static const _gongche = <int, String>{
    0: '工',
    2: '六',
    4: '士',
    7: '一',
    9: '乂',
    // 七声里的两个偏音：清角(5)、变宫(11)，南音谱面也有写法，这里用常见记法
    5: '下工',
    11: '下六',
  };

  int get _tonicPc => _noteNames.indexOf(widget.tonic) < 0
      ? 2 // 默认 D
      : _noteNames.indexOf(widget.tonic);

  double _hzToMidi(double hz) => 69 + 12 * (math.log(hz / 440) / math.ln2);

  /// 频率 → 音名（含八度）
  String _hzToName(double hz) {
    final m = _hzToMidi(hz).round();
    return '${_noteNames[(m % 12 + 12) % 12]}${(m ~/ 12) - 1}';
  }

  /// 频率 → 工乂谱字（按主音归到相对音级，再查表；找不到取最近的五声字）
  String _hzToGongche(double hz) {
    final m = _hzToMidi(hz).round();
    final rel = ((m - _tonicPc) % 12 + 12) % 12;
    if (_gongche.containsKey(rel)) return _gongche[rel]!;
    // 不在表里的音级，找最近的五声字，避免出现"无谱字"的空洞
    const pcs = [0, 2, 4, 7, 9];
    var best = pcs.first;
    var bestD = 99;
    for (final p in pcs) {
      final d = (rel - p).abs();
      final wrapped = math.min(d, 12 - d);
      if (wrapped < bestD) {
        bestD = wrapped;
        best = p;
      }
    }
    return _gongche[best] ?? '工';
  }

  @override
  Widget build(BuildContext context) {
    if (widget.f0.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Text('这段音频没有稳定的音高，看下面的频谱',
              style: TextStyle(fontSize: 12, color: AppTheme.inkSoft)),
        ),
      );
    }

    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = Size(box.maxWidth, widget.height);
          final hit = _hitAt(size, _cursorT);

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _moveCursor(d.localPosition, size),
            onHorizontalDragStart: (d) => _moveCursor(d.localPosition, size),
            onHorizontalDragUpdate: (d) => _moveCursor(d.localPosition, size),
            onHorizontalDragEnd: (_) => setState(() => _cursorT = null),
            child: Stack(
              children: [
                CustomPaint(
                  size: size,
                  painter: _RibbonPainter(
                    time: widget.time,
                    f0: widget.f0,
                    tonicPc: _tonicPc,
                    cursorT: _cursorT,
                    noteAt: _hzToName,
                    gongcheAt: _hzToGongche,
                  ),
                ),
                if (hit != null)
                  Positioned(
                    left: 8,
                    top: 6,
                    child: Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.ink.withValues(alpha: 0.82),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${hit.$1.toStringAsFixed(1)}s  '
                        '${hit.$2}  '
                        '${hit.$4}  '
                        '${hit.$3.toStringAsFixed(0)}Hz',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: Color(0xFFFDF7EC),
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _moveCursor(Offset p, Size size) {
    const padL = 34.0, padR = 10.0;
    final w = size.width - padL - padR;
    if (w <= 0) return;
    final frac = ((p.dx - padL) / w).clamp(0.0, 1.0);
    final tMax = widget.time.isEmpty ? 1.0 : widget.time.last;
    setState(() => _cursorT = frac * tMax);
  }

  /// 返回 (时间, 音名, 频率, 谱字)，供游标读数
  (double, String, double, String)? _hitAt(Size size, double? cursorT) {
    if (cursorT == null) return null;
    var idx = 0;
    var best = double.infinity;
    for (var i = 0; i < widget.f0.length; i++) {
      final t = i < widget.time.length ? widget.time[i] : i * 0.02;
      final d = (t - cursorT).abs();
      if (d < best) {
        best = d;
        idx = i;
      }
    }
    // 就近取一个有音高的帧（最多找 6 帧），避免游标落在静音处读不出值
    var hz = widget.f0[idx];
    if (hz <= 0) {
      for (var k = 1; k <= 6; k++) {
        for (final j in [idx - k, idx + k]) {
          if (j >= 0 && j < widget.f0.length && widget.f0[j] > 0) {
            hz = widget.f0[j];
            break;
          }
        }
        if (hz > 0) break;
      }
    }
    if (hz <= 0) return null;
    final t = idx < widget.time.length ? widget.time[idx] : idx * 0.02;
    return (t, _hzToName(hz), hz, _hzToGongche(hz));
  }
}

class _RibbonPainter extends CustomPainter {
  _RibbonPainter({
    required this.time,
    required this.f0,
    required this.tonicPc,
    required this.cursorT,
    required this.noteAt,
    required this.gongcheAt,
  });

  final List<double> time;
  final List<double> f0;
  final int tonicPc;
  final double? cursorT;
  final String Function(double) noteAt;
  final String Function(double) gongcheAt;

  static const _minHz = 80.0;
  static const _maxHz = 1200.0;

  @override
  void paint(Canvas canvas, Size size) {
    const padL = 34.0, padR = 10.0, padT = 26.0, padB = 20.0;
    final w = size.width - padL - padR;
    final h = size.height - padT - padB;
    if (w <= 0 || h <= 0) return;

    final tMax = time.isEmpty ? 1.0 : math.max(time.last, 0.001);
    double xAt(double t) => padL + w * (t / tMax).clamp(0.0, 1.0);
    double yAt(double hz) =>
        padT + h * (1 - ((math.log(hz / _minHz) / math.log(_maxHz / _minHz))
            .clamp(0.0, 1.0)));

    // ---- 背景参考线与音区标签 ----
    final gridPaint = Paint()
      ..color = AppTheme.ink.withValues(alpha: 0.055)
      ..strokeWidth = 1;
    for (final hz in [130.8, 261.6, 523.3, 1046.5]) {
      final y = yAt(hz);
      canvas.drawLine(Offset(padL, y), Offset(padL + w, y), gridPaint);
      _text(canvas, noteAt(hz), Offset(2, y - 5), 8.5,
          AppTheme.inkSoft.withValues(alpha: 0.55));
    }

    // ---- 把有音高的帧串成点（无声帧断开）----
    final segments = <List<Offset>>[];
    var current = <Offset>[];
    for (var i = 0; i < f0.length; i++) {
      final hz = f0[i];
      if (hz <= 0) {
        if (current.length > 1) segments.add(current);
        current = <Offset>[];
        continue;
      }
      final t = i < time.length ? time[i] : i * 0.02;
      current.add(Offset(xAt(t), yAt(hz)));
    }
    if (current.length > 1) segments.add(current);

    // ---- 墨晕：曲线下方的朱砂渐变 ----
    for (final seg in segments) {
      final path = _smoothPath(seg);
      final fill = Path.from(path)
        ..lineTo(seg.last.dx, padT + h)
        ..lineTo(seg.first.dx, padT + h)
        ..close();
      canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppTheme.cinnabar.withValues(alpha: 0.16),
              AppTheme.cinnabar.withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromLTWH(padL, padT, w, h)),
      );
    }

    // ---- 绢带本体：外发光 + 主线 ----
    final glow = Paint()
      ..color = AppTheme.cinnabar.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

    final line = Paint()
      ..color = AppTheme.cinnabar
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final seg in segments) {
      final path = _smoothPath(seg);
      canvas.drawPath(path, glow);
      canvas.drawPath(path, line);
    }

    // ---- 工乂谱字：在稳定音段的中间落字 ----
    _drawGongche(canvas, segments, padT, h);

    // ---- 游标 ----
    if (cursorT != null) {
      final x = xAt(cursorT!);
      canvas.drawLine(
        Offset(x, padT - 6),
        Offset(x, padT + h),
        Paint()
          ..color = AppTheme.indigo.withValues(alpha: 0.55)
          ..strokeWidth = 1,
      );
      canvas.drawCircle(
        Offset(x, padT - 6),
        3,
        Paint()..color = AppTheme.indigo,
      );
    }

    // ---- 时间轴 ----
    _text(canvas, '0s', Offset(padL, padT + h + 4), 8.5,
        AppTheme.inkSoft.withValues(alpha: 0.55));
    _text(canvas, '${tMax.toStringAsFixed(0)}s',
        Offset(padL + w - 14, padT + h + 4), 8.5,
        AppTheme.inkSoft.withValues(alpha: 0.55));
  }

  /// 平滑：用二次贝塞尔穿过每两个相邻点的中点，避免折线的锯齿感
  Path _smoothPath(List<Offset> pts) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 0; i < pts.length - 1; i++) {
      final p = pts[i];
      final q = pts[i + 1];
      final mid = Offset((p.dx + q.dx) / 2, (p.dy + q.dy) / 2);
      path.quadraticBezierTo(p.dx, p.dy, mid.dx, mid.dy);
    }
    path.lineTo(pts.last.dx, pts.last.dy);
    return path;
  }

  /// 找"稳定音段"：连续 ≥6 帧、且频率波动小的段，在中间落一个谱字。
  /// 只在稳定段落字，因为水波一样的滑音落字会糊成一片。
  void _drawGongche(Canvas canvas, List<List<Offset>> segments, double padT, double h) {
    const minLen = 6; // 帧数
    for (final seg in segments) {
      if (seg.length < minLen) continue;
      // 按 12 帧一窗滑动，取窗内 y 方差最小的位置
      var bestStart = 0;
      var bestVar = double.infinity;
      const win = 12;
      for (var s = 0; s + win <= seg.length; s += 4) {
        final slice = seg.sublist(s, s + win);
        final meanY = slice.map((e) => e.dy).reduce((a, b) => a + b) / win;
        final v = slice.map((e) => (e.dy - meanY) * (e.dy - meanY)).reduce((a, b) => a + b) / win;
        if (v < bestVar) {
          bestVar = v;
          bestStart = s;
        }
      }
      if (bestVar > 18) continue; // 波动太大，不是稳定音，不落字
      final mid = seg[bestStart + win ~/ 2];
      // 频率反推谱字：这里直接用 y 反解不方便，改为按 y 位置取样附近的点
      final yNorm = 1 - ((mid.dy - padT) / h).clamp(0.0, 1.0);
      final hz = _minHz * math.pow(_maxHz / _minHz, yNorm).toDouble();
      final ch = gongcheAt(hz);
      _text(
        canvas,
        ch,
        Offset(mid.dx - 5, mid.dy - 20),
        12,
        AppTheme.cinnabar.withValues(alpha: 0.8),
        bold: true,
      );
    }
  }

  void _text(Canvas canvas, String s, Offset at, double size, Color color,
      {bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
          height: 1.1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at);
  }

  @override
  bool shouldRepaint(covariant _RibbonPainter old) =>
      old.f0 != f0 || old.cursorT != cursorT || old.tonicPc != tonicPc;
}
