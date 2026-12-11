import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 极简键值存储：一个 JSON 文件，读一次缓存在内存里。
///
/// 为什么不加 shared_preferences：
/// 这个 App 要存的只有"集了几枚印""最高分"几个数字，
/// 为它多引一个平台插件不划算（多一个原生依赖就多一处打包出错的可能）。
class LocalPrefs {
  LocalPrefs._();

  static File? _file;
  static Map<String, dynamic> _cache = {};
  static bool _loaded = false;

  static Future<void> _ensure() async {
    if (_loaded) return;
    final dir = await getApplicationDocumentsDirectory();
    _file = File(p.join(dir.path, 'mn_prefs.json'));
    if (await _file!.exists()) {
      try {
        final raw = await _file!.readAsString();
        _cache = (jsonDecode(raw) as Map).cast<String, dynamic>();
      } catch (_) {
        _cache = {};
      }
    }
    _loaded = true;
  }

  static Future<T?> get<T>(String key) async {
    await _ensure();
    return _cache[key] as T?;
  }

  static Future<void> set(String key, Object? value) async {
    await _ensure();
    if (value == null) {
      _cache.remove(key);
    } else {
      _cache[key] = value;
    }
    await _file!.writeAsString(jsonEncode(_cache), flush: true);
  }
}
