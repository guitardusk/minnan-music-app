import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/almanac.dart';
import '../core/genre_art.dart';
import '../core/theme.dart';
import '../data/track_repository.dart';
import '../models/models.dart';
import 'culture_room_page.dart';
import 'search_page.dart';
import 'star_map_page.dart';
import 'track_detail_page.dart';
import 'transitions.dart';
import 'widgets/mn_photo.dart';
import 'widgets/paper_texture.dart';
import 'widgets/seal_stamp.dart';

/// P1/P2 合并页：乐库首页。
///
/// 结构从视觉上分三层：
///  1. 顶部一张大幅工笔画，建立"闽南"的第一印象
///  2. 乐种图片卡横滑，点一下就筛选曲库
///  3. 曲目列表，每条带所属乐种的配图
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.repo});

  final TrackRepository repo;

  @override
  State<LibraryPage> createState() => LibraryPageState();
}

class LibraryPageState extends State<LibraryPage> {
  String? _genre;
  List<Track> _tracks = const [];
  Map<String, int> _counts = const {};
  bool _loading = true;
  Track? _daily; // 今日曲签：从曲库里随机抽一首

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    if (mounted) setState(() => _loading = true);
    final list = await widget.repo.list(genre: _genre);
    final counts = await widget.repo.genreCounts();
    if (!mounted) return;
    setState(() {
      _tracks = list;
      _counts = counts;
      _loading = false;
      if (list.isNotEmpty) {
        // 只在首次进入或原签已不在当前筛选里时重抽，避免每次刷新都换
        if (_daily == null || !list.any((t) => t.id == _daily!.id)) {
          _daily = _pickTimely(list);
        }
      } else {
        _daily = null;
      }
    });
  }

  int get _total => _counts.values.fold<int>(0, (a, b) => a + b);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // 宣纸纹理：极淡的噪点与帘纹，铺在最底下
          const Positioned.fill(child: PaperTexture()),
          // 底纹大字：一枚几乎看不见的"樂"，只在余光里
          const InkWatermark(text: '樂', size: 240, alignment: Alignment.topRight),
          RefreshIndicator(
        color: AppTheme.cinnabar,
        backgroundColor: AppTheme.card,
        onRefresh: reload,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(child: _header()),
            SliverToBoxAdapter(child: _banner()),
            SliverToBoxAdapter(child: _roomEntry()),
            SliverToBoxAdapter(child: _genreStrip()),
            SliverToBoxAdapter(child: _dailySlip()),
            SliverToBoxAdapter(child: _listLabel()),
            if (_loading)
              SliverToBoxAdapter(child: _skeleton())
            else if (_tracks.isEmpty)
              SliverToBoxAdapter(child: _empty())
            else
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (_, i) => _TrackTile(
                    track: _tracks[i],
                    onTap: () => _open(_tracks[i]),
                  ),
                  childCount: _tracks.length,
                ),
              ),
            // 底部留白：悬浮玻璃栏浮在内容上，留出它的高度避免遮住最后一条
            // 卷终：列表到底时的收束题字
            if (!_loading && _tracks.isNotEmpty)
              const SliverToBoxAdapter(child: ScrollEnd()),
            const SliverToBoxAdapter(child: SizedBox(height: 112)),
          ],
        ),
      ),
        ],
      ),
    );
  }

  // ---------------- 顶部 ----------------

  Widget _header() {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('闽南乐库',
                          style: Theme.of(context).textTheme.displaySmall),
                      const SizedBox(width: 8),
                      // 小印章：朱砂方块里一个"乐"字，替代 logo
                      Container(
                        width: 22,
                        height: 22,
                        margin: const EdgeInsets.only(top: 6),
                        decoration: BoxDecoration(
                          color: AppTheme.cinnabar,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          '乐',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.1,
                            color: Color(0xFFFDF7EC),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _total == 0
                        ? '南音 · 歌仔戏 · 锦歌 · 北管'
                        : '已收录 $_total 条 · ${Almanac.shichen(DateTime.now())}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.inkSoft.withValues(alpha: 0.85),
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
            ),
            Pressable(
              onTap: () => Navigator.of(context).push(
                mnRoute(SearchPage(repo: widget.repo)),
              ),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppTheme.card,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppTheme.ink.withValues(alpha: 0.07)),
                ),
                child: const Icon(Icons.search_rounded, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- 大图 ----------------

  Widget _banner() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Pressable(
        onTap: () {
          setState(() => _genre = null);
          reload();
        },
        scale: 0.985,
        child: Container(
          height: 186,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: AppTheme.ink.withValues(alpha: 0.12),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(
              fit: StackFit.expand,
              children: [
                const MnPhoto(
                  asset: GenreArt.banner,
                  radius: 0,
                  warmth: 0.02,
                ),
                // 左侧压深，给文字留可读区
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        const Color(0xE62A241E),
                        const Color(0x992A241E),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.52, 1.0],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '听见闽南',
                        style: TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFFFDF7EC),
                          letterSpacing: 4,
                          height: 1.2,
                          shadows: [
                            Shadow(
                                color: Colors.black.withValues(alpha: 0.3),
                                blurRadius: 8),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '一段录音，能听出它是什么管门、什么乐器',
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.5,
                          color: const Color(0xFFFDF7EC).withValues(alpha: 0.86),
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                  ),
                ),
                // 右下角小字：说明这张图（既是信息，也遮住水印边）
                Positioned(
                  right: 14,
                  bottom: 12,
                  child: Text(
                    '南音 · 上四管',
                    style: TextStyle(
                      fontSize: 9.5,
                      letterSpacing: 1.6,
                      color: const Color(0xFFFDF7EC).withValues(alpha: 0.55),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------- 文化房入口 ----------------

  /// 「推门而入」入口卡：把一间真实的红砖厝厅堂做成可进入的空间。
  /// 摆在 banner 和乐种条之间，是首页里唯一的"纵向入口"，
  /// 用图片本身的纵深把人往里带。
  Widget _roomEntry() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
      child: Pressable(
        onTap: () {
          // 进屋子用圆形展开，像穿过月洞门
          Navigator.of(context).push(
            moonGateRoute(
              CultureRoomPage(repo: widget.repo),
              origin: Offset(
                MediaQuery.of(context).size.width / 2,
                MediaQuery.of(context).size.height * 0.42,
              ),
            ),
          );
        },
        scale: 0.985,
        child: Container(
          height: 108,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: AppTheme.ink.withValues(alpha: 0.10),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 场景图横过来当门面：只露厅堂中段
                Transform.translate(
                  offset: const Offset(0, -18),
                  child: MnPhoto(
                    asset: 'assets/images/culture_room.jpg',
                    radius: 0,
                    warmth: 0.02,
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        AppTheme.ink.withValues(alpha: 0.82),
                        AppTheme.ink.withValues(alpha: 0.35),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.58, 1.0],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: AppTheme.gold
                                        .withValues(alpha: 0.22),
                                    borderRadius: BorderRadius.circular(3),
                                    border: Border.all(
                                        color: AppTheme.gold
                                            .withValues(alpha: 0.45)),
                                  ),
                                  child: const Text(
                                    '新',
                                    style: TextStyle(
                                        fontSize: 8,
                                        color: Color(0xFFF5D9A8),
                                        letterSpacing: 1),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Text(
                                  '推门进去看看',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 1.6,
                                    color: Color(0xFFFDF7EC),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              '一间红砖厝厅堂，琵琶、洞箫、拍板、曲簿都在等着被点开',
                              maxLines: 2,
                              style: TextStyle(
                                fontSize: 10.5,
                                height: 1.55,
                                letterSpacing: 0.3,
                                color:
                                    const Color(0xFFFDF7EC).withValues(alpha: 0.8),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.16),
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.32)),
                        ),
                        child: const Icon(Icons.arrow_forward_rounded,
                            size: 15, color: Color(0xFFFDF7EC)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------- 乐种横滑 ----------------

  Widget _genreStrip() {
    final genres = <String>[
      for (final g in _counts.keys.toList()) g,
      for (final g in ['南音', '歌仔戏', '锦歌', '北管', '褒歌', '闽南语民谣'])
        if (!_counts.containsKey(g)) g,
    ];
    final shown = genres.take(6).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
          child: Row(
            children: [
              Text('乐种', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(width: 8),
              Container(
                height: 1,
                width: 24,
                color: AppTheme.cinnabar.withValues(alpha: 0.35),
              ),
              const Spacer(),
              Pressable(
                onTap: () => Navigator.of(context).push(
                  mnRoute(StarMapPage(repo: widget.repo)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.blur_on_rounded,
                        size: 13,
                        color: AppTheme.indigo.withValues(alpha: 0.8)),
                    const SizedBox(width: 4),
                    Text('图谱',
                        style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.indigo.withValues(alpha: 0.9))),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              if (_genre != null)
                Pressable(
                  onTap: () {
                    setState(() => _genre = null);
                    reload();
                  },
                  child: Text('查看全部',
                      style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.cinnabar.withValues(alpha: 0.9))),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 126,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            physics: const BouncingScrollPhysics(),
            itemCount: shown.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final g = shown[i];
              final active = _genre == g;
              return Pressable(
                onTap: () {
                  setState(() => _genre = active ? null : g);
                  reload();
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: 104,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: active
                          ? AppTheme.cinnabar
                          : AppTheme.ink.withValues(alpha: 0.06),
                      width: active ? 1.6 : 1,
                    ),
                    boxShadow: active
                        ? [
                            BoxShadow(
                              color: AppTheme.cinnabar.withValues(alpha: 0.16),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : null,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        MnPhoto(
                          asset: GenreArt.of(g),
                          radius: 0,
                          warmth: 0.05,
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                AppTheme.ink.withValues(alpha: 0.72),
                              ],
                              stops: const [0.35, 1.0],
                            ),
                          ),
                        ),
                        Positioned(
                          left: 9,
                          right: 9,
                          bottom: 8,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                g,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFFDF7EC),
                                  letterSpacing: 0.6,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                _counts.containsKey(g)
                                    ? '${_counts[g]} 条'
                                    : '待收录',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  color: const Color(0xFFFDF7EC)
                                      .withValues(alpha: 0.7),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (active)
                          Positioned(
                            right: 7,
                            top: 7,
                            child: Container(
                              width: 16,
                              height: 16,
                              decoration: const BoxDecoration(
                                color: AppTheme.cinnabar,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.check_rounded,
                                  size: 11, color: Color(0xFFFDF7EC)),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ---------------- 时令推荐 ----------------

  /// 按时辰给一个"听什么"的建议。
  ///
  /// 这不是推荐算法，是一条**可解释的规矩**：
  /// 南音的"指"是套曲，气长而缓，适合夜里；"谱"是纯器乐，清亮，适合白天；
  /// "曲"有唱词，适合晨昏。这些说法来自南音本身的体裁性格。
  static String _timeAdvice(DateTime now) {
    final h = now.hour;
    if (h >= 23 || h < 3) return '夜半人静，宜听指套，声缓而长';
    if (h < 7) return '平旦初醒，宜听器谱，清而不喧';
    if (h < 11) return '晨间宜听唱曲，字正腔圆';
    if (h < 15) return '午后易倦，宜听轻快的谱';
    if (h < 19) return '日入宜听曲，正好抒怀';
    return '入夜宜听指套，宜慢不宜急';
  }

  static String _preferSubtype(int hour) {
    if (hour >= 23 || hour < 3) return '指';
    if (hour < 7) return '谱';
    if (hour < 11) return '曲';
    if (hour < 15) return '谱';
    if (hour < 19) return '曲';
    return '指';
  }

  /// 按当前时辰优先挑同类体裁；没有匹配的再退回全库随机
  Track _pickTimely(List<Track> list) {
    final sub = _preferSubtype(DateTime.now().hour);
    final match = list.where((t) => t.subtype == sub).toList();
    final pool = match.isNotEmpty ? match : list;
    return pool[math.Random().nextInt(pool.length)];
  }

  // ---------------- 今日曲签 ----------------

  /// 今日曲签：从曲库里抽一首摆出来，像庙里抽一支签。
  /// 作用不是推荐算法，而是给"今天听什么"一个温柔的入口——
  /// 曲库大了以后，人是会被列表压住的。
  Widget _dailySlip() {
    final t = _daily;
    if (t == null || _loading) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
      child: Pressable(
        onTap: () => _open(t),
        child: Container(
          decoration: AppTheme.cardDeco(),
          padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
          child: Row(
            children: [
              const BambooSlip(text: '曲签'),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('时令曲签',
                            style: TextStyle(
                              fontSize: 10,
                              letterSpacing: 1.6,
                              color: AppTheme.cinnabar
                                  .withValues(alpha: 0.85),
                            )),
                        const SizedBox(width: 8),
                        Container(
                          height: 1,
                          width: 18,
                          color: AppTheme.cinnabar.withValues(alpha: 0.25),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'MaShanZheng',
                        fontSize: 23,
                        height: 1.25,
                        color: AppTheme.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _timeAdvice(DateTime.now()),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 10,
                          letterSpacing: 0.3,
                          color: AppTheme.cinnabar.withValues(alpha: 0.72)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        t.genre,
                        if (t.subtype != null) t.subtype!,
                        if (t.men != null && t.men != '待定') t.men!,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 10.5,
                          color: AppTheme.inkSoft.withValues(alpha: 0.85)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Pressable(
                onTap: () {
                  if (_tracks.isEmpty) return;
                  setState(() {
                    _daily = _pickTimely(_tracks);
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 9, vertical: 7),
                  decoration: BoxDecoration(
                    color: AppTheme.cinnabar.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.refresh_rounded,
                          size: 16, color: AppTheme.cinnabar),
                      const SizedBox(height: 1),
                      Text('换一支',
                          style: TextStyle(
                              fontSize: 8.5,
                              letterSpacing: 0.5,
                              color: AppTheme.cinnabar
                                  .withValues(alpha: 0.9))),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------- 列表标题 ----------------

  Widget _listLabel() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Row(
        children: [
          Text(_genre ?? '全部曲目',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(width: 8),
          Text(
            _loading ? '' : '${_tracks.length}',
            style: TextStyle(
              fontSize: 11,
              color: AppTheme.inkSoft.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------- 列表 / 空态 / 骨架 ----------------

  void _open(Track t) async {
    await Navigator.of(context).push(
      mnRoute(TrackDetailPage(repo: widget.repo, trackId: t.id!)),
    );
    reload();
  }

  Widget _empty() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
      child: Column(
        children: [
          const MnPhoto(
              asset: GenreArt.empty, height: 180, width: 180, radius: 90),
          const SizedBox(height: 16),
          Text(
            _genre == null ? '曲库还是空的' : '这个乐种下还没有曲目',
            style: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0.8),
          ),
          const SizedBox(height: 6),
          Text(
            '到「导入」页选择音频文件，填好乐种与管门就能归档',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.7,
              color: AppTheme.inkSoft.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _skeleton() {
    return Column(
      children: [
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 5, 16, 5),
            child: Container(
              height: 84,
              decoration: AppTheme.cardDeco(),
              child: Row(
                children: [
                  const SizedBox(width: 10),
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: AppTheme.paperDeep,
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                            height: 12, width: 130, color: AppTheme.paperDeep),
                        const SizedBox(height: 9),
                        Container(
                            height: 9, width: 88, color: AppTheme.paperDeep),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// 曲目行：左侧配图 + 信息 + 右侧箭头。
class _TrackTile extends StatelessWidget {
  const _TrackTile({required this.track, required this.onTap});

  final Track track;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasAudio = track.filePath.isNotEmpty;
    final analyzed = track.analysisStatus != 'none';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 5, 16, 5),
      child: Pressable(
        onTap: onTap,
        scale: 0.98,
        child: Container(
          decoration: AppTheme.cardDeco(),
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Hero(
                tag: 'track-${track.id}',
                child: MnPhoto(
                  asset: GenreArt.of(track.genre),
                  width: 64,
                  height: 64,
                  radius: 11,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.3),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      [
                        track.genre,
                        if (track.subtype != null) track.subtype!,
                        if (track.performer != null &&
                            track.performer!.isNotEmpty)
                          track.performer!,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppTheme.inkSoft.withValues(alpha: 0.9),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (track.men != null && track.men != '待定')
                          _tag(track.men!, AppTheme.indigo),
                        if (analyzed) ...[
                          const SizedBox(width: 7),
                          // 状态用盖章表达，比一行灰字更有"被听过"的痕迹感
                          const SealStamp(text: '辨', size: 21),
                        ],
                        if (!hasAudio) ...[
                          const SizedBox(width: 5),
                          _tag('待导入', AppTheme.cinnabar),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  size: 20, color: AppTheme.ink.withValues(alpha: 0.22)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 9.5, color: color, letterSpacing: 0.3),
      ),
    );
  }
}
