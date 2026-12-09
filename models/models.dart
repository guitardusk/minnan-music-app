/// 数据模型。全部为纯 Dart 类，不依赖 Flutter，方便单测。
library;

/// 一条曲目（音频 + 元数据）。
class Track {
  final int? id;
  final String title; // 曲名
  final String genre; // 乐种：南音/歌仔戏/…
  final String? subtype; // 南音下分：指/谱/曲
  final String? men; // 管门
  final List<String> instruments; // 编制
  final String? performer; // 演唱/演奏者
  final String? region; // 地区（泉州/厦门/漳州/台湾…）
  final String? source; // 来源说明
  final String? license; // 授权（CC-BY / PD / 自有）
  final String filePath; // 本地音频绝对路径
  final int durationMs; // 时长
  final String? note; // 备注
  final DateTime createdAt;
  final String analysisStatus; // none / done / corrected

  const Track({
    this.id,
    required this.title,
    required this.genre,
    this.subtype,
    this.men,
    this.instruments = const [],
    this.performer,
    this.region,
    this.source,
    this.license,
    required this.filePath,
    this.durationMs = 0,
    this.note,
    required this.createdAt,
    this.analysisStatus = 'none',
  });

  Track copyWith({
    int? id,
    String? title,
    String? genre,
    String? subtype,
    String? men,
    List<String>? instruments,
    String? performer,
    String? region,
    String? source,
    String? license,
    String? filePath,
    int? durationMs,
    String? note,
    DateTime? createdAt,
    String? analysisStatus,
  }) {
    return Track(
      id: id ?? this.id,
      title: title ?? this.title,
      genre: genre ?? this.genre,
      subtype: subtype ?? this.subtype,
      men: men ?? this.men,
      instruments: instruments ?? this.instruments,
      performer: performer ?? this.performer,
      region: region ?? this.region,
      source: source ?? this.source,
      license: license ?? this.license,
      filePath: filePath ?? this.filePath,
      durationMs: durationMs ?? this.durationMs,
      note: note ?? this.note,
      createdAt: createdAt ?? this.createdAt,
      analysisStatus: analysisStatus ?? this.analysisStatus,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'genre': genre,
        'subtype': subtype,
        'men': men,
        'instruments': instruments.join('|'),
        'performer': performer,
        'region': region,
        'source': source,
        'license': license,
        'file_path': filePath,
        'duration_ms': durationMs,
        'note': note,
        'created_at': createdAt.toIso8601String(),
        'analysis_status': analysisStatus,
      };

  factory Track.fromMap(Map<String, Object?> m) => Track(
        id: m['id'] as int?,
        title: (m['title'] as String?) ?? '未命名',
        genre: (m['genre'] as String?) ?? '其他',
        subtype: m['subtype'] as String?,
        men: m['men'] as String?,
        instruments: ((m['instruments'] as String?) ?? '')
            .split('|')
            .where((e) => e.isNotEmpty)
            .toList(),
        performer: m['performer'] as String?,
        region: m['region'] as String?,
        source: m['source'] as String?,
        license: m['license'] as String?,
        filePath: (m['file_path'] as String?) ?? '',
        durationMs: (m['duration_ms'] as int?) ?? 0,
        note: m['note'] as String?,
        createdAt: DateTime.tryParse((m['created_at'] as String?) ?? '') ??
            DateTime.now(),
        analysisStatus: (m['analysis_status'] as String?) ?? 'none',
      );
}

/// 乐器识别结果的一项。
class InstrumentScore {
  final String name;
  final double score; // 0~1 置信度
  final String evidence; // 判定依据（人话），方便用户判断可不可信

  const InstrumentScore({
    required this.name,
    required this.score,
    required this.evidence,
  });

  factory InstrumentScore.fromMap(Map<String, Object?> m) => InstrumentScore(
        name: (m['name'] as String?) ?? '未知',
        score: ((m['score'] as num?) ?? 0).toDouble(),
        evidence: (m['evidence'] as String?) ?? '',
      );
}

/// 一次听辨的完整结果。字段与原生侧 JSON 一一对应。
class AnalysisResult {
  final int trackId;
  final double durationSec;

  /// 音高曲线：每帧一个基频（Hz），0 表示该帧无可靠音高。
  final List<double> f0;

  /// 音高曲线的时间轴（秒），与 f0 等长。
  final List<double> f0Time;

  /// 12 维色谱（C, C#, … B），归一化到和为 1。
  final List<double> chroma;

  /// 平均频谱（用于画频谱包络），已降采样到固定 bin 数。
  final List<double> spectrum;

  final double tempo; // BPM
  final String tonic; // 主音音名，如 D
  final String scaleType; // 五声 / 六声 / 七声
  final String menGuess; // 推测管门
  final double menConfidence; // 管门置信度
  final List<InstrumentScore> instruments;
  final bool corrected; // 是否被人工修正过

  const AnalysisResult({
    required this.trackId,
    required this.durationSec,
    required this.f0,
    required this.f0Time,
    required this.chroma,
    required this.spectrum,
    required this.tempo,
    required this.tonic,
    required this.scaleType,
    required this.menGuess,
    required this.menConfidence,
    required this.instruments,
    this.corrected = false,
  });

  /// 把结果压成一行摘要，列表页直接用。
  String get summary =>
      '$tonic 主音 · $scaleType · $menGuess · ${tempo.toStringAsFixed(0)} BPM';

  Map<String, Object?> toMap() => {
        'track_id': trackId,
        'duration_sec': durationSec,
        'f0': f0,
        'f0_time': f0Time,
        'chroma': chroma,
        'spectrum': spectrum,
        'tempo': tempo,
        'tonic': tonic,
        'scale_type': scaleType,
        'men_guess': menGuess,
        'men_confidence': menConfidence,
        'instruments': instruments
            .map((e) => {'name': e.name, 'score': e.score, 'evidence': e.evidence})
            .toList(),
        'corrected': corrected,
      };

  /// 原生侧返回的 Map → 对象。容错处理，缺字段给默认值。
  factory AnalysisResult.fromMap(int trackId, Map<Object?, Object?> raw) {
    List<double> dblList(Object? v) =>
        ((v as List?) ?? const []).map((e) => (e as num).toDouble()).toList();
    final insRaw = (raw['instruments'] as List?) ?? const [];
    return AnalysisResult(
      trackId: trackId,
      durationSec: ((raw['duration_sec'] as num?) ?? 0).toDouble(),
      f0: dblList(raw['f0']),
      f0Time: dblList(raw['f0_time']),
      chroma: dblList(raw['chroma']),
      spectrum: dblList(raw['spectrum']),
      tempo: ((raw['tempo'] as num?) ?? 0).toDouble(),
      tonic: (raw['tonic'] as String?) ?? '?',
      scaleType: (raw['scale_type'] as String?) ?? '未知',
      menGuess: (raw['men_guess'] as String?) ?? '待定',
      menConfidence: ((raw['men_confidence'] as num?) ?? 0).toDouble(),
      instruments: insRaw
          .map((e) => InstrumentScore.fromMap(
              Map<String, Object?>.from(e as Map<Object?, Object?>)))
          .toList(),
      corrected: (raw['corrected'] as bool?) ?? false,
    );
  }
}
