import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'widgets/glass.dart';

/// 标准转场：水平滑入 + 淡入，类似 iOS / ColorOS 的推入。
///
/// 三个细节决定了"原生感"：
///  1. 新页面从右侧整幅滑入（不是从底部弹起）
///  2. 被压住的旧页面同步左移 1/4 幅并变暗 —— 产生纵深
///  3. 时长比 Material 默认略长（380ms），配 easeOutQuint 起步快收尾稳
Route<T> mnRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 380),
    reverseTransitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (_, __, ___) => page,
    transitionsBuilder: (_, animation, secondaryAnimation, child) {
      final enter = CurvedAnimation(
        parent: animation,
        curve: MnCurves.enter,
        reverseCurve: MnCurves.exit,
      );
      final exit = CurvedAnimation(
        parent: secondaryAnimation,
        curve: MnCurves.enter,
        reverseCurve: MnCurves.exit,
      );

      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(enter),
        child: FadeTransition(
          opacity: Tween<double>(begin: 0.82, end: 1).animate(enter),
          child: SlideTransition(
            // 自己被压在下一层时左移，形成 iOS 那种"牌叠"纵深
            position: Tween<Offset>(
              begin: Offset.zero,
              end: const Offset(-0.22, 0),
            ).animate(exit),
            child: child,
          ),
        ),
      );
    },
  );
}

/// 月洞门转场：新页面从一个圆里向外展开，像穿过园林的月洞门。
///
/// 这是给「闽南文化房」专用的 —— 进一间屋子，用滑入太现代了，
/// 圆形展开才配得上红砖厝的门洞意象。
///
/// 关键点：opaque 必须设为 false，否则下层页面不会被绘制，
/// 圆形之外会露出黑底，就没有"门开在墙上"的效果了。
Route<T> moonGateRoute<T>(Widget page, {Offset? origin}) {
  return PageRouteBuilder<T>(
    opaque: false,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 640),
    reverseTransitionDuration: const Duration(milliseconds: 440),
    pageBuilder: (_, __, ___) => page,
    transitionsBuilder: (context, animation, secondary, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeInOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return AnimatedBuilder(
        animation: curved,
        builder: (context, _) {
          final size = MediaQuery.of(context).size;
          final center = origin ?? Offset(size.width / 2, size.height * 0.44);
          return ClipPath(
            clipper: _CircleRevealClipper(
              progress: curved.value,
              center: center,
            ),
            child: child,
          );
        },
      );
    },
  );
}

class _CircleRevealClipper extends CustomClipper<Path> {
  _CircleRevealClipper({required this.progress, required this.center});

  final double progress;
  final Offset center;

  @override
  Path getClip(Size size) {
    // 半径取到屏幕对角线，保证 progress=1 时完全覆盖
    final maxR = math.sqrt(size.width * size.width + size.height * size.height);
    return Path()
      ..addOval(Rect.fromCircle(center: center, radius: maxR * progress));
  }

  @override
  bool shouldReclip(covariant _CircleRevealClipper old) =>
      old.progress != progress || old.center != center;
}

/// 按压反馈：按下快速缩小，松手回弹带轻微过冲 + 触觉反馈。
///
/// 手机 App 的"高级感"很大程度来自这个手感。
/// 没有它，点击就像在点网页上的 div。
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    required this.onTap,
    this.scale = 0.96,
    this.haptic = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final bool haptic;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final disabled = widget.onTap == null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: disabled
          ? null
          : (_) {
              setState(() => _down = true);
              if (widget.haptic) Feedback.forTap(context);
            },
      onTapUp: disabled ? null : (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1.0,
        // 按下 90ms 快速响应，松开 260ms 弹簧回位（有过冲）
        duration: Duration(milliseconds: _down ? 90 : 260),
        curve: _down ? Curves.easeOut : MnCurves.spring,
        child: widget.child,
      ),
    );
  }
}
