import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart' show PlayerState;

import '../core/genre_art.dart';
import '../core/theme.dart';
import '../data/track_repository.dart';
import '../models/models.dart';
import '../services/player_service.dart';
import 'track_detail_page.dart';
import 'transitions.dart';
import 'widgets/glass.dart';

/// 全屏播放页。
///
/// 三个设计决定：
///  1. 背景用当前曲目的乐种配图，做高斯模糊 + 压暗 —— 整页色调随曲子变
///  2. 封面做成**黑胶唱片**：圆形、缓缓旋转，播放时转、暂停时停
///  3. 曲名**竖排**在右侧，像唱片封套上的题签（竖排在这里不重复，
///     因为详情页是横排标题）
class NowPlayingPage extends StatefulWidget {
  const NowPlayingPage({super.key, required this.repo});

  final TrackRepository repo;

  @override
  State<NowPlayingPage> createState() => _NowPlayingPageState();
}

class _NowPlayingPageState extends State<NowPlayingPage>
    with SingleTickerProviderStateMixin {
  Track? _track;
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );
  StreamSubscription<PlayerState>? _sub;

  @override
  void initState() {
    super.initState();
    _load();
    _bindSpin();
  }

  Future<void> _load() async {
    final np = PlayerService.instance.current.value;
    if (np?.trackId != null) {
      final t = await widget.repo.byId(np!.trackId!);
      if (mounted) setState(() => _track = t);
    }
  }

  void _bindSpin() {
    final ps = PlayerService.instance;
    _sub = ps.stateStream.listen((st) {
      if (!mounted) return;
      if (st.playing && !_spin.isAnimating) {
        _spin.repeat();
      } else if (!st.playing && _spin.isAnimating) {
        _spin.stop();
      }
    });
    if (ps.playing) _spin.repeat();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.ink,
      body: ValueListenableBuilder<NowPlaying?>(
        valueListenable: PlayerService.instance.current,
        builder: (context, np, _) {
          if (np == null) {
            return Center(
              child: Text('没有正在播放的曲目',
                  style: TextStyle(color: const Color(0xFFFDF7EC).withValues(alpha: 0.6))),
            );
          }
          final cover = GenreArt.of(_track?.genre ?? np.genre);
          return Stack(
            fit: StackFit.expand,
            children: [
              // ---- 背景：封面模糊 ----
              ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 42, sigmaY: 42),
                child: Transform.scale(
                  scale: 1.25,
                  child: Image.asset(cover,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          Container(color: AppTheme.ink)),
                ),
              ),
              // 压暗 + 上下的深色收边
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppTheme.ink.withValues(alpha: 0.72),
                      AppTheme.ink.withValues(alpha: 0.55),
                      AppTheme.ink.withValues(alpha: 0.92),
                    ],
                    stops: const [0.0, 0.42, 1.0],
                  ),
                ),
              ),

              SafeArea(
                child: Column(
                  children: [
                    _topBar(np),
                    const Spacer(flex: 2),
                    _body(np),
                    const Spacer(flex: 3),
                    _controls(np),
                    const SizedBox(height: 10),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ---------------- 顶栏 ----------------

  Widget _topBar(NowPlaying np) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      child: Row(
        children: [
          Pressable(
            onTap: () => Navigator.of(context).pop(),
            child: GlassCircle(
              size: 38,
              dark: true,
              child: const Icon(Icons.keyboard_arrow_down_rounded,
                  size: 22, color: Color(0xFFFDF7EC)),
            ),
          ),
          const Spacer(),
          Column(
            children: [
              Text('正 在 播 放',
                  style: TextStyle(
                    fontSize: 9.5,
                    letterSpacing: 3,
                    color: const Color(0xFFFDF7EC).withValues(alpha: 0.65),
                  )),
              const SizedBox(height: 3),
              Container(
                width: 22,
                height: 1,
                color: const Color(0xFFFDF7EC).withValues(alpha: 0.25),
              ),
            ],
          ),
          const Spacer(),
          if (np.trackId != null)
            Pressable(
              onTap: () {
                Navigator.of(context).push(
                  mnRoute(TrackDetailPage(
                      repo: widget.repo, trackId: np.trackId!)),
                );
              },
              child: GlassCircle(
                size: 38,
                dark: true,
                child: const Icon(Icons.info_outline_rounded,
                    size: 17, color: Color(0xFFFDF7EC)),
              ),
            )
          else
            const SizedBox(width: 38),
        ],
      ),
    );
  }

  // ---------------- 中段：唱片 + 竖排曲名 ----------------

  Widget _body(NowPlaying np) {
    final title = _track?.title ?? np.title;
    final chars = title.split('');
    final landscape = MediaQuery.of(context).size.width > 600;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 黑胶唱片
          Expanded(
            flex: 3,
            child: AspectRatio(
              aspectRatio: 1,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // 外圈朱砂细环
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: AppTheme.gold.withValues(alpha: 0.35),
                          width: 1),
                    ),
                  ),
                  // 转动的唱片
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: RotationTransition(
                      turns: _spin,
                      child: ClipOval(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.asset(coverOf(np),
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    Container(color: AppTheme.paperDeep)),
                            // 唱片纹路：几道极淡同心圆
                            CustomPaint(painter: _GroovePainter()),
                            // 中心孔
                            Center(
                              child: Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppTheme.ink.withValues(alpha: 0.55),
                                  border: Border.all(
                                      color: const Color(0xFFFDF7EC)
                                          .withValues(alpha: 0.5),
                                      width: 1.5),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  Icons.music_note_rounded,
                                  size: 18,
                                  color: const Color(0xFFFDF7EC)
                                      .withValues(alpha: 0.85),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 20),
          // 竖排曲名（像唱片封套上的题签）
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final c in chars.take(landscape ? 12 : 9))
                    Text(
                      c,
                      style: TextStyle(
                        fontFamily: 'MaShanZheng',
                        fontSize: 30,
                        height: 1.24,
                        color: const Color(0xFFFDF7EC).withValues(alpha: 0.95),
                        shadows: [
                          Shadow(
                              color: Colors.black.withValues(alpha: 0.35),
                              blurRadius: 8),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    [
                      _track?.genre ?? np.genre,
                      if (_track?.men != null && _track!.men != '待定')
                        _track!.men!,
                    ].where((e) => e.isNotEmpty).join(' · '),
                    style: TextStyle(
                      fontSize: 10.5,
                      letterSpacing: 1.4,
                      color: const Color(0xFFFDF7EC).withValues(alpha: 0.66),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String coverOf(NowPlaying np) =>
      GenreArt.of(_track?.genre ?? np.genre);

  // ---------------- 进度与控制 ----------------

  Widget _controls(NowPlaying np) {
    final ps = PlayerService.instance;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 26),
      child: Column(
        children: [
          // 进度：细线 + 可拖动
          StreamBuilder<Duration>(
            stream: ps.positionStream,
            builder: (_, snap) {
              final pos = snap.data ?? Duration.zero;
              final total = ps.duration ?? Duration.zero;
              final v = total.inMilliseconds == 0
                  ? 0.0
                  : (pos.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
              return Column(
                children: [
                  LayoutBuilder(
                    builder: (context, box) => GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragUpdate: (d) {
                        if (total.inMilliseconds == 0) return;
                        final f =
                            (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
                        ps.seek(Duration(
                            milliseconds:
                                (total.inMilliseconds * f).round()));
                      },
                      child: SizedBox(
                        height: 22,
                        child: Center(
                          child: Stack(
                            alignment: Alignment.centerLeft,
                            children: [
                              Container(
                                height: 2.5,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFDF7EC)
                                      .withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              FractionallySizedBox(
                                widthFactor: v,
                                child: Container(
                                  height: 2.5,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(colors: [
                                      AppTheme.gold.withValues(alpha: 0.7),
                                      AppTheme.gold,
                                    ]),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment(v * 2 - 1, 0),
                                child: Container(
                                  width: 9,
                                  height: 9,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: const Color(0xFFFDF7EC),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppTheme.gold
                                            .withValues(alpha: 0.5),
                                        blurRadius: 8,
                                        spreadRadius: 1,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_fmt(pos), style: _timeStyle),
                      Text(_fmt(total), style: _timeStyle),
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // 单曲循环
              Pressable(
                onTap: () {
                  HapticFeedback.selectionClick();
                  ps.setLoop(true);
                },
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: Icon(Icons.repeat_one_rounded,
                      size: 20,
                      color: const Color(0xFFFDF7EC).withValues(alpha: 0.6)),
                ),
              ),
              // 播放 / 暂停
              StreamBuilder<PlayerState>(
                stream: ps.stateStream,
                builder: (_, snap) {
                  final playing = snap.data?.playing ?? false;
                  return Pressable(
                    scale: 0.92,
                    onTap: () => ps.toggle(np.path,
                        title: np.title, genre: np.genre),
                    child: Container(
                      width: 66,
                      height: 66,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFFDF7EC),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.gold.withValues(alpha: 0.35),
                            blurRadius: 22,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: Icon(
                        playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 32,
                        color: AppTheme.cinnabarDeep,
                      ),
                    ),
                  );
                },
              ),
              // 停止并关闭
              Pressable(
                onTap: () {
                  HapticFeedback.selectionClick();
                  PlayerService.instance.stop();
                  Navigator.of(context).pop();
                },
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: Icon(Icons.close_rounded,
                      size: 20,
                      color: const Color(0xFFFDF7EC).withValues(alpha: 0.6)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  TextStyle get _timeStyle => TextStyle(
        fontSize: 10,
        letterSpacing: 0.6,
        color: const Color(0xFFFDF7EC).withValues(alpha: 0.55),
      );

  String _fmt(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
}

/// 唱片纹路：一圈圈极淡的黑色同心圆，让圆形封面有"黑胶"感
class _GroovePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final maxR = size.width / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = Colors.black.withValues(alpha: 0.10);
    for (var i = 1; i <= 9; i++) {
      canvas.drawCircle(c, maxR * (i / 10), paint);
    }
    // 一道高光弧，模拟光打在唱片上
    final rect = Rect.fromCircle(center: c, radius: maxR * 0.78);
    canvas.drawArc(
      rect,
      -2.4,
      0.9,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = maxR * 0.09
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.10),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
