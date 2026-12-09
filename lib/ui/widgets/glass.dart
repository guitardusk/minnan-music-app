import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// 液态玻璃面板（iOS 26 那种"半透明 + 折射高光"的材质）。
///
/// 实现拆解，四层叠出来的效果：
///  1. BackdropFilter 模糊背景 —— 让底下的内容透出来但化开
///  2. 半透明白色填充 —— 提亮，形成"玻璃本体"
///  3. 顶部到中部的渐变高光 —— 模拟光在玻璃上缘的折射
///  4. 细白边 + 外阴影 —— 切出边界，避免和背景糊在一起
///
/// 注意：BackdropFilter 开销不小。只用在底栏、悬浮按钮、浮层这些
/// 数量固定的地方；列表项里用普通卡片（见 AppTheme.cardDeco）。
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.radius = 24,
    this.blur = 22,
    this.opacity = 0.55,
    this.padding,
    this.borderOpacity = 0.55,
    this.tinted = false,
  });

  final Widget child;
  final double radius;
  final double blur;
  final double opacity;
  final EdgeInsets? padding;
  final double borderOpacity;

  /// 带暖色：用于需要和"宣纸"更融合的场景（比如浮在图片上）
  final bool tinted;

  @override
  Widget build(BuildContext context) {
    final base = tinted ? const Color(0xFFFDF7EC) : Colors.white;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            // 渐变=玻璃本体的厚度感：上缘更亮，下缘略暗
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                base.withValues(alpha: (opacity + 0.14).clamp(0.0, 1.0)),
                base.withValues(alpha: opacity),
                base.withValues(alpha: (opacity - 0.08).clamp(0.0, 1.0)),
              ],
              stops: const [0.0, 0.45, 1.0],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: borderOpacity),
              width: 0.9,
            ),
            boxShadow: [
              // 外阴影：把玻璃"托"起来
              BoxShadow(
                color: AppTheme.ink.withValues(alpha: 0.10),
                blurRadius: 26,
                offset: const Offset(0, 8),
              ),
              // 内高光：上缘一道极细的亮线，是玻璃感的关键
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.5),
                blurRadius: 1,
                offset: const Offset(0, -1),
                spreadRadius: -0.5,
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

/// 圆形玻璃按钮（详情页返回、分享、播放这类悬浮控件）
class GlassCircle extends StatelessWidget {
  const GlassCircle({
    super.key,
    required this.child,
    this.size = 40,
    this.onTap,
    this.dark = false,
  });

  final Widget child;
  final double size;
  final VoidCallback? onTap;

  /// 浮在深色图片上时用深色玻璃，图标转白
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: dark
                    ? [
                        AppTheme.ink.withValues(alpha: 0.42),
                        AppTheme.ink.withValues(alpha: 0.26),
                      ]
                    : [
                        Colors.white.withValues(alpha: 0.72),
                        Colors.white.withValues(alpha: 0.5),
                      ],
              ),
              border: Border.all(
                color: dark
                    ? Colors.white.withValues(alpha: 0.28)
                    : Colors.white.withValues(alpha: 0.6),
                width: 0.9,
              ),
            ),
            alignment: Alignment.center,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// 弹性曲线：按下快、回弹带一点过冲。
/// 手感差异主要来自这个"过冲"，纯 easeOut 会显得软塌塌。
class MnCurves {
  static const spring = Cubic(0.22, 1.35, 0.36, 1.0);
  static const enter = Curves.easeOutQuint;
  static const exit = Curves.easeInQuart;
}
