import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart' show PlayerState;

import '../core/genre_art.dart';
import '../core/theme.dart';
import '../data/track_repository.dart';
import '../services/player_service.dart';
import 'analysis_page.dart';
import 'import_page.dart';
import 'library_page.dart';
import 'settings_page.dart';
import 'track_detail_page.dart';
import 'transitions.dart';
import 'widgets/glass.dart';

/// 底部 Tab 外壳：乐库 / 听辨 / 导入 / 我的。
///
/// 底栏做成**悬浮的液态玻璃胶囊**（iOS 26 的 interaction 语言）：
/// 半透明 + 背景模糊 + 上缘高光，浮在内容之上而不是把内容顶上去，
/// 所以滚动列表时能透出卡片，玻璃才有"材质"的感觉。
///
/// 玻璃栏上方是**迷你播放条**（音乐 App 的标配）：
/// 一旦开始播放，任何页面底部都会留一条正在放什么，随手可控。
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
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _MiniPlayer(repo: widget.repo),
          _glassBar(),
        ],
      ),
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
            // 选中时图标轻轻上浮，配合缩放产生"弹"的感觉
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

/// 迷你播放条：常驻在玻璃栏上方，只在有播放内容时出现。
class _MiniPlayer extends StatelessWidget {
  const _MiniPlayer({required this.repo});

  final TrackRepository repo;

  @override
  Widget build(BuildContext context) {
    final ps = PlayerService.instance;
    return ValueListenableBuilder<NowPlaying?>(
      valueListenable: ps.current,
      builder: (context, np, _) {
        return AnimatedSize(
          duration: const Duration(milliseconds: 300),
          curve: MnCurves.spring,
          alignment: Alignment.bottomCenter,
          child: np == null
              ? const SizedBox(width: double.infinity, height: 0)
              : SafeArea(
                  top: false,
                  minimum: const EdgeInsets.fromLTRB(22, 0, 22, 8),
                  child: Pressable(
                    scale: 0.99,
                    onTap: () {
                      if (np.trackId == null) return;
                      Navigator.of(context).push(
                        mnRoute(TrackDetailPage(
                            repo: repo, trackId: np.trackId!)),
                      );
                    },
                    child: GlassPanel(
                      radius: 20,
                      blur: 22,
                      opacity: 0.62,
                      borderOpacity: 0.55,
                      padding: const EdgeInsets.fromLTRB(8, 7, 6, 7),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.asset(
                              GenreArt.of(np.genre),
                              width: 38,
                              height: 38,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: 38,
                                height: 38,
                                color: AppTheme.paperDeep,
                                alignment: Alignment.center,
                                child: Icon(Icons.music_note_rounded,
                                    size: 16,
                                    color: AppTheme.ink
                                        .withValues(alpha: 0.35)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  np.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.3),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  np.genre.isEmpty ? '正在播放' : np.genre,
                                  maxLines: 1,
                                  style: TextStyle(
                                      fontSize: 10,
                                      color: AppTheme.inkSoft
                                          .withValues(alpha: 0.85)),
                                ),
                              ],
                            ),
                          ),
                          // 播放 / 暂停：跟着真实播放状态走
                          StreamBuilder<PlayerState>(
                            stream: ps.stateStream,
                            builder: (_, snap) {
                              final playing = snap.data?.playing ?? false;
                              return Pressable(
                                scale: 0.88,
                                onTap: () => ps.toggle(np.path,
                                    title: np.title, genre: np.genre),
                                child: Container(
                                  width: 34,
                                  height: 34,
                                  decoration: const BoxDecoration(
                                    color: AppTheme.cinnabar,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    playing
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    size: 20,
                                    color: const Color(0xFFFDF7EC),
                                  ),
                                ),
                              );
                            },
                          ),
                          Pressable(
                            scale: 0.85,
                            onTap: () => ps.stop(),
                            child: SizedBox(
                              width: 30,
                              height: 34,
                              child: Icon(Icons.close_rounded,
                                  size: 16,
                                  color:
                                      AppTheme.ink.withValues(alpha: 0.4)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _NavItem {
  const _NavItem(this.label, this.icon, this.activeIcon);
  final String label;
  final IconData icon;
  final IconData activeIcon;
}
