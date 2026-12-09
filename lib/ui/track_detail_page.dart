import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart' show PlayerState;

import '../core/taxonomy.dart';
import '../data/track_repository.dart';
import '../models/models.dart';
import '../services/export_service.dart';
import '../services/player_service.dart';
import 'analysis_page.dart';
import 'widgets/instrument_bars.dart';
import 'widgets/pitch_curve.dart';
import 'widgets/spectrum_view.dart';

/// P3 曲目详情：播放、元数据、已缓存的听辨结果、进入听辨工作台。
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
    // 一定要取消订阅，否则离开页面后播放器状态还在往已销毁的 State 上写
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
    // 只监听"是否在播当前这首"，避免别的曲目在播时这里也亮起播放键
    _playerSub = PlayerService.instance.stateStream.listen((st) {
      if (!mounted) return;
      final same =
          PlayerService.instance.currentPath == _track?.filePath;
      final nowPlaying = st.playing && same;
      if (nowPlaying != _playing) setState(() => _playing = nowPlaying);
    });
  }

  Future<void> _togglePlay() async {
    final t = _track;
    if (t == null || t.filePath.isEmpty) {
      _toast('这条还没有音频文件，请到「导入」页添加');
      return;
    }
    if (!File(t.filePath).existsSync()) {
      _toast('音频文件已丢失（可能被系统清理），请重新导入');
      return;
    }
    await PlayerService.instance.toggle(t.filePath);
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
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
      appBar: AppBar(
        title: const Text('曲目'),
        actions: [
          if (_result != null)
            IconButton(
              tooltip: '分享听辨报告',
              icon: const Icon(Icons.ios_share),
              onPressed: () async {
                final f = await ExportService.instance
                    .exportAnalysisReport(t, _result!);
                await ExportService.instance.share(f);
              },
            ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'delete') {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Text('删除这条曲目？'),
                    content: const Text('只删除库里的记录，不会删你手机里的原始音频文件。'),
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
                if (ok == true && t.id != null) {
                  await widget.repo.delete(t.id!);
                  if (mounted) Navigator.pop(context);
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'delete', child: Text('删除曲目')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          _title(t),
          _player(t),
          _meta(t),
          _actions(t),
          if (_result != null) ..._analysisSection(_result!),
          _note(t),
        ],
      ),
    );
  }

  Widget _title(Track t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.title,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(
              [
                t.genre,
                if (t.subtype != null) t.subtype!,
                if (t.region != null) t.region!,
                if (t.performer != null) t.performer!,
              ].join(' · '),
              style: TextStyle(color: Colors.black.withValues(alpha: 0.5), fontSize: 13),
            ),
          ],
        ),
      );

  Widget _player(Track t) {
    final ps = PlayerService.instance;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Row(
        children: [
          IconButton.filled(
            iconSize: 30,
            onPressed: _togglePlay,
            icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
          ),
          const SizedBox(width: 8),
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
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(value: v, minHeight: 4),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_fmt(pos)} / ${_fmt(total)}',
                      style: TextStyle(
                          fontSize: 11, color: Colors.black.withValues(alpha: 0.45)),
                    ),
                  ],
                );
              },
            ),
          ),
          IconButton(
            tooltip: '单曲循环',
            icon: const Icon(Icons.repeat_one),
            onPressed: () => ps.setLoop(true),
          ),
        ],
      ),
    );
  }

  String _fmt(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  Widget _meta(Track t) {
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 68,
                child: Text(k,
                    style: TextStyle(
                        fontSize: 13, color: Colors.black.withValues(alpha: 0.45))),
              ),
              Expanded(child: Text(v, style: const TextStyle(fontSize: 13))),
            ],
          ),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          row('管门', t.men ?? '未填'),
          row('编制', t.instruments.isEmpty ? '未填' : t.instruments.join(' · ')),
          row('来源', t.source ?? '未填'),
          row('授权', t.license ?? '未填'),
          // 管门可手动修正：引擎判定不准时用户能改，改完写回数据库
          Row(
            children: [
              SizedBox(
                width: 68,
                child: Text('修正管门',
                    style: TextStyle(
                        fontSize: 13, color: Colors.black.withValues(alpha: 0.45))),
              ),
              DropdownButton<String>(
                value: Men.all.contains(t.men) ? t.men : Men.unknown,
                underline: const SizedBox.shrink(),
                style: const TextStyle(fontSize: 13, color: Colors.black87),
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
          if (t.men != null && Men.explain.containsKey(t.men))
            Padding(
              padding: const EdgeInsets.only(left: 68, top: 2),
              child: Text(
                Men.explain[t.men]!,
                style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.4)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _actions(Track t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => AnalysisPage(
                        repo: widget.repo,
                        track: t,
                      ),
                    ),
                  );
                  _load();
                },
                icon: const Icon(Icons.graphic_eq),
                label: Text(_result == null ? '开始听辨' : '重新听辨'),
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton.icon(
              onPressed: () => _showScore(t),
              icon: const Icon(Icons.music_note_outlined),
              label: const Text('谱面'),
            ),
          ],
        ),
      );

  void _showScore(Track t) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        builder: (_, ctrl) => ListView(
          controller: ctrl,
          padding: const EdgeInsets.all(16),
          children: [
            const Text('工乂谱谱字对照',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(
              '南音用"工乂谱"记谱。下表是常见谱字与简谱唱名的对应（默认正空门 D 调）。',
              style: TextStyle(fontSize: 12, color: Colors.black.withValues(alpha: 0.5)),
            ),
            const SizedBox(height: 12),
            Table(
              border: TableBorder.all(color: Colors.black12),
              children: [
                const TableRow(children: [
                  Padding(padding: EdgeInsets.all(6), child: Text('谱字')),
                  Padding(padding: EdgeInsets.all(6), child: Text('简谱')),
                ]),
                for (final c in GongcheScale.chars)
                  TableRow(children: [
                    Padding(
                        padding: const EdgeInsets.all(6), child: Text(c)),
                    Padding(
                        padding: const EdgeInsets.all(6),
                        child: Text(GongcheScale.toJianpu[c] ?? '')),
                  ]),
              ],
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  List<Widget> _analysisSection(AnalysisResult r) {
    return [
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Text('乐理判定',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _kv('主音', r.tonic),
            _kv('音阶', r.scaleType),
            _kv('管门', '${r.menGuess} ${(r.menConfidence * 100).round()}%'),
            _kv('速度', '${r.tempo.toStringAsFixed(0)} BPM'),
          ],
        ),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 6),
        child: Text('音高曲线',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: PitchCurve(time: r.f0Time, f0: r.f0),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 6),
        child: Text('乐器识别',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: InstrumentBars(items: r.instruments),
      ),
      if (r.spectrum.isNotEmpty) ...[
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 6),
          child: Text('平均频谱',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SpectrumView(spectrum: r.spectrum),
        ),
      ],
    ];
  }

  Widget _kv(String k, String v) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.black12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(k,
                style:
                    TextStyle(fontSize: 10, color: Colors.black.withValues(alpha: 0.4))),
            Text(v, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ],
        ),
      );

  Widget _note(Track t) {
    if (t.note == null || t.note!.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF8E7),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(t.note!,
            style: TextStyle(
                fontSize: 12, height: 1.5, color: Colors.black.withValues(alpha: 0.65))),
      ),
    );
  }
}
