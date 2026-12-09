import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'data/track_repository.dart';
import 'ui/home_page.dart';

/// 入口。
///
/// 启动时先灌示例元数据（只灌一次），再进首页。
/// 初始化放在 runApp 之前会白屏太久，这里用 FutureBuilder 包一层，
/// 让用户先看到加载态。
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repo = TrackRepository.instance();
  final seeded = await repo.seedIfEmpty();
  debugPrint('[闽南乐库] 启动完成，本次灌入示例 $seeded 条');
  runApp(MinNanMusicApp(repo: repo));
}

class MinNanMusicApp extends StatelessWidget {
  const MinNanMusicApp({super.key, required this.repo});

  final TrackRepository repo;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '闽南乐库',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: HomePage(repo: repo),
      // 中文界面不需要多语言包，但 locale 固定成 zh 能让系统控件（日期选择等）走中文
      locale: const Locale('zh', 'CN'),
    );
  }
}
