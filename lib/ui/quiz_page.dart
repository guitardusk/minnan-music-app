import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/genre_art.dart';
import '../core/taxonomy.dart';
import '../core/theme.dart';
import '../data/local_prefs.dart';
import '../data/track_repository.dart';
import '../models/models.dart';
import '../services/player_service.dart';
import 'transitions.dart';
import 'widgets/mn_photo.dart';
import 'widgets/paper_texture.dart';
import 'widgets/seal_stamp.dart';

/// 听辨小考：把"听辨"这件事本身做成游戏。
///
/// 不额外造一套与音乐无关的玩法（消消乐那种），而是**用已有的分析引擎出题**：
/// 随机取库里一首已听辨过的曲子，问"这是什么乐器 / 什么管门 / 什么乐种"，
/// 正确答案来自引擎的判定，选项里的干扰项来自同类知识的其它项。
///
/// 两个设计要点：
///  1. 答错一定给解释（引擎的判定依据），让错也有收获
///  2. 考好一次盖一枚印，集满十二枚是十二律 —— 长期目标
class QuizPage extends StatefulWidget {
  const QuizPage({super.key, required this.repo});

  final TrackRepository repo;

  @override
  State<QuizPage> createState() => _QuizPageState();
}

enum _Phase { loading, noData, asking, verdict, finished }

class _QuizPageState extends State<QuizPage> {
  _Phase _phase = _Phase.loading;
  List<_Quiz> _quiz = const [];
  int _index = 0;
  int _score = 0;
  int _streak = 0;
  String? _picked;
  bool _lastCorrect = false;
  int _seals = 0;
  bool _newSeal = false;
  final List<_Quiz> _wrong = []; // 本局答错的题，结算时集中回顾

  static const _perQuestion = 20;
  static const _streakBonus = 5;
  static const _questionCount = 5;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    // 离开时停掉播放，避免回首页还在响
    PlayerService.instance.pause();
    super.dispose();
  }

  Future<void> _boot() async {
    _seals = (await LocalPrefs.get<int>('seals')) ?? 0;
    final built = await _buildQuiz();
    if (!mounted) return;
    setState(() {
      if (built == null || built.isEmpty) {
        _phase = _Phase.noData;
      } else {
        _quiz = built;
        _phase = _Phase.asking;
        _index = 0;
        _score = 0;
        _streak = 0;
        _picked = null;
      }
    });
    if (built != null && built.isNotEmpty) _playCurrent();
  }

  /// 出题：优先用"已听辨过"的曲目（有分析结果才能判乐器与管门）；
  /// 分析结果不够时，退化为"乐种题"（只需要听，不需要分析）。
  Future<List<_Quiz>?> _buildQuiz() async {
    final all = await widget.repo.list();
    final usable = all
        .where((t) => t.filePath.isNotEmpty && File(t.filePath).existsSync())
        .toList();
    if (usable.isEmpty) return null;

    final pool = <_Quiz>[];
    for (final t in usable) {
      final r = await widget.repo.loadAnalysis(t.id!);
      if (r == null) continue;
      final kinds = <String>[];
      if (r.instruments.isNotEmpty && r.instruments.first.score >= 0.42) {
        kinds.add('乐器');
      }
      if (r.menGuess != '待定' && Men.all.contains(r.menGuess)) {
        kinds.add('管门');
      }
      kinds.add('乐种');
      if (kinds.isEmpty) continue;
      pool.add(_makeQuiz(t, r, kinds[math.Random().nextInt(kinds.length)]));
    }

    // 不够就补乐种题（纯听，无需分析）
    if (pool.length < _questionCount) {
      for (final t in usable) {
        if (pool.length >= _questionCount) break;
        if (pool.any((q) => q.track.id == t.id)) continue;
        pool.add(_makeQuiz(t, null, '乐种'));
      }
    }
    if (pool.isEmpty) return null;
    pool.shuffle(math.Random());
    return pool.take(_questionCount).toList();
  }

  _Quiz _makeQuiz(Track t, AnalysisResult? r, String kind) {
    String answer;
    List<String> others;
    String explain;

    switch (kind) {
      case '乐器':
        answer = r!.instruments.first.name;
        others = Instruments.detectable.where((e) => e != answer).toList();
        explain = '判定依据：${r.instruments.first.evidence}';
      case '管门':
        answer = r!.menGuess;
        others = Men.all.where((e) => e != answer && e != '待定').toList();
        explain = Men.explain[answer] ?? '管门与主音、骨干音相关';
      default:
        answer = t.genre;
        others = Genres.all.where((e) => e != answer).toList();
        explain = GenreArt.blurbOf(answer);
    }

    others.shuffle(math.Random());
    final options = <String>[answer, ...others.take(3)]..shuffle(math.Random());
    return _Quiz(
      track: t,
      kind: kind,
      answer: answer,
      options: options,
      explain: explain,
      analysis: r,
    );
  }

  Future<void> _playCurrent() async {
    if (_index >= _quiz.length) return;
    final t = _quiz[_index].track;
    final ps = PlayerService.instance;
    await ps.playFile(t.filePath, title: t.title, genre: t.genre, trackId: t.id);
    // 跳到 20% 处：开头常是静场或长引子，从中间起更容易听出音色
    final total = ps.duration;
    if (total != null && total.inMilliseconds > 3000) {
      await ps.seek(Duration(milliseconds: (total.inMilliseconds * 0.2).round()));
    }
  }

  void _pick(String option) {
    if (_picked != null) return;
    final q = _quiz[_index];
    final correct = option == q.answer;
    HapticFeedback.mediumImpact();
    setState(() {
      _picked = option;
      _lastCorrect = correct;
      _phase = _Phase.verdict;
      if (correct) {
        _streak++;
        _score += _perQuestion + (_streak > 1 ? _streakBonus : 0);
      } else {
        _streak = 0;
        _wrong.add(q);
      }
    });
  }

  Future<void> _next() async {
    if (_index + 1 >= _quiz.length) {
      // 结算：80 分以上盖一枚印
      final gain = _score >= 80;
      if (gain && _seals < 12) {
        _seals++;
        await LocalPrefs.set('seals', _seals);
        _newSeal = true;
      }
      final best = (await LocalPrefs.get<int>('quiz_best')) ?? 0;
      if (_score > best) await LocalPrefs.set('quiz_best', _score);
      if (!mounted) return;
      setState(() => _phase = _Phase.finished);
      return;
    }
    setState(() {
      _index++;
      _picked = null;
      _phase = _Phase.asking;
    });
    _playCurrent();
  }

  Future<void> _restart() async {
    setState(() {
      _phase = _Phase.loading;
      _newSeal = false;
      _wrong.clear();
    });
    await _boot();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: PaperTexture()),
          const InkWatermark(text: '考', size: 220, alignment: Alignment.topLeft),
          SafeArea(
            child: Column(
              children: [
                _topBar(),
                Expanded(child: _content()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 18, 4),
      child: Row(
        children: [
          Pressable(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppTheme.card,
                shape: BoxShape.circle,
                border: Border.all(color: AppTheme.ink.withValues(alpha: 0.07)),
              ),
              child: const Icon(Icons.arrow_back_rounded, size: 19),
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('听辨小考',
                  style: Theme.of(context).textTheme.titleLarge),
              Text(
                _phase == _Phase.asking || _phase == _Phase.verdict
                    ? '第 ${_index + 1} / ${_quiz.length} 题 · 得分 $_score'
                    : '听一段，猜它是什么',
                style: TextStyle(
                    fontSize: 10.5,
                    letterSpacing: 0.8,
                    color: AppTheme.inkSoft.withValues(alpha: 0.85)),
              ),
            ],
          ),
          const Spacer(),
          // 集印进度
          Row(
            children: [
              SealStamp(text: '印', size: 24),
              const SizedBox(width: 4),
              Text('$_seals/12',
                  style: TextStyle(
                      fontSize: 11,
                      color: AppTheme.cinnabar.withValues(alpha: 0.9))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _content() {
    switch (_phase) {
      case _Phase.loading:
        return const Center(child: CircularProgressIndicator());
      case _Phase.noData:
        return _noData();
      case _Phase.finished:
        return _result();
      default:
        return _asking();
    }
  }

  // ---------------- 无数据 ----------------

  Widget _noData() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MnPhoto(
                asset: GenreArt.empty, height: 150, width: 150, radius: 75),
            const SizedBox(height: 18),
            const Text('还没有可以用来出题的曲子',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(
              '小考的题目来自你自己的曲库：\n先导入几首有音频的曲子，\n再在详情页点一次「开始听辨」，就能来考了。',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 12,
                  height: 1.9,
                  color: AppTheme.inkSoft.withValues(alpha: 0.9)),
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('回去准备'),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- 答题 ----------------

  Widget _asking() {
    final q = _quiz[_index];
    final answered = _picked != null;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
      children: [
        // 唱片 + 播放
        Center(
          child: Pressable(
            onTap: () {
              final ps = PlayerService.instance;
              ps.toggle(q.track.filePath,
                  title: q.track.title,
                  genre: q.track.genre,
                  trackId: q.track.id);
            },
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.ink.withValues(alpha: 0.18),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: ClipOval(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MnPhoto(
                      asset: GenreArt.of(q.track.genre),
                      radius: 0,
                      warmth: 0.02,
                    ),
                    Container(
                        color: AppTheme.ink.withValues(alpha: 0.18)),
                    Center(
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFFFDF7EC)
                              .withValues(alpha: 0.92),
                        ),
                        child: const Icon(Icons.play_arrow_rounded,
                            size: 26, color: AppTheme.cinnabarDeep),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: Text(
            answered ? '' : '点唱片试听，可反复听',
            style: TextStyle(
                fontSize: 10,
                letterSpacing: 0.8,
                color: AppTheme.inkSoft.withValues(alpha: 0.6)),
          ),
        ),
        const SizedBox(height: 22),

        // 题干
        Center(
          child: Text(
            q.kind == '乐器'
                ? '这段里，你听到的是哪件乐器？'
                : q.kind == '管门'
                    ? '这段的骨干音，更像是哪个管门？'
                    : '这段属于哪个乐种？',
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontFamily: 'MaShanZheng',
                fontSize: 21,
                height: 1.4,
                letterSpacing: 1),
          ),
        ),
        const SizedBox(height: 16),

        // 选项
        for (final o in q.options)
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: _option(o, q, answered),
          ),

        if (answered) ...[
          const SizedBox(height: 6),
          _verdictBox(q),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _next,
              child: Text(_index + 1 >= _quiz.length ? '看结果' : '下一题'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _option(String o, _Quiz q, bool answered) {
    final isAnswer = o == q.answer;
    final isPicked = o == _picked;

    Color border = AppTheme.ink.withValues(alpha: 0.08);
    Color bg = AppTheme.card;
    Color? textColor = AppTheme.ink;
    IconData? mark;

    if (answered) {
      if (isAnswer) {
        border = AppTheme.jade.withValues(alpha: 0.55);
        bg = AppTheme.jade.withValues(alpha: 0.08);
        textColor = AppTheme.jade;
        mark = Icons.check_circle_rounded;
      } else if (isPicked) {
        border = AppTheme.cinnabar.withValues(alpha: 0.5);
        bg = AppTheme.cinnabar.withValues(alpha: 0.06);
        textColor = AppTheme.cinnabar;
        mark = Icons.cancel_rounded;
      } else {
        textColor = AppTheme.ink.withValues(alpha: 0.35);
      }
    }

    return Pressable(
      onTap: answered ? null : () => _pick(o),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border, width: answered && isAnswer ? 1.6 : 1),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                o,
                style: TextStyle(
                  fontSize: 14.5,
                  letterSpacing: 0.6,
                  color: textColor,
                  fontWeight: answered && isAnswer
                      ? FontWeight.w600
                      : FontWeight.w400,
                ),
              ),
            ),
            if (mark != null) Icon(mark, size: 18, color: textColor),
          ],
        ),
      ),
    );
  }

  Widget _verdictBox(_Quiz q) {
    final ok = _lastCorrect;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: (ok ? AppTheme.jade : AppTheme.cinnabar).withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: (ok ? AppTheme.jade : AppTheme.cinnabar)
                .withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                ok
                    ? (_streak > 1 ? '对了 · 连中 $_streak 题' : '对了')
                    : '这次是「${q.answer}」',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: ok ? AppTheme.jade : AppTheme.cinnabar,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            q.explain,
            style: TextStyle(
                fontSize: 11.5,
                height: 1.7,
                color: AppTheme.ink.withValues(alpha: 0.72)),
          ),
          const SizedBox(height: 4),
          Text(
            '出自《${q.track.title}》',
            style: TextStyle(
                fontSize: 10,
                color: AppTheme.inkSoft.withValues(alpha: 0.7)),
          ),
        ],
      ),
    );
  }

  // ---------------- 结算 ----------------

  (String, String) _rank() {
    if (_score >= 100) return ('南音先生', '指、谱、曲皆通，耳力已到馆阁先生的地步');
    if (_score >= 80) return ('乐师', '能辨管门与音色，已入门径');
    if (_score >= 60) return ('秀才', '听得出大半，再多听几遍');
    return ('童子', '刚开始，童子功都是这么练的');
  }

  Widget _result() {
    final (title, desc) = _rank();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
      children: [
        Center(
          child: Column(
            children: [
              const SizedBox(height: 12),
              Text(
                '$_score',
                style: TextStyle(
                  fontFamily: 'MaShanZheng',
                  fontSize: 76,
                  height: 1,
                  color: AppTheme.cinnabar,
                ),
              ),
              const SizedBox(height: 6),
              Text('分',
                  style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 3,
                      color: AppTheme.inkSoft.withValues(alpha: 0.7))),
              const SizedBox(height: 18),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                decoration: BoxDecoration(
                  color: AppTheme.cinnabar.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                      color: AppTheme.cinnabar.withValues(alpha: 0.3)),
                ),
                child: Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'MaShanZheng',
                    fontSize: 24,
                    letterSpacing: 3,
                    color: AppTheme.cinnabarDeep,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(desc,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 11.5,
                      height: 1.7,
                      color: AppTheme.inkSoft.withValues(alpha: 0.9))),
              if (_newSeal) ...[
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SealStamp(text: '印', size: 34),
                    const SizedBox(width: 8),
                    Text('又盖了一枚印',
                        style: TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.cinnabar.withValues(alpha: 0.9))),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 26),
        _sealWall(),
        if (_wrong.isNotEmpty) ...[
          const SizedBox(height: 18),
          _wrongReview(),
        ],
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('先不玩了'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: _restart,
                child: const Text('再来一局'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// 本局错题回顾：答错的那几首集中列出来，可以点开重听。
  /// 一局玩完只记得"错了 2 道"没有意义，知道错在哪、再听一遍才有用。
  Widget _wrongReview() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('本局错题', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(width: 8),
              Text('${_wrong.length} 道',
                  style: TextStyle(
                      fontSize: 10.5,
                      color: AppTheme.cinnabar.withValues(alpha: 0.85))),
            ],
          ),
          const SizedBox(height: 4),
          Text('点一条可以回去重听那段',
              style: TextStyle(
                  fontSize: 10.5,
                  color: AppTheme.inkSoft.withValues(alpha: 0.8))),
          const SizedBox(height: 10),
          for (final q in _wrong)
            Pressable(
              onTap: () async {
                final ps = PlayerService.instance;
                await ps.playFile(q.track.filePath,
                    title: q.track.title,
                    genre: q.track.genre,
                    trackId: q.track.id);
                final total = ps.duration;
                if (total != null && total.inMilliseconds > 3000) {
                  await ps.seek(Duration(
                      milliseconds:
                          (total.inMilliseconds * 0.2).round()));
                }
              },
              child: Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Row(
                  children: [
                    Icon(Icons.play_circle_outline_rounded,
                        size: 16,
                        color: AppTheme.cinnabar.withValues(alpha: 0.7)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${q.track.title} · 应为「${q.answer}」',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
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

  /// 十二律印章墙：集满十二枚 =
  /// 黄钟、大吕、太簇、夹钟、姑洗、仲吕、蕤宾、林钟、夷则、南吕、无射、应钟
  Widget _sealWall() {
    const names = [
      '黄钟', '大吕', '太簇', '夹钟', '姑洗', '仲吕',
      '蕤宾', '林钟', '夷则', '南吕', '无射', '应钟',
    ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('十二律印',
                  style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              Text('已集 $_seals / 12',
                  style: TextStyle(
                      fontSize: 10.5,
                      color: AppTheme.inkSoft.withValues(alpha: 0.8))),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '古乐以十二律定音。考到 80 分以上盖一枚，集满十二枚为「律成」。',
            style: TextStyle(
                fontSize: 10.5,
                height: 1.6,
                color: AppTheme.inkSoft.withValues(alpha: 0.85)),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < 12; i++)
                if (i < _seals)
                  SealStamp(text: names[i], size: 42, angle: 0)
                else
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                          color: AppTheme.ink.withValues(alpha: 0.12),
                          style: BorderStyle.solid),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                          fontSize: 10,
                          color: AppTheme.ink.withValues(alpha: 0.25)),
                    ),
                  ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Quiz {
  const _Quiz({
    required this.track,
    required this.kind,
    required this.answer,
    required this.options,
    required this.explain,
    required this.analysis,
  });

  final Track track;
  final String kind;
  final String answer;
  final List<String> options;
  final String explain;
  final AnalysisResult? analysis;
}
