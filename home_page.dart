import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../data/track_repository.dart';
import 'analysis_page.dart';
import 'import_page.dart';
import 'library_page.dart';
import 'settings_page.dart';
import 'transitions.dart';
import 'widgets/glass.dart';

/// 底部 Tab 外壳：乐库 / 听辨 / 导入 / 我的。
///
/// 底栏做成**悬浮的液态玻璃胶囊**（iOS 26 的 interaction 语言）：
/// 半透明 + 背景模糊 + 上缘高光，浮在内容之上而不是把内容顶上去，
/// 所以滚动列表时能透出卡片，玻璃才有"材质"的感觉。
///
/// extendBody: true 是让 body 延伸到悬浮栏下面；
/// 各页面自己在滚动底部留出 110 的空白，避免最后一条被遮。
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.repo});

  final TrackRepository repo;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _index = 0;

  static const _items = <_NavItem>[
    _NavItem('乐库', Icons.library_music_outlined, Icons.library_music_rounded),
    _NavItem('听辨', Icons.auto_graph_outlined, Icons.auto_graph_rounded),
    _NavItem('导入', Icons.add_circle_outline_rounded, Icons.add_circle_rounded),
    _NavItem('我的', Icons.person_outline_rounded, Icons.person_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _index,
        children: [
          LibraryPage(repo: widget.repo),
          AnalysisPage(repo: widget.repo),
          ImportPage(repo: widget.repo),
          SettingsPage(repo: widget.repo),
        ],
      ),
      bottomNavigationBar: _glassBar(),
    );
  }

  Widget _glassBar() {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(22, 0, 22, 10),
      child: GlassPanel(
        radius: 30,
        blur: 26,
        opacity: 0.6,
        borderOpacity: 0.6,
        padding: const EdgeInsets.all(6),
        child: SizedBox(
          height: 54,
          child: Row(
            children: [
              for (var i = 0; i < _items.length; i++)
                Expanded(child: _navButton(i)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navButton(int i) {
    final active = _index == i;
    final item = _items[i];
    return Pressable(
      scale: 0.93,
      onTap: () {
        if (_index == i) return;
        HapticFeedback.selectionClick();
        setState(() => _index = i);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 340),
        curve: MnCurves.spring,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: active
              ? AppTheme.cinnabar.withValues(alpha: 0.11)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 选中时图标轻轻上浮 1.5px，配合缩放产生"弹"的感觉
            AnimatedSlide(
              offset: active ? const Offset(0, -0.06) : Offset.zero,
              duration: const Duration(milliseconds: 340),
              curve: MnCurves.spring,
              child: AnimatedScale(
                scale: active ? 1.08 : 1.0,
                duration: const Duration(milliseconds: 340),
                curve: MnCurves.spring,
                child: Icon(
                  active ? item.activeIcon : item.icon,
                  size: 21,
                  color: active
                      ? AppTheme.cinnabar
                      : AppTheme.ink.withValues(alpha: 0.4),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              item.label,
              style: TextStyle(
                fontSize: 9.5,
                letterSpacing: 0.9,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                color: active
                    ? AppTheme.cinnabar
                    : AppTheme.ink.withValues(alpha: 0.45),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem {
  const _NavItem(this.label, this.icon, this.activeIcon);
  final String label;
  final IconData icon;
  final IconData activeIcon;
}
