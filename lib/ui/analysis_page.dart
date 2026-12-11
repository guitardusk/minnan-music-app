import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/theme.dart';

import '../core/taxonomy.dart';
import '../data/track_repository.dart';
import '../models/models.dart';
import '../services/analysis_service.dart';
import '../services/export_service.dart';
import '../services/player_service.dart';
import '../services/recorder_service.dart';
import 'quiz_page.dart';
import 'transitions.dart';
import 'widgets/chroma_dial.dart';
import 'widgets/pitch_ribbon.dart';
import 'widgets/ink_spectrum.dart';
import 'widgets/instrument_bars.dart';

/// P4 听辨工作台。
///
/// 两种进入方式：
///  1) 从曲目详情带 track 进来 —— 分析完结果会存进数据库（可反复看）
///  2) 从底部 Tab 直接进来 —— 现场录音或临时选文件，只做即时听辨，不归档
class AnalysisPage extends StatefulWidget {
  const AnalysisPage({super.key, required this.repo, this.track});

  final TrackRepository repo;
  final Track? track;

  @override
  State<AnalysisPage> createState() => _AnalysisPageState();
}

enum _Phase { idle, recording, analyzing, done, failed }

class _AnalysisPageState extends State<AnalysisPage> {
  _Phase _phase = _Phase.idle;
  String _errMsg = '';
  AnalysisResult? _result;
  String? _workingPath; // 当前待分析的音频路径
  String _workingTitle = '';
  Timer? _tick;
  int _recordSec = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final t = widget.track;
    if (t != null) {
      _workingPath = t.filePath;
      _workingTitle = t.title;
      if (t.filePath.isNotEmpty) {
        _loadCached();
      }
    }
  }

  Future<void> _loadCached() async {
    final t = widget.track;
    if (t?.id == null) return;
    final cached = await widget.repo.loadAnalysis(t!.id!);
    if (!mounted) return;
    if (cached != null) {
      setState(() {
        _result = cached;
        _phase = _Phase.done;
      });
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  // ---------------- 录音 ----------------

  Future<void> _startRecording() async {
    final ok = await RecorderService.instance.hasPermission();
    if (!ok) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failed;
        _errMsg = '没有麦克风权限。请到手机「设置 → 应用 → 闽南乐库 → 权限」里打开麦克风。';
      });
      return;
    }
    await RecorderService.instance.start();
    setState(() {
      _phase = _Phase.recording;
      _recordSec = 0;
      _result = null;
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _recordSec++);
    });
  }

  Future<void> _stopRecordingAndAnalyze() async {
    _tick?.cancel();
    final path = await RecorderService.instance.stop();
    if (path == null) {
      setState(() {
        _phase = _Phase.failed;
        _errMsg = '录音没有生成文件，请重试。';
      });
      return;
    }
    _workingPath = path;
    _workingTitle = '现场录音 ${DateTime.now().hour}:${DateTime.now().minute.toString().padLeft(2, '0')}';
    await _analyze();
  }

  Future<void> _pickFile() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.audio,
      allowMultiple: false,
      withData: false,
    );
    final path = res?.files.single.path;
    if (path == null) return;
    _workingPath = path;
    _workingTitle = res!.files.single.name;
    await _analyze();
  }

  // ---------------- 分析 ----------------

  Future<void> _analyze() async {
    final path = _workingPath;
    if (path == null || path.isEmpty || !File(path).existsSync()) {
      setState(() {
        _phase = _Phase.failed;
        _errMsg = '找不到音频文件，请重新选择或导入。';
      });
      return;
    }
    setState(() {
      _phase = _Phase.analyzing;
      _errMsg = '';
      _result = null;
    });

    try {
      final trackId = widget.track?.id ?? 0;
      final r = await AnalysisService.instance.analyzeFile(trackId, path);
      if (!mounted) return;
      setState(() {
        _result = r;
        _phase = _Phase.done;
      });
      // 带曲目进来才落库，临时听辨不污染曲库
      if (widget.track?.id != null) {
        setState(() => _saving = true);
        await widget.repo.saveAnalysis(r);
        await widget.repo.setStatus(widget.track!.id!, 'done');
        if (mounted) setState(() => _saving = false);
      }
    } on AnalysisException catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failed;
        _errMsg = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failed;
        _errMsg = '分析过程出错：$e';
      });
    }
  }

  // ---------------- UI ----------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('听辨工作台'),
        actions: [
          if (_phase == _Phase.analyzing)
            IconButton(
              tooltip: '取消',
              icon: const Icon(Icons.close),
              onPressed: () async {
                await AnalysisService.instance.cancel();
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 112),
        children: [
          // 从底部 Tab 进来（没有指定曲目）时，先给一个"去玩一局"的入口
          if (widget.track == null) _quizEntry(),
          _sourceCard(),
          if (_phase == _Phase.analyzing) _analyzingView(),
          if (_phase == _Phase.failed) _errorView(),
          if (_phase == _Phase.done && _result != null) ..._resultView(_result!),
        ],
      ),
    );
  }

  /// 听辨小考入口。放在听辨页最上方：
  /// 实测听辨是"做事"，小考是"练耳"，两者天然挨着。
  Widget _quizEntry() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Pressable(
        onTap: () => Navigator.of(context).push(
          mnRoute(QuizPage(repo: widget.repo)),
        ),
        child: Container(
          decoration: AppTheme.cardDeco(),
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppTheme.cinnabar.withValues(alpha: 0.14),
                      AppTheme.gold.withValues(alpha: 0.12),
                    ],
                  ),
                  border: Border.all(
                      color: AppTheme.cinnabar.withValues(alpha: 0.2)),
                ),
                child: const Icon(Icons.psychology_alt_rounded,
                    size: 22, color: AppTheme.cinnabar),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('听辨小考',
                            style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: AppTheme.gold.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Text('练耳',
                              style: TextStyle(
                                  fontSize: 8,
                                  letterSpacing: 1,
                                  color: AppTheme.gold
                                      .withValues(alpha: 0.95))),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '听一段，猜乐器与管门；考好了盖一枚十二律印',
                      style: TextStyle(
                          fontSize: 10.5,
                          height: 1.5,
                          color: AppTheme.inkSoft.withValues(alpha: 0.9)),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  size: 18, color: AppTheme.ink.withValues(alpha: 0.25)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sourceCard() {
    final hasTrack = widget.track != null;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              hasTrack ? _workingTitle : '选择要听辨的音频',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              hasTrack
                  ? (_result != null && _saving == false
                      ? (_result!.corrected ? '已有结果（人工修正过）' : '已有分析结果，可直接查看或重新听辨')
                      : '这条曲目还没有听辨过')
                  : '录音或选一个文件，分析结果只在本页显示，不会写进曲库',
              style: TextStyle(fontSize: 12, color: AppTheme.ink.withValues(alpha: 0.5)),
            ),
            const SizedBox(height: 12),
            if (_phase == _Phase.recording)
              _recordingBar()
            else if (_phase == _Phase.analyzing)
              const SizedBox(
                height: 48,
                child: Center(child: Text('分析中，请稍候…')),
              )
            else
              Row(
                children: [
                  if (hasTrack)
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _analyze,
                        icon: const Icon(Icons.play_circle_outline),
                        label: Text(_result == null ? '分析这条曲目' : '重新分析'),
                      ),
                    )
                  else ...[
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _startRecording,
                        icon: const Icon(Icons.mic),
                        label: const Text('现场录音'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickFile,
                        icon: const Icon(Icons.folder_open),
                        label: const Text('选文件'),
                      ),
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _recordingBar() {
    return Row(
      children: [
        const Icon(Icons.fiber_manual_record, color: Color(0xFFB3261E), size: 14),
        const SizedBox(width: 6),
        Text('录音中 ${_recordSec}s',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        const Spacer(),
        OutlinedButton(
          onPressed: () async {
            _tick?.cancel();
            await RecorderService.instance.cancel();
            setState(() => _phase = _Phase.idle);
          },
          child: const Text('放弃'),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: _stopRecordingAndAnalyze,
          child: const Text('停止并分析'),
        ),
      ],
    );
  }

  Widget _analyzingView() => const _AnalyzingView();

/// 分析进行中的动效。
///
/// 不用系统默认的转圈：静止的 spinner 会让人觉得"卡住了"。
/// 这里做三件事——
///  · 一段朱砂弧持续旋转（表示在动）
///  · 中心一个圆随节奏脉动（心跳感）
///  · 底部文案按真实的分析步骤轮播（让等待是有信息的）

  Widget _errorView() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFDECEA),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.error_outline, color: Color(0xFFB3261E), size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(_errMsg,
                  style: const TextStyle(fontSize: 13, height: 1.5)),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _resultView(AnalysisResult r) {
    final t = widget.track;
    return [
      if (_workingPath != null && _workingPath!.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: [
              OutlinedButton.icon(
                onPressed: () => _playWorking(),
                icon: const Icon(Icons.play_arrow, size: 18),
                label: const Text('对照听'),
              ),
              const Spacer(),
              if (t != null)
                TextButton.icon(
                  onPressed: () async {
                    final f = await ExportService.instance
                        .exportAnalysisReport(t, r);
                    await ExportService.instance.share(f);
                  },
                  icon: const Icon(Icons.ios_share, size: 18),
                  label: const Text('分享报告'),
                ),
            ],
          ),
        ),
      _sectionTitle('乐理判定'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          children: [
            Row(
              children: [
                _judge('主音', r.tonic, '频率最低、时值最长的稳定音'),
                _judge('音阶', r.scaleType, '按色谱能量推测'),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _judge('管门', r.menGuess,
                    Men.explain[r.menGuess] ?? '需结合谱字核对',
                    sub: '置信度 ${(r.menConfidence * 100).round()}%'),
                _judge('速度', '${r.tempo.toStringAsFixed(0)} BPM', '按节拍脉冲估计'),
              ],
            ),
            const SizedBox(height: 14),
            Center(child: ChromaDial(chroma: r.chroma, tonic: r.tonic, scaleType: r.scaleType)),
          ],
        ),
      ),
      _sectionTitle('音高曲线'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: PitchRibbon(time: r.f0Time, f0: r.f0, tonic: r.tonic, height: 200),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Text(
          '纵轴为对数频率，横线是 C2/C3/C4/C5 参考线。'
          '五声音阶的旋律在图上会呈现明显的"跳级"间隔。',
          style: TextStyle(fontSize: 11, color: AppTheme.ink.withValues(alpha: 0.45), height: 1.5),
        ),
      ),
      _sectionTitle('乐器识别'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: InstrumentBars(items: r.instruments),
      ),
      _sectionTitle('平均频谱'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: InkSpectrum(spectrum: r.spectrum, height: 140),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
        child: Text(
          'V1 说明：乐器识别基于频谱特征规则（低频占比、谐波性、起音密度等）打分，'
          '并非神经网络模型，准确率约 60–75%，会受混响与多件乐器同奏影响。'
          'V2 会用你标注的数据训练真正的分类模型。',
          style: TextStyle(fontSize: 11, color: AppTheme.ink.withValues(alpha: 0.45), height: 1.6),
        ),
      ),
    ];
  }

  Future<void> _playWorking() async {
    final p = _workingPath;
    if (p == null) return;
    await PlayerService.instance.toggle(p, title: _workingTitle);
  }

  Widget _sectionTitle(String s) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
        child: Text(s,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      );

  Widget _judge(String label, String value, String hint, {String? sub}) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.ink.withValues(alpha: 0.08)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(label,
                    style: TextStyle(
                        fontSize: 10, color: AppTheme.ink.withValues(alpha: 0.4))),
                const Spacer(),
                if (sub != null)
                  Text(sub,
                      style: TextStyle(
                          fontSize: 9, color: AppTheme.ink.withValues(alpha: 0.35))),
              ],
            ),
            const SizedBox(height: 3),
            Text(value,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 3),
            Text(hint,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 10,
                    height: 1.4,
                    color: AppTheme.ink.withValues(alpha: 0.4))),
          ],
        ),
      ),
    );
  }

  /// 12 音级色谱条形：能直观看出用了哪几个音，五声调式一眼可辨
}

class _AnalyzingView extends StatefulWidget {
  const _AnalyzingView();

  @override
  State<_AnalyzingView> createState() => _AnalyzingViewState();
}

class _AnalyzingViewState extends State<_AnalyzingView>
    with TickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  )..repeat();

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  )..repeat(reverse: true);

  static const _steps = [
    '正在解码音频…',
    '逐帧估算音高…',
    '折叠十二律色谱…',
    '比对五声音阶…',
    '判定乐器音色…',
  ];
  int _step = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 1200), (_) {
      if (mounted) setState(() => _step = (_step + 1) % _steps.length);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _spin.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 36),
      child: Column(
        children: [
          SizedBox(
            width: 98,
            height: 98,
            child: Stack(
              alignment: Alignment.center,
              children: [
                ScaleTransition(
                  scale: Tween<double>(begin: 0.88, end: 1.1).animate(
                    CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
                  ),
                  child: Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppTheme.cinnabar.withValues(alpha: 0.06),
                    ),
                  ),
                ),
                RotationTransition(
                  turns: _spin,
                  child: CustomPaint(
                    size: const Size(98, 98),
                    painter: _ArcPainter(),
                  ),
                ),
                const Icon(Icons.graphic_eq_rounded,
                    size: 26, color: AppTheme.cinnabar),
              ],
            ),
          ),
          const SizedBox(height: 18),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 320),
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.25),
                  end: Offset.zero,
                ).animate(anim),
                child: child,
              ),
            ),
            child: Text(
              _steps[_step],
              key: ValueKey(_step),
              style: TextStyle(
                fontSize: 12.5,
                letterSpacing: 1,
                color: AppTheme.inkSoft.withValues(alpha: 0.9),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCircle(center: c, radius: size.width / 2 - 3);
    // 底环
    canvas.drawArc(
      rect,
      0,
      6.2832,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppTheme.cinnabar.withValues(alpha: 0.10),
    );
    // 朱砂弧（270°），配合旋转就是"在跑"的观感
    canvas.drawArc(
      rect,
      -1.5708,
      4.712,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          colors: [
            AppTheme.cinnabar.withValues(alpha: 0.0),
            AppTheme.cinnabar,
          ],
          stops: const [0.55, 1.0],
          transform: const GradientRotation(-1.5708),
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

