/// 闽南音乐领域知识常量表。
///
/// 这里集中放"乐种 / 管门 / 乐器 / 工尺谱"这些领域词，
/// 好处是将来要改文案、加乐种，只动这一个文件。
library;

/// 乐种（大类）。直接存中文，方便导出 CSV 与用户阅读。
class Genres {
  static const nanyin = '南音';
  static const gezaixi = '歌仔戏';
  static const jinge = '锦歌';
  static const beiguan = '北管';
  static const baoge = '褒歌';
  static const all = <String>[
    '南音',
    '歌仔戏',
    '锦歌',
    '北管',
    '褒歌',
    '闽南语民谣',
    '其他',
  ];

  /// 南音三大类：指（套曲）、谱（器乐）、曲（唱曲）
  static const nanyinSubtypes = <String>['指', '谱', '曲'];
}

/// 南音"管门"（调门体系）。
///
/// ⚠️ 重要：管门与绝对音高的精确对应关系由各馆阁传承略有差异，
/// 下面 [menByTonic] 的映射是"工程初始值"，需由南音老师校订后再定稿。
/// 校订方法：改这个 Map 即可，不需要动算法。
class Men {
  static const zhengkong = '正空门';
  static const beisi = '倍思管';
  static const wuliusigong = '五六四工';
  static const maoyiguan = '毛一管';
  static const unknown = '待定';

  static const all = <String>[zhengkong, beisi, wuliusigong, maoyiguan, unknown];

  /// 主音音名（C/D/E/F/G/A/B）→ 候选管门。值为空表示该音不常用作管门主音。
  static const menByTonic = <String, String>{
    'D': zhengkong,
    'C': beisi,
    'F': wuliusigong,
    'G': maoyiguan,
  };

  /// 每个管门的一句话说明，用于界面提示，避免用户看不懂术语。
  static const explain = <String, String>{
    zhengkong: '正空门：南音最常用管门，箫、弦以 D 为骨干音。',
    beisi: '倍思管：音区较低沉，常用于《三千两金》一类曲目。',
    wuliusigong: '五六四工：以 F 为骨干音，唱腔明亮。',
    maoyiguan: '毛一管：以 G 为骨干音，多用于"谱"（器乐曲）。',
    unknown: '未能可靠判定，可手动修正。',
  };
}

/// 乐器。南音"上四管 / 下四管"编制在这里体现。
class Instruments {
  static const dongxiao = '洞箫';
  static const erxian = '二弦';
  static const pipa = '琵琶';
  static const sanxian = '三弦';
  static const paiban = '拍板';
  static const voice = '人声（唱）';

  /// 下四管（打击）
  static const xiaoguan = '响盏';
  static const shuangling = '双铃';
  static const sibao = '四宝';
  static const jiaoluo = '叫锣';

  /// V1 引擎能识别的类别（其余先归入"其他"）
  static const detectable = <String>[
    dongxiao,
    erxian,
    pipa,
    sanxian,
    paiban,
    voice,
  ];

  /// 乐器 → 编制归属，界面右上角打标签用
  static const section = <String, String>{
    dongxiao: '上四管',
    erxian: '上四管',
    pipa: '上四管',
    sanxian: '上四管',
    paiban: '上四管（执拍）',
    xiaoguan: '下四管',
    shuangling: '下四管',
    sibao: '下四管',
    jiaoluo: '下四管',
    voice: '唱',
  };

  /// 每件乐器的典型基频范围（Hz），既是界面提示，也是识别引擎的先验。
  static const f0Range = <String, List<double>>{
    dongxiao: [220, 1200],
    erxian: [300, 1400],
    pipa: [150, 1200],
    sanxian: [110, 800],
    voice: [120, 800],
  };
}

/// 工尺谱（南音写作"工乂谱"）音名，用于谱面展示与将来做谱音对照。
class GongcheScale {
  /// 南音工乂谱的谱字（从低到高，常见一套）
  static const chars = <String>['乂', '工', '六', '士', '一', '下乂', '下工', '下六'];

  /// 谱字 → 简谱唱名（默认正空门 D 调，仅作展示参考）
  static const toJianpu = <String, String>{
    '乂': '6',
    '工': '1',
    '六': '2',
    '士': '3',
    '一': '5',
    '下乂': '低6',
    '下工': '低1',
    '下六': '低2',
  };
}
