import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// 统一的图片组件。
///
/// 做了两件小事，但对观感影响很大：
/// 1. 轻微放大 + 顶部对齐，把素材右下角的生成水印裁到画面外；
/// 2. 盖一层极淡的暖色，让不同来源的图在同一界面里色调统一。
class MnPhoto extends StatelessWidget {
  const MnPhoto({
    super.key,
    required this.asset,
    this.height,
    this.width,
    this.radius = AppTheme.rCard,
    this.fit = BoxFit.cover,
    this.warmth = 0.06,
    this.cropWatermark = true,
  });

  final String asset;
  final double? height;
  final double? width;
  final double radius;
  final BoxFit fit;
  final double warmth;
  final bool cropWatermark;

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      asset,
      fit: fit,
      width: double.infinity,
      height: double.infinity,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, __, ___) => Container(
        color: AppTheme.paperDeep,
        alignment: Alignment.center,
        child: Icon(Icons.image_not_supported_outlined,
            color: AppTheme.inkSoft.withValues(alpha: 0.4), size: 22),
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        height: height,
        width: width,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 放大 8% 并以顶部对齐，把底部水印推出可视区
            if (cropWatermark)
              Transform.scale(
                scale: 1.08,
                alignment: Alignment.topCenter,
                child: image,
              )
            else
              image,
            // 极淡暖色叠加，统一色调
            if (warmth > 0)
              IgnorePointer(
                child: Container(
                  color: AppTheme.gold.withValues(alpha: warmth * 0.35),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 图片上的文字渐层，保证任何底图上文字都可读。
class PhotoScrim extends StatelessWidget {
  const PhotoScrim({
    super.key,
    this.from = const Color(0xCC2A241E),
    this.alignment = Alignment.bottomCenter,
  });

  final Color from;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: alignment == Alignment.bottomCenter
                ? Alignment.bottomLeft
                : Alignment.topLeft,
            end: alignment == Alignment.bottomCenter
                ? Alignment.topCenter
                : Alignment.bottomRight,
            colors: [from, from.withValues(alpha: 0.55), Colors.transparent],
            stops: const [0.0, 0.45, 1.0],
          ),
        ),
      ),
    );
  }
}
