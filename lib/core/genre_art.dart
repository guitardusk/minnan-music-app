/// 乐种 → 配图与主色。
///
/// 图片是工笔/水墨风格的闽南题材素材，统一放在 assets/images/。
/// 单独抽一个文件，是为了将来换图、加乐种时只改这里。
library;

class GenreArt {
  static const banner = 'assets/images/banner_nanyin.jpg';
  static const nanyin = 'assets/images/genre_nanyin.jpg';
  static const gezaixi = 'assets/images/genre_gezaixi.jpg';
  static const jinge = 'assets/images/genre_jinge.jpg';
  static const beiguan = 'assets/images/genre_beiguan.jpg';
  static const folk = 'assets/images/genre_folk.jpg';
  static const empty = 'assets/images/empty_state.jpg';

  static const _map = <String, String>{
    '南音': nanyin,
    '歌仔戏': gezaixi,
    '锦歌': jinge,
    '北管': beiguan,
    '褒歌': folk,
    '闽南语民谣': folk,
    '其他': banner,
  };

  /// 找不到就退回南音那张（南音是这套素材的基调）
  static String of(String genre) => _map[genre] ?? nanyin;

  /// 每个乐种一句话说明，列表和宫格里当副标题用。
  /// 措辞尽量给"外行也能懂"的定位，不用术语堆砌。
  static const blurb = <String, String>{
    '南音': '泉州古乐，上四管合奏，工乂谱记谱',
    '歌仔戏': '闽台地方戏曲，七字调与都马调',
    '锦歌': '漳州弹唱小调，月琴二弦作伴',
    '北管': '吹打乐，唢呐锣鼓热闹',
    '褒歌': '山野对唱，即兴成句',
    '闽南语民谣': '乡野小调，红砖厝下的歌',
    '其他': '尚未归类的录音',
  };

  static String blurbOf(String genre) => blurb[genre] ?? blurb['其他']!;
}
