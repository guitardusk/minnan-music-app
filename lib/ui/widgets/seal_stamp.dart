import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// 朱砂印章：把"状态"做成盖章，而不是一行灰字。
///
/// 细节都在这个小方块里：
///  · 用毛笔楷书，笔画才像刻的
///  · 整体 -4° 微微倾斜 —— 真实盖章不会是正的
///  · 边框用半透明朱砂、四角略不正 —— 模仿石章盖在纸上的渗墨
///  · 单字居中，两字竖排
class SealStamp extends StatelessWidget {
  const SealStamp({
    super.key,
    required this.text,
    this.size = 34,
    this.color = AppTheme.cinnabar,
    this.angle = -0.07,
  });

  final String text;
  final double size;
  final Color color;
  final double angle;

  @override
  Widget build(BuildContext context) {
    final chars = text.trim().split('');
    final single = chars.length <= 1;

    return Transform.rotate(
      angle: angle,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.08),
          border: Border.all(
            color: color.withValues(alpha: 0.82),
            width: size * 0.055,
          ),
          color: color.withValues(alpha: 0.06),
        ),
        alignment: Alignment.center,
        child: single
            ? Text(
                chars.first,
                style: TextStyle(
                  fontFamily: 'MaShanZheng',
                  fontSize: size * 0.58,
                  height: 1.0,
                  color: color.withValues(alpha: 0.92),
                ),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final c in chars.take(2))
                    Text(
                      c,
                      style: TextStyle(
                        fontFamily: 'MaShanZheng',
                        fontSize: size * 0.40,
                        height: 1.06,
                        color: color.withValues(alpha: 0.92),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

/// 一枚小小的"签"：竖长条，用来做今日曲签的左侧装饰。
class BambooSlip extends StatelessWidget {
  const BambooSlip({
    super.key,
    required this.text,
    this.width = 34,
    this.height = 92,
  });

  final String text;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final chars = text.split('');
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppTheme.paperDeep,
        borderRadius: BorderRadius.circular(width / 2),
        border: Border.all(color: AppTheme.cinnabar.withValues(alpha: 0.45)),
        boxShadow: [
          BoxShadow(
            color: AppTheme.ink.withValues(alpha: 0.08),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final c in chars.take(4))
            Text(
              c,
              style: TextStyle(
                fontFamily: 'MaShanZheng',
                fontSize: width * 0.42,
                height: 1.32,
                color: AppTheme.cinnabarDeep,
              ),
            ),
        ],
      ),
    );
  }
}
