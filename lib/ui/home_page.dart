import 'package:flutter/material.dart';

import '../data/track_repository.dart';
import 'analysis_page.dart';
import 'import_page.dart';
import 'library_page.dart';
import 'settings_page.dart';

/// 底部四个 Tab 的外壳：乐库 / 听辨 / 导入 / 我的。
///
/// 用 IndexedStack 而不是切换 body：
/// 曲库列表滚动位置、听辨页的分析结果、导入页的待处理队列，
/// 切 Tab 时都不会被销毁，回来还是原样。
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.repo});

  final TrackRepository repo;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          LibraryPage(repo: widget.repo),
          AnalysisPage(repo: widget.repo),
          ImportPage(repo: widget.repo),
          SettingsPage(repo: widget.repo),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        backgroundColor: const Color(0xFFFDF9F1),
        indicatorColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.library_music_outlined),
            selectedIcon: Icon(Icons.library_music),
            label: '乐库',
          ),
          NavigationDestination(
            icon: Icon(Icons.graphic_eq_outlined),
            selectedIcon: Icon(Icons.graphic_eq),
            label: '听辨',
          ),
          NavigationDestination(
            icon: Icon(Icons.file_download_outlined),
            selectedIcon: Icon(Icons.file_download),
            label: '导入',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: '我的',
          ),
        ],
      ),
    );
  }
}
