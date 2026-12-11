import 'package:flutter/material.dart';

/// 视觉系统：闽南「红砖厝 + 宣纸 + 朱砂」。
///
/// 不用 Material 默认配色，因为默认方案是通用蓝紫，
/// 放在一个讲南音的 App 上会显得像模板。这里每个色都对应具体实物：
///   宣纸米白 —— 页面底
///   朱砂     —— 主色，取自南音琵琶的漆与庙宇门楣
///   靛蓝     —— 洞箫的冷调、闽南蓝布衫
///   暗金     —— 工尺谱描金与漆线雕
///   墨       —— 文字
class AppTheme {
  // ---- 色 ----
  static const paper = Color(0xFFF7F2E6); // 宣纸
  static const paperDeep = Color(0xFFEFE7D5); // 纸的暗部
  static const card = Color(0xFFFCF8EF); // 卡片底
  static const ink = Color(0xFF2A241E); // 墨
  static const inkSoft = Color(0xFF6B6055); // 淡墨
  static const cinnabar = Color(0xFFA63A2C); // 朱砂
  static const cinnabarDeep = Color(0xFF8A2B20);
  static const indigo = Color(0xFF2E4A5C); // 靛蓝
  static const gold = Color(0xFFB08A4A); // 暗金
  static const jade = Color(0xFF4A6B5C); // 青瓷

  static const rCard = 16.0;
  static const rPill = 24.0;
  static const gap = 16.0;

  /// 卡片统一装饰：细边 + 极淡阴影，避免 Material 卡片的塑料感
  static BoxDecoration cardDeco({
    double radius = rCard,
    Color? color,
    bool border = true,
    bool shadow = true,
  }) {
    return BoxDecoration(
      color: color ?? card,
      borderRadius: BorderRadius.circular(radius),
      border: border ? Border.all(color: ink.withValues(alpha: 0.07)) : null,
      boxShadow: shadow
          ? [
              BoxShadow(
                color: ink.withValues(alpha: 0.045),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ]
          : null,
    );
  }

  /// 细横线（分隔）
  static Widget hairline() =>
      Container(height: 1, color: ink.withValues(alpha: 0.06));

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: cinnabar,
      brightness: Brightness.light,
    ).copyWith(
      primary: cinnabar,
      onPrimary: const Color(0xFFFDF7EC),
      secondary: indigo,
      tertiary: gold,
      surface: paper,
      onSurface: ink,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: paper,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: const AppBarTheme(
        backgroundColor: paper,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: ink),
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w600,
          color: ink,
          letterSpacing: 1.2,
        ),
      ),
      // 标题走毛笔楷书（马善政毛笔楷书），正文仍用系统字体：
      // 书法字做正文会难读，但用在大标题上，整页的"古意"立刻立起来。
      // 注意书法字体只有一个字重，字重一律 w400 —— 设 bold 会变成假粗、笔画糊。
      textTheme: const TextTheme(
        displaySmall: TextStyle(
          fontFamily: 'MaShanZheng',
          fontSize: 34,
          fontWeight: FontWeight.w400,
          color: ink,
          letterSpacing: 1.5,
          height: 1.25,
        ),
        titleLarge: TextStyle(
          fontFamily: 'MaShanZheng',
          fontSize: 24,
          fontWeight: FontWeight.w400,
          color: ink,
          letterSpacing: 1.2,
          height: 1.3,
        ),
        titleMedium: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: ink,
          letterSpacing: 0.4,
        ),
        bodyMedium: TextStyle(fontSize: 14, color: ink, height: 1.5),
        bodySmall: TextStyle(fontSize: 12, color: inkSoft, height: 1.5),
        labelSmall: TextStyle(fontSize: 10, color: inkSoft, letterSpacing: 1.2),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rPill)),
        side: BorderSide(color: ink.withValues(alpha: 0.1)),
        backgroundColor: card,
        selectedColor: cinnabar.withValues(alpha: 0.12),
        labelStyle: const TextStyle(fontSize: 12, color: ink),
        showCheckmark: false,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: cinnabar,
          foregroundColor: const Color(0xFFFDF7EC),
          minimumSize: const Size(0, 50),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(
              fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: 1),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: cinnabar,
          minimumSize: const Size(0, 46),
          side: BorderSide(color: cinnabar.withValues(alpha: 0.35)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 14, letterSpacing: 0.6),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: cinnabar),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: card,
        hintStyle: TextStyle(color: inkSoft.withValues(alpha: 0.6), fontSize: 13),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: ink.withValues(alpha: 0.08)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: ink.withValues(alpha: 0.08)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: cinnabar.withValues(alpha: 0.5)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: ink.withValues(alpha: 0.06),
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: ink,
        contentTextStyle: const TextStyle(color: Color(0xFFF7F2E6), fontSize: 13),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
