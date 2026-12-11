import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/genre_art.dart';
import '../core/taxonomy.dart';
import '../core/theme.dart';
import '../data/track_repository.dart';
import '../models/models.dart';
import 'track_detail_page.dart';
import 'transitions.dart';
import 'widgets/mn_photo.dart';

/// 曲库星图：把你收藏的曲子撒成一片星野。
///
/// 读法（这是整张图的设计核心）：
///   · **扇区大小** = 该乐种占收藏的比例 → 一眼看出你偏哪一路
///   · **星的颜色** = 管门（正空门朱砂、倍思管靛蓝、五六四工金、毛一管青瓷）
///   · **星的亮度** = 是否已听辨（听过的是亮的，没听过是暗的）
///   · **星的位置** = 固定伪随机，同一首曲子每次都在同一个地方
///
/// 所以这张图同时回答三个问题：我收的是什么、我听过多少、我的调门偏好。
class StarMapPage extends StatefulWidget {
  const StarMapPage({super.key, required this.repo});

  final TrackRepository repo;

  @override
  State<StarMapPage> createState() => _StarMapPageState();
}

class _StarMapPageState extends State<StarMapPage> {
  List<Track> _tracks = const [];
  bool _loading = true;
  _Star? _selected;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await widget.repo.list();
    if (!mounted) return;
    setState(() {
      _tracks = list;
      _loading = false;
    });
  }

  Color _colorOf(Track t) {
    switch (t.men) {
      case Men.zhengkong:
        return AppTheme.cinnabar;
      case Men.beisi:
        return AppTheme.indigo;
      case Men.wuliusigong:
        return AppTheme.gold;
      case Men.maoyiguan:
        return AppTheme.jade;
      default:
        return const Color(0xFF8C8578);
    }
  }

  /// 生成星点：按乐种分扇区，扇区角度按数量比例分配。
  /// 用固定种子，保证同一条记录每次落在同一处（否则每次进来星星都在跳）。
  List<_Star> _buildStars(Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = math.min(size.width, size.height) * 0.44;
    const innerR = 44.0;

    // 按乐种分组（只取有曲目的乐种）
    final groups = <String, List<Track>>{};
    for (final t in _tracks) {
      groups.putIfAbsent(t.genre, () => <Track>[]).add(t);
    }
    final order = Genres.all.where(groups.containsKey).toList();
    final total = _tracks.length;
    if (total == 0) return const [];

    final stars = <_Star>[];
    var accAngle = -math.pi / 2; // 从正上方开始

    for (var gi = 0; gi < order.length; gi++) {
      final genre = order[gi];
      final items = groups[genre]!;
      final sweep = (items.length / total) * math.pi * 2;
      final rnd = math.Random(genre.hashCode ^ 20261211);

      for (var i = 0; i < items.length; i++) {
        final t = items[i];
        // 角度：扇区内留边，避免贴到分隔线上
        final a = accAngle + sweep * (0.12 + 0.76 * rnd.nextDouble());
        // 半径：越靠外越稀疏，视觉上像星云的边缘
        final rr = innerR +
            (maxR - innerR) * (0.18 + 0.82 * math.pow(rnd.nextDouble(), 0.7));
        stars.add(_Star(
          track: t,
          pos: center + Offset(math.cos(a) * rr, math.sin(a) * rr),
          color: _colorOf(t),
          analyzed: t.analysisStatus != 'none',
          radius: 3.0 + rnd.nextDouble() * 2.2,
        ));
      }
      accAngle += sweep;
    }
    return stars;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.paper,
      appBar: AppBar(
        title: const Text('曲库星图'),
        actions: [
          if (_tracks.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Text(
                  '${_tracks.length} 颗',
                  style: TextStyle(
                      fontSize: 11,
                      color: AppTheme.inkSoft.withValues(alpha: 0.8)),
                ),
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _tracks.isEmpty
              ? _empty()
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                  children: [
                    Text(
                      '扇区大小看乐种，星的颜色看管门，越亮说明你听得越多。点一颗星可以直接打开那首。',
                      style: TextStyle(
                          fontSize: 11.5,
                          height: 1.7,
                          color: AppTheme.inkSoft.withValues(alpha: 0.92)),
                    ),
                    const SizedBox(height: 14),
                    _chart(),
                    const SizedBox(height: 16),
                    if (_selected != null) _selectedCard(),
                    const SizedBox(height: 16),
                    _legend(),
                  ],
                ),
    );
  }

  Widget _empty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MnPhoto(
                asset: GenreArt.empty, height: 150, width: 150, radius: 75),
            const SizedBox(height: 16),
            Text('星图还空着',
                style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.inkSoft.withValues(alpha: 0.9))),
            const SizedBox(height: 6),
            Text('导入几首曲子，这里就会长出星星',
                style: TextStyle(
                    fontSize: 11.5,
                    color: AppTheme.inkSoft.withValues(alpha: 0.7))),
          ],
        ),
      ),
    );
  }

  // ---------------- 星图画布 ----------------

  Widget _chart() {
    return Container(
      height: 360,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1B2733), Color(0xFF2E4A5C), Color(0xFF1B2733)],
        ),
        boxShadow: [
          BoxShadow(
            color: AppTheme.ink.withValues(alpha: 0.2),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: LayoutBuilder(
          builder: (context, box) {
            final size = Size(box.maxWidth, box.maxHeight);
            final stars = _buildStars(size);
            return GestureDetector(
              onTapDown: (d) {
                _Star? hit;
                var best = 26.0;
                for (final s in stars) {
                  final dist = (s.pos - d.localPosition).distance;
                  if (dist < best) {
                    best = dist;
                    hit = s;
                  }
                }
                HapticFeedback.selectionClick();
                setState(() => _selected = hit);
              },
              child: CustomPaint(
                size: size,
                painter: _StarMapPainter(
                  stars: stars,
                  groups: _groupSummary(),
                  selected: _selected,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// 各乐种的（名称, 数量, 起始角, 跨角），用于画扇区分隔与标签
  List<_Sector> _groupSummary() {
    final groups = <String, int>{};
    for (final t in _tracks) {
      groups[t.genre] = (groups[t.genre] ?? 0) + 1;
    }
    final total = _tracks.length;
    if (total == 0) return const [];
    final order = Genres.all.where(groups.containsKey).toList();
    final out = <_Sector>[];
    var acc = -math.pi / 2;
    for (final g in order) {
      final sweep = (groups[g]! / total) * math.pi * 2;
      out.add(_Sector(name: g, count: groups[g]!, start: acc, sweep: sweep));
      acc += sweep;
    }
    return out;
  }

  Widget _selectedCard() {
    final t = _selected!.track;
    return Pressable(
      onTap: () {
        Navigator.of(context).push(
          mnRoute(TrackDetailPage(repo: widget.repo, trackId: t.id!)),
        );
      },
      child: Container(
        decoration: AppTheme.cardDeco(),
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            MnPhoto(
                asset: GenreArt.of(t.genre), width: 44, height: 44, radius: 9),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(
                    [
                      t.genre,
                      if (t.men != null && t.men != '待定') t.men!,
                      t.analysisStatus != 'none' ? '已听辨' : '未听辨',
                    ].join(' · '),
                    style: TextStyle(
                        fontSize: 10.5,
                        color: AppTheme.inkSoft.withValues(alpha: 0.9)),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _legend() {
    const items = <(String, String)>[
      ('正空门', 'D'),
      ('倍思管', 'C'),
      ('五六四工', 'F'),
      ('毛一管', 'G'),
    ];
    return Container(
      decoration: AppTheme.cardDeco(),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('读图',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final (name, tonic) in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: name == '正空门'
                          ? AppTheme.cinnabar
                          : name == '倍思管'
                              ? AppTheme.indigo
                              : name == '五六四工'
                                  ? AppTheme.gold
                                  : AppTheme.jade,
                      boxShadow: [
                        BoxShadow(
                          color: (name == '正空门'
                                  ? AppTheme.cinnabar
                                  : name == '倍思管'
                                      ? AppTheme.indigo
                                      : name == '五六四工'
                                          ? AppTheme.gold
                                          : AppTheme.jade)
                              .withValues(alpha: 0.5),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('$name（主音 $tonic）',
                      style: const TextStyle(fontSize: 11.5)),
                ],
              ),
            ),
          const SizedBox(height: 4),
          Text(
            '亮度高 = 已听辨；亮度低 = 还没分析。灰点表示管门未填或待定。',
            style: TextStyle(
                fontSize: 10.5,
                height: 1.6,
                color: AppTheme.inkSoft.withValues(alpha: 0.85)),
          ),
        ],
      ),
    );
  }
}

class _Star {
  const _Star({
    required this.track,
    required this.pos,
    required this.color,
    required this.analyzed,
    required this.radius,
  });

  final Track track;
  final Offset pos;
  final Color color;
  final bool analyzed;
  final double radius;
}

class _Sector {
  const _Sector({
    required this.name,
    required this.count,
    required this.start,
    required this.sweep,
  });
  final String name;
  final int count;
  final double start;
  final double sweep;
}

class _StarMapPainter extends CustomPainter {
  _StarMapPainter({
    required this.stars,
    required this.groups,
    required this.selected,
  });

  final List<_Star> stars;
  final List<_Sector> groups;
  final _Star? selected;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = math.min(size.width, size.height) * 0.44;

    // ---- 底噪：极淡的随机小点，像远处的星尘 ----
    final dust = math.Random(99);
    for (var i = 0; i < 90; i++) {
      final a = dust.nextDouble() * math.pi * 2;
      final r = maxR * (0.15 + 0.85 * dust.nextDouble());
      canvas.drawCircle(
        center + Offset(math.cos(a) * r, math.sin(a) * r),
        0.7,
        Paint()..color = Colors.white.withValues(alpha: 0.05 + dust.nextDouble() * 0.06),
      );
    }

    // ---- 扇区分隔线 ----
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.07)
      ..strokeWidth = 1;
    for (final g in groups) {
      final p1 = center + Offset(math.cos(g.start) * 44, math.sin(g.start) * 44);
      final p2 =
          center + Offset(math.cos(g.start) * maxR, math.sin(g.start) * maxR);
      canvas.drawLine(p1, p2, gridPaint);
    }
    // 内圈
    canvas.drawCircle(
      center,
      44,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = Colors.white.withValues(alpha: 0.06),
    );

    // ---- 扇区标签（乐种名 + 数量）----
    for (final g in groups) {
      final mid = g.start + g.sweep / 2;
      final lp = center +
          Offset(math.cos(mid) * (maxR + 18), math.sin(mid) * (maxR + 18));
      _text(
        canvas,
        '${g.name} ${g.count}',
        lp,
        9.5,
        const Color(0xFFFDF7EC).withValues(alpha: 0.72),
        center: true,
      );
    }

    // ---- 星 ----
    for (final s in stars) {
      final c = s.color;
      final alpha = s.analyzed ? 0.95 : 0.42;
      // 光晕
      canvas.drawCircle(
        s.pos,
        s.radius * (s.analyzed ? 3.4 : 2.0),
        Paint()
          ..color = c.withValues(alpha: s.analyzed ? 0.16 : 0.07)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      // 星体
      canvas.drawCircle(
        s.pos,
        s.radius,
        Paint()..color = c.withValues(alpha: alpha),
      );
      // 亮星加一个白芯
      if (s.analyzed) {
        canvas.drawCircle(
          s.pos,
          s.radius * 0.38,
          Paint()..color = Colors.white.withValues(alpha: 0.85),
        );
      }
    }

    // ---- 选中高亮 ----
    if (selected != null) {
      canvas.drawCircle(
        selected!.pos,
        selected!.radius + 7,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = Colors.white.withValues(alpha: 0.8),
      );
      canvas.drawCircle(
        selected!.pos,
        selected!.radius + 12,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = Colors.white.withValues(alpha: 0.35),
      );
    }

    // ---- 中心总数 ----
    _text(canvas, '${stars.length}', center - const Offset(0, 8), 24,
        const Color(0xFFFDF7EC), center: true, bold: true);
    _text(canvas, '曲', center + const Offset(0, 12), 8.5,
        const Color(0xFFFDF7EC).withValues(alpha: 0.55), center: true);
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
  bool shouldRepaint(covariant _StarMapPainter old) =>
      old.stars != stars || old.selected != selected;
}
