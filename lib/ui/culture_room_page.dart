import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/genre_art.dart';
import '../core/taxonomy.dart';
import '../core/theme.dart';
import '../data/track_repository.dart';
import '../models/models.dart';
import 'analysis_page.dart';
import 'track_detail_page.dart';
import 'transitions.dart';
import 'widgets/glass.dart';

/// 闽南文化房：一间可以"走进去"的红砖厝厅堂。
///
/// 不是普通的卡片列表，而是把内容挂到器物上：
///   墙上琵琶 → 南音曲库     桌上拍板 → 节奏听辨
///   桌上曲簿 → 全部曲目     右侧洞箫 → 乐器图鉴
///
/// 每个热区有一个缓慢扩散的光点，告诉你"这里能点"；
/// 点下去从底部升起一个玻璃抽屉，把该器物关联的内容铺开。
///
/// 坐标说明：热区位置全部用**图片内的百分比**定义，
/// 然后用 contain 后的实际显示矩形换算成屏幕坐标，
/// 这样换机型、换分辨率都不会错位。
class CultureRoomPage extends StatefulWidget {
  const CultureRoomPage({super.key, required this.repo});

  final TrackRepository repo;

  @override
  State<CultureRoomPage> createState() => _CultureRoomPageState();
}

class _CultureRoomPageState extends State<CultureRoomPage> {
  // 图片原始尺寸（用于 contain 换算）
  static const _imgW = 800.0;
  static const _imgH = 1200.0;

  String? _hint;

  @override
  void initState() {
    super.initState();
    // 进入时给一点仪式感：轻微震动反馈
    WidgetsBinding.instance.addPostFrameCallback((_) {
      HapticFeedback.lightImpact();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.paperDeep,
      body: LayoutBuilder(
        builder: (context, box) {
          // contain 后的实际显示矩形
          final scale = math.min(box.maxWidth / _imgW, box.maxHeight / _imgH);
          final dispW = _imgW * scale;
          final dispH = _imgH * scale;
          final dx = (box.maxWidth - dispW) / 2;
          final dy = (box.maxHeight - dispH) / 2;

          Widget hot({
            required double l,
            required double t,
            required double w,
            required double h,
            required String label,
            required VoidCallback onTap,
          }) {
            return Positioned(
              left: dx + dispW * l,
              top: dy + dispH * t,
              width: dispW * w,
              height: dispH * h,
              child: _Hotspot(
                label: label,
                onTap: onTap,
                onHover: (v) => setState(() => _hint = v ? label : null),
              ),
            );
          }

          return Stack(
            fit: StackFit.expand,
            children: [
              // 底色：上下留白用宣纸色，像一幅被装裱的画
              Container(color: AppTheme.paper),
              Center(
                child: Image.asset(
                  'assets/images/culture_room.jpg',
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Center(
                    child: Text('场景图缺失',
                        style: TextStyle(color: AppTheme.inkSoft)),
                  ),
                ),
              ),

              // 上下渐变压暗，让浮层文字可读
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppTheme.ink.withValues(alpha: 0.55),
                        Colors.transparent,
                        Colors.transparent,
                        AppTheme.ink.withValues(alpha: 0.72),
                      ],
                      stops: const [0.0, 0.16, 0.74, 1.0],
                    ),
                  ),
                ),
              ),

              // ---- 热区 ----
              hot(
                l: 0.035, t: 0.315, w: 0.19, h: 0.27,
                label: '墙上的琵琶',
                onTap: () => _openPipa(),
              ),
              hot(
                l: 0.33, t: 0.505, w: 0.14, h: 0.10,
                label: '桌上的拍板',
                onTap: () => _openPaiban(),
              ),
              hot(
                l: 0.47, t: 0.505, w: 0.22, h: 0.11,
                label: '那叠曲簿',
                onTap: () => _openScores(),
              ),
              hot(
                l: 0.79, t: 0.535, w: 0.16, h: 0.29,
                label: '立着的洞箫',
                onTap: () => _openInstruments(),
              ),

              // ---- 顶部标题 ----
              _topBar(),

              // ---- 底部提示 ----
              _bottomHint(),
            ],
          );
        },
      ),
    );
  }

  Widget _topBar() {
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Row(
            children: [
              Pressable(
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).pop();
                },
                child: GlassCircle(
                  size: 38,
                  dark: true,
                  child: const Icon(Icons.arrow_back_rounded,
                      size: 19, color: Color(0xFFFDF7EC)),
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '闽南文化房',
                    style: TextStyle(
                      fontFamily: 'MaShanZheng',
                      fontSize: 24,
                      fontWeight: FontWeight.w400,
                      letterSpacing: 3,
                      color: const Color(0xFFFDF7EC),
                      shadows: [
                        Shadow(
                            color: Colors.black.withValues(alpha: 0.5),
                            blurRadius: 8),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '一间红砖厝厅堂，陈设都在说话',
                    style: TextStyle(
                      fontSize: 10.5,
                      letterSpacing: 0.8,
                      color: const Color(0xFFFDF7EC).withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bottomHint() {
    return Positioned(
      left: 16,
      right: 16,
      bottom: 0,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Center(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: GlassPanel(
                key: ValueKey(_hint ?? 'idle'),
                radius: 22,
                blur: 22,
                opacity: 0.22,
                borderOpacity: 0.35,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _hint == null
                          ? Icons.touch_app_outlined
                          : Icons.arrow_forward_rounded,
                      size: 14,
                      color: const Color(0xFFFDF7EC).withValues(alpha: 0.85),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _hint == null ? '点一点屋里的陈设' : '点开看 $_hint',
                      style: TextStyle(
                        fontSize: 11.5,
                        letterSpacing: 0.8,
                        color: const Color(0xFFFDF7EC).withValues(alpha: 0.92),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---------------- 四个抽屉 ----------------

  Future<List<Track>> _tracks() => widget.repo.list();

  Future<void> _openPipa() async {
    final all = await _tracks();
    final nanyin = all.where((t) => t.genre == Genres.nanyin).toList();
    if (!mounted) return;
    _sheet(
      title: '墙上的琵琶',
      subtitle: '南管琵琶 · 曲项四弦、梨形音箱，横抱弹奏。南音"上四管"里的领奏乐器。',
      accent: AppTheme.cinnabar,
      tracks: nanyin.isEmpty ? all.take(6).toList() : nanyin,
      emptyHint: '还没有南音曲目，先去「导入」页录一段',
    );
  }

  Future<void> _openScores() async {
    final all = await _tracks();
    if (!mounted) return;
    _sheet(
      title: '那叠曲簿',
      subtitle: '工乂谱手抄本 · 南音用"工、六、士、一、乂"记谱，与简谱不是一套体系。',
      accent: AppTheme.gold,
      tracks: all,
      emptyHint: '曲库还空着',
    );
  }

  void _openPaiban() {
    // 拍板管节奏，直接去听辨工作台
    Navigator.of(context).push(
      mnRoute(AnalysisPage(repo: widget.repo)),
    );
  }

  void _openInstruments() {
    const items = <(String, String)>[
      ('洞箫', '竹制竖吹，音色清远，是南音"箫弦"里的骨架'),
      ('二弦', '形似二胡但更小，琴筒用竹或木，音色紧而亮'),
      ('琵琶', '横抱弹奏，四弦，负责骨干音与"捻指"'),
      ('三弦', '长颈三弦，音色厚，与琵琶互为"阴阳"'),
      ('拍板', '五块木板串成，执于掌中打拍，全曲之"节"'),
      ('人声（唱）', '南音唱腔讲究"字头字腹字尾"，行腔极缓'),
    ];
    _sheetRaw(
      title: '立着的洞箫',
      subtitle: '南音"上四管"编制。点一件乐器，可以把曲库里用它演奏的曲子筛出来。',
      accent: AppTheme.indigo,
      child: Column(
        children: [
          for (final (name, desc) in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Pressable(
                onTap: () async {
                  Navigator.of(context).pop();
                  final all = await _tracks();
                  if (!mounted) return;
                  final hits =
                      all.where((t) => t.instruments.contains(name)).toList();
                  _sheet(
                    title: name,
                    subtitle: desc,
                    accent: AppTheme.indigo,
                    tracks: hits,
                    emptyHint: '曲库里还没有标注"$name"的曲目',
                  );
                },
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.paper.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: AppTheme.indigo.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        alignment: Alignment.center,
                        child: Text(name.substring(0, 1),
                            style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.indigo)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name,
                                style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.4)),
                            const SizedBox(height: 2),
                            Text(desc,
                                style: TextStyle(
                                    fontSize: 10.5,
                                    height: 1.5,
                                    color: AppTheme.inkSoft
                                        .withValues(alpha: 0.9))),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded,
                          size: 18,
                          color: AppTheme.ink.withValues(alpha: 0.25)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---------------- 抽屉组件 ----------------

  void _sheet({
    required String title,
    required String subtitle,
    required Color accent,
    required List<Track> tracks,
    required String emptyHint,
  }) {
    _sheetRaw(
      title: title,
      subtitle: subtitle,
      accent: accent,
      child: tracks.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(emptyHint,
                    style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.inkSoft.withValues(alpha: 0.9))),
              ),
            )
          : Column(
              children: [
                for (final t in tracks.take(12))
                  Pressable(
                    onTap: () {
                      Navigator.of(context).pop();
                      Navigator.of(context).push(
                        mnRoute(TrackDetailPage(
                            repo: widget.repo, trackId: t.id!)),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(9),
                            child: Image.asset(
                              GenreArt.of(t.genre),
                              width: 46,
                              height: 46,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: 46,
                                height: 46,
                                color: AppTheme.paperDeep,
                              ),
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(t.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600)),
                                const SizedBox(height: 2),
                                Text(
                                  [
                                    t.genre,
                                    if (t.men != null) t.men!,
                                    if (t.instruments.isNotEmpty)
                                      t.instruments.take(2).join('·'),
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 10.5,
                                      color: AppTheme.inkSoft
                                          .withValues(alpha: 0.9)),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded,
                              size: 16,
                              color: AppTheme.ink.withValues(alpha: 0.22)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  void _sheetRaw({
    required String title,
    required String subtitle,
    required Color accent,
    required Widget child,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppTheme.ink.withValues(alpha: 0.42),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.58,
        minChildSize: 0.32,
        maxChildSize: 0.9,
        builder: (_, ctrl) => Container(
          margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          decoration: BoxDecoration(
            color: AppTheme.card,
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: AppTheme.ink.withValues(alpha: 0.2),
                blurRadius: 30,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: ListView(
            controller: ctrl,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: AppTheme.ink.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                      width: 3,
                      height: 16,
                      decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(2))),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(title,
                        style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: TextStyle(
                    fontSize: 11,
                    height: 1.7,
                    color: AppTheme.inkSoft.withValues(alpha: 0.95)),
              ),
              const SizedBox(height: 14),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// 场景里的可点热点：中心一个金点，外面一圈缓慢扩散的光环。
///
/// 光环的作用是"提示可点"但不抢画面 —— 静态标记会破坏画面的古意，
/// 缓慢呼吸的动效既提示了位置，又像是屋里的一点微光。
class _Hotspot extends StatefulWidget {
  const _Hotspot({
    required this.label,
    required this.onTap,
    required this.onHover,
  });

  final String label;
  final VoidCallback onTap;
  final ValueChanged<bool> onHover;

  @override
  State<_Hotspot> createState() => _HotspotState();
}

class _HotspotState extends State<_Hotspot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => widget.onHover(true),
      onTapCancel: () => widget.onHover(false),
      onTap: () {
        widget.onHover(false);
        HapticFeedback.selectionClick();
        widget.onTap();
      },
      child: Center(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            final t = _c.value;
            return SizedBox(
              width: 54,
              height: 54,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // 扩散光环
                  Transform.scale(
                    scale: 0.45 + 0.9 * t,
                    child: Opacity(
                      opacity: (1 - t) * 0.55,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppTheme.gold.withValues(alpha: 0.9),
                            width: 1.2,
                          ),
                        ),
                      ),
                    ),
                  ),
                  // 中心点
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppTheme.gold,
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.gold.withValues(alpha: 0.7),
                          blurRadius: 10,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
