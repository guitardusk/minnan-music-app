import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart' show PlayerState;

import '../core/almanac.dart';
import '../core/genre_art.dart';
import '../core/taxonomy.dart';
import '../core/theme.dart';
import '../data/track_repository.dart';
import '../models/models.dart';
import '../services/player_service.dart';
import 'analysis_page.dart';
import 'transitions.dart';
import 'widgets/glass.dart';
import 'widgets/chroma_dial.dart';
import 'widgets/pitch_ribbon.dart';
import 'widgets/ink_spectrum.dart';
import 'widgets/instrument_bars.dart';
import 'widgets/share_card.dart';
import 'widgets/mn_photo.dart';

/// P3 曲目详情：顶部大图 + 播放 + 元数据 + 已缓存的听辨结果。
class TrackDetailPage extends StatefulWidget {
  const TrackDetailPage({super.key, required this.repo, required this.trackId});

  final TrackRepository repo;
  final int trackId;

  @override
  State<TrackDetailPage> createState() => _TrackDetailPageState();
}

class _TrackDetailPageState extends State<TrackDetailPage> {
  Track? _track;
  AnalysisResult? _result;
  bool _loading = true;
  bool _playing = false;
  StreamSubscription<PlayerState>? _playerSub;

  @override
  void initState() {
    super.initState();
    _load();
    _bindPlayer();
  }

  @override
  void dispose() {
    _playerSub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final t = await widget.repo.byId(widget.trackId);
    final r = await widget.repo.loadAnalysis(widget.trackId);
    if (!mounted) return;
    setState(() {
      _track = t;
      _result = r;
      _loading = false;
    });
  }

  void _bindPlayer() {
    _playerSub = PlayerService.instance.stateStream.listen((st) {
      if (!mounted) return;
      final same = PlayerService.instance.currentPath == _track?.filePath;
      final nowPlaying = st.playing && same;
      if (nowPlaying != _playing) setState(() => _playing = nowPlaying);
    });
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _togglePlay() async {
    final t = _track;
    if (t == null || t.filePath.isEmpty) {
      _toast('这条还没有音频文件，到「导入」页添加后就能听');
      return;
    }
    if (!File(t.filePath).existsSync()) {
      _toast('音频文件已丢失（可能被系统清理），请重新导入');
      return;
    }
    await PlayerService.instance.toggle(t.filePath,
        title: t.title, genre: t.genre, trackId: t.id);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final t = _track;
    if (t == null) {
      return const Scaffold(body: Center(child: Text('曲目不存在')));
    }

    return Scaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          _appBar(t),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Column(
                children: [
                  _player(t),
                  const SizedBox(height: 12),
                  _meta(t),
                  const SizedBox(height: 12),
                  _actions(t),
                  if (_result != null) ..._analysisSection(_result!),
                  _note(t),
                  _colophon(t),
                  const SizedBox(height: 36),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------- 顶部大图 ----------------

  Widget _appBar(Track t) {
    return SliverAppBar(
      expandedHeight: 232,
      pinned: true,
      stretch: true,
      backgroundColor: AppTheme.paper,
      surfaceTintColor: Colors.transparent,
      leadingWidth: 56,
      leading: Padding(
        padding: const EdgeInsets.only(left: 10),
        child: Pressable(
          onTap: () => Navigator.of(context).pop(),
          child: GlassCircle(
            size: 36,
            dark: true,
            child: const Icon(Icons.arrow_back_rounded,
                size: 19, color: Color(0xFFFDF7EC)),
          ),
        ),
      ),
      actions: [
        Pressable(
            onTap: () => _showShareCard(t),
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: GlassCircle(
                size: 36,
                dark: true,
                child: const Icon(Icons.ios_share_rounded,
                    size: 17, color: Color(0xFFFDF7EC)),
              ),
            ),
          ),
        PopupMenuButton<String>(
          icon: Icon(Icons.more_horiz_rounded,
              color: AppTheme.ink.withValues(alpha: 0.7)),
          onSelected: (v) async {
            if (v == 'delete') {
              final ok = await _confirmDelete();
              if (ok == true && t.id != null) {
                await widget.repo.delete(t.id!);
                if (mounted) Navigator.of(context).pop();
              }
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'delete', child: Text('删除曲目')),
          ],
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        stretchModes: const [StretchMode.zoomBackground],
        background: Stack(
          fit: StackFit.expand,
          children: [
            Hero(
              tag: 'track-${t.id}',
              child: MnPhoto(
                asset: GenreArt.of(t.genre),
                radius: 0,
                warmth: 0.03,
              ),
            ),
            // 底部压深，让标题在浅色图上也读得清
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppTheme.ink.withValues(alpha: 0.18),
                    Colors.transparent,
                    AppTheme.ink.withValues(alpha: 0.78),
                  ],
                  stops: const [0.0, 0.42, 1.0],
                ),
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFFDF7EC),
                      letterSpacing: 1.2,
                      height: 1.3,
                      shadows: [
                        Shadow(color: Color(0x66000000), blurRadius: 10),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    [
                      t.genre,
                      if (t.subtype != null) t.subtype!,
                      if (t.region != null) t.region!,
                    ].join(' · '),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: const Color(0xFFFDF7EC).withValues(alpha: 0.82),
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  final GlobalKey _cardKey = GlobalKey();

  /// 分享卡片预览：先让用户看见要发出去的东西，再点分享。
  void _showShareCard(Track t) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RepaintBoundary(
                key: _cardKey,
                child: ShareCard(track: t, result: _result),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text('取消',
                        style: TextStyle(
                            color: const Color(0xFFFDF7EC)
                                .withValues(alpha: 0.75))),
                  ),
                  const SizedBox(width: 14),
                  FilledButton.icon(
                    onPressed: () async {
                      await captureAndShareCard(_cardKey, t.title);
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.ios_share_rounded, size: 16),
                    label: const Text('分享这张卡片'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<bool?> _confirmDelete() {
    return showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('删除这条曲目？', style: TextStyle(fontSize: 16)),
        content: const Text('只删除库里的记录，不会删你手机里的原始音频文件。',
            style: TextStyle(fontSize: 13)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('删除')),
        ],
      ),
    );
  }

  // ---------------- 播放条 ----------------

  Widget _player(Track t) {
    final ps = PlayerService.instance;
    return Container(
      decoration: AppTheme.cardDeco(radius: 18),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Row(
        children: [
          Pressable(
            onTap: _togglePlay,
            scale: 0.9,
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: AppTheme.cinnabar,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.cinnabar.withValues(alpha: 0.28),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(
                _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: const Color(0xFFFDF7EC),
                size: 26,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: StreamBuilder<Duration>(
              stream: ps.positionStream,
              builder: (_, snap) {
                final pos = snap.data ?? Duration.zero;
                final total = t.durationMs > 0
                    ? Duration(milliseconds: t.durationMs)
                    : (ps.duration ?? Duration.zero);
                final v = total.inMilliseconds == 0
                    ? 0.0
                    : (pos.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: v,
                        minHeight: 3,
                        backgroundColor: AppTheme.ink.withValues(alpha: 0.07),
                        valueColor:
                            const AlwaysStoppedAnimation(AppTheme.cinnabar),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          '${_fmt(pos)} / ${_fmt(total)}',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: AppTheme.inkSoft.withValues(alpha: 0.8),
                            letterSpacing: 0.4,
                          ),
                        ),
                        const Spacer(),
                        if (t.performer != null && t.performer!.isNotEmpty)
                          Text(
                            t.performer!,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: AppTheme.inkSoft.withValues(alpha: 0.8),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
          IconButton(
            tooltip: '单曲循环',
            icon: Icon(Icons.repeat_one_rounded,
                size: 19, color: AppTheme.ink.withValues(alpha: 0.45)),
            onPressed: () => ps.setLoop(true),
          ),
        ],
      ),
    );
  }

  String _fmt(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  // ---------------- 元数据 ----------------

  Widget _meta(Track t) {
    return Container(
      decoration: AppTheme.cardDeco(radius: 18),
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      child: Column(
        children: [
          _row('管门', t.men ?? '未填', AppTheme.indigo),
          AppTheme.hairline(),
          _row('编制',
              t.instruments.isEmpty ? '未填' : t.instruments.join(' · '), AppTheme.gold),
          AppTheme.hairline(),
          _row('来源', t.source ?? '未填', null),
          AppTheme.hairline(),
          _row('授权', t.license ?? '未填', null),
          AppTheme.hairline(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 56,
                  child: Text('管门修正',
                      style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.inkSoft.withValues(alpha: 0.9))),
                ),
                DropdownButton<String>(
                  value: Men.all.contains(t.men) ? t.men : Men.unknown,
                  underline: const SizedBox.shrink(),
                  borderRadius: BorderRadius.circular(12),
                  style: const TextStyle(fontSize: 13, color: AppTheme.ink),
                  items: [
                    for (final m in Men.all)
                      DropdownMenuItem(value: m, child: Text(m)),
                  ],
                  onChanged: (v) async {
                    if (v == null || t.id == null) return;
                    await widget.repo.update(t.copyWith(men: v));
                    await widget.repo.setStatus(t.id!, 'corrected');
                    _load();
                  },
                ),
              ],
            ),
          ),
          if (t.men != null && Men.explain.containsKey(t.men))
            Padding(
              padding: const EdgeInsets.only(left: 56, bottom: 4),
              child: Text(
                Men.explain[t.men]!,
                style: TextStyle(
                    fontSize: 10.5,
                    height: 1.6,
                    color: AppTheme.inkSoft.withValues(alpha: 0.75)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(String k, String v, Color? accent) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 56,
            child: Text(k,
                style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.inkSoft.withValues(alpha: 0.9))),
          ),
          Expanded(
            child: Text(
              v,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: accent ?? AppTheme.ink,
                fontWeight: accent != null ? FontWeight.w500 : FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------- 操作 ----------------

  Widget _actions(Track t) {
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: () async {
              await Navigator.of(context).push(
                mnRoute(AnalysisPage(repo: widget.repo, track: t)),
              );
              _load();
            },
            icon: const Icon(Icons.graphic_eq_rounded, size: 19),
            label: Text(_result == null ? '开始听辨' : '重新听辨'),
          ),
        ),
        const SizedBox(width: 10),
        OutlinedButton.icon(
          onPressed: () => _showScore(t),
          icon: const Icon(Icons.music_note_outlined, size: 18),
          label: const Text('谱面'),
        ),
      ],
    );
  }

  void _showScore(Track t) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.62,
        builder: (_, ctrl) => ListView(
          controller: ctrl,
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppTheme.ink.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const Text('工乂谱谱字对照',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1)),
            const SizedBox(height: 6),
            Text(
              '南音用"工乂谱"记谱。下表是常见谱字与简谱唱名的对应（默认正空门 D 调）。',
              style: TextStyle(
                  fontSize: 12,
                  height: 1.6,
                  color: AppTheme.inkSoft.withValues(alpha: 0.9)),
            ),
            const SizedBox(height: 14),
            Container(
              decoration: AppTheme.cardDeco(radius: 12),
              child: Table(
                border: TableBorder.symmetric(
                  inside: BorderSide(
                      color: AppTheme.ink.withValues(alpha: 0.07)),
                ),
                children: [
                  TableRow(
                    decoration: BoxDecoration(
                        color: AppTheme.cinnabar.withValues(alpha: 0.06)),
                    children: const [
                      Padding(
                          padding: EdgeInsets.all(10),
                          child: Text('谱字',
                              style: TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w600))),
                      Padding(
                          padding: EdgeInsets.all(10),
                          child: Text('简谱',
                              style: TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w600))),
                    ],
                  ),
                  for (final c in GongcheScale.chars)
                    TableRow(children: [
                      Padding(
                          padding: const EdgeInsets.all(10),
                          child: Text(c,
                              style: const TextStyle(
                                  fontSize: 16, letterSpacing: 2))),
                      Padding(
                          padding: const EdgeInsets.all(10),
                          child: Text(GongcheScale.toJianpu[c] ?? '',
                              style: TextStyle(
                                  fontSize: 13,
                                  color: AppTheme.inkSoft.withValues(alpha: 0.9)))),
                    ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- 听辨结果 ----------------

  List<Widget> _analysisSection(AnalysisResult r) {
    return [
      const SizedBox(height: 20),
      _sectionTitle('乐理判定'),
      Container(
        decoration: AppTheme.cardDeco(radius: 18),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        child: Column(
          children: [
            Row(
              children: [
                _judge('主音', r.tonic, AppTheme.cinnabar),
                const SizedBox(width: 8),
                _judge('音阶', r.scaleType, AppTheme.indigo),
                const SizedBox(width: 8),
                _judge('管门', r.menGuess, AppTheme.gold,
                    sub: '${(r.menConfidence * 100).round()}%'),
                const SizedBox(width: 8),
                _judge('速度', r.tempo.toStringAsFixed(0), AppTheme.jade,
                    sub: 'BPM'),
              ],
            ),
            const SizedBox(height: 14),
            Center(child: ChromaDial(chroma: r.chroma, tonic: r.tonic, scaleType: r.scaleType)),
          ],
        ),
      ),
      _sectionTitle('音高曲线'),
      Container(
        decoration: AppTheme.cardDeco(radius: 18),
        padding: const EdgeInsets.fromLTRB(6, 12, 6, 6),
        child: PitchRibbon(time: r.f0Time, f0: r.f0, tonic: r.tonic, height: 190),
      ),
      _sectionTitle('乐器识别'),
      Container(
        decoration: AppTheme.cardDeco(radius: 18),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        child: InstrumentBars(items: r.instruments),
      ),
      if (r.spectrum.isNotEmpty) ...[
        _sectionTitle('平均频谱'),
        Container(
          decoration: AppTheme.cardDeco(radius: 18),
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
          child: InkSpectrum(spectrum: r.spectrum, height: 140),
        ),
      ],
    ];
  }

  Widget _sectionTitle(String s) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
        child: Row(
          children: [
            Container(
                width: 3, height: 13, color: AppTheme.cinnabar),
            const SizedBox(width: 8),
            Text(s,
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: 1)),
          ],
        ),
      );

  Widget _judge(String label, String value, Color color, {String? sub}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(label,
                style: TextStyle(
                    fontSize: 9.5,
                    color: AppTheme.inkSoft.withValues(alpha: 0.9))),
            const SizedBox(height: 4),
            Text(
              value,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700, color: color),
            ),
            if (sub != null)
              Text(sub,
                  style: TextStyle(
                      fontSize: 8.5,
                      color: color.withValues(alpha: 0.7))),
          ],
        ),
      ),
    );
  }


  /// 落款：用干支纪年给这条记录题个尾。
  /// 古籍卷末都有一行小字记年月，这几行小字是整页"古意"的收口。
  Widget _colophon(Track t) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 4),
      child: Center(
        child: Text(
          '收录于 ${Almanac.colophon(t.createdAt)}',
          style: TextStyle(
            fontFamily: 'MaShanZheng',
            fontSize: 12.5,
            letterSpacing: 1.6,
            color: AppTheme.ink.withValues(alpha: 0.34),
          ),
        ),
      ),
    );
  }

  Widget _note(Track t) {
    if (t.note == null || t.note!.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.gold.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.gold.withValues(alpha: 0.18)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.format_quote_rounded,
                size: 16, color: AppTheme.gold.withValues(alpha: 0.8)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(t.note!,
                  style: TextStyle(
                      fontSize: 12,
                      height: 1.7,
                      color: AppTheme.ink.withValues(alpha: 0.8))),
            ),
          ],
        ),
      ),
    );
  }
}
