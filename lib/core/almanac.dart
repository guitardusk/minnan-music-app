/// 传统历法小工具：干支纪年、时辰、季节别称。
///
/// 这些东西不承担功能，但一个"闽南古乐"的 App
/// 如果落款写「2026年12月」而不是「岁次丙午 · 冬」，
/// 前面积累的所有古意都会在那一行穿帮。
class Almanac {
  static const _stems = ['甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸'];
  static const _branches = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];
  static const _zodiac = ['鼠', '牛', '虎', '兔', '龙', '蛇', '马', '羊', '猴', '鸡', '狗', '猪'];

  /// 干支纪年：2026 → 丙午
  static String ganzhiYear(int year) {
    final s = (year - 4) % 10;
    final b = (year - 4) % 12;
    return '${_stems[s]}${_branches[b]}';
  }

  static String zodiac(int year) => _zodiac[(year - 4) % 12];

  /// 时辰：把 24 小时折成十二时辰，并给一个古称
  /// 子夜、鸡鸣、平旦……这些名字出自《击壤歌》，比干巴巴的"凌晨"有味道
  static String shichen(DateTime t) {
    const names = [
      '夜半', '鸡鸣', '平旦', '日出', '食时', '隅中',
      '日中', '日昳', '晡时', '日入', '黄昏', '人定',
    ];
    const branches = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];
    // 23:00-01:00 为子时，所以整体后移一小时再取整
    final idx = ((t.hour + 1) ~/ 2) % 12;
    return '${names[idx]} · ${branches[idx]}时';
  }

  /// 季节：用农历月份感的别称，
  /// 12/1/2 → 冬（含腊月），3/4/5 → 春，6/7/8 → 夏，9/10/11 → 秋
  static String season(DateTime t) {
    switch (t.month) {
      case 12:
      case 1:
      case 2:
        return '冬';
      case 3:
      case 4:
      case 5:
        return '春';
      case 6:
      case 7:
      case 8:
        return '夏';
      default:
        return '秋';
    }
  }

  /// 完整落款：岁次丙午 · 冬 · 廿九
  static String colophon(DateTime t) {
    return '岁次${ganzhiYear(t.year)} · ${season(t)}月 · ${_dayName(t.day)}';
  }

  /// 农历日期的近似写法（只取常见的初一至三十），
  /// 没有真实农历数据，所以这里只作"落款观感"用，不当日期查。
  static String _dayName(int day) {
    const digits = ['十', '一', '二', '三', '四', '五', '六', '七', '八', '九'];
    if (day == 10) return '初十';
    if (day == 20) return '二十';
    if (day == 30) return '三十';
    final rest = day % 10;
    if (day < 10) return '初${digits[rest]}';
    if (day < 20) return '十${digits[rest]}';
    if (day < 30) return '廿${digits[rest]}';
    return '三十';
  }
}
