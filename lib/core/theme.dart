import 'package:flutter/material.dart';

/// 全局视觉风格：素雅的"宣纸 + 朱砂"配色，贴合闽南传统气质。
/// 不用第三方 UI 库，减少依赖与打包体积。
class AppTheme {
  // 主色：朱砂红（南音琵琶漆色）
  static const seed = Color(0xFF9E3B2F);
  // 底色：宣纸
  static const paper = Color(0xFFFDF9F1);
  // 辅助色：靛青（用于"已分析"等状态）
  static const indigo = Color(0xFF2F4B5E);
  // 强调：铜金（谱字高亮）
  static const bronze = Color(0xFFB08A4A);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.light,
      surface: paper,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: paper,
      appBarTheme: const AppBarTheme(
        backgroundColor: paper,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: Color(0xFF2A241E),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        side: BorderSide(color: Colors.black.withValues(alpha: 0.08)),
        labelStyle: const TextStyle(fontSize: 12),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.1)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: Colors.black.withValues(alpha: 0.06),
        thickness: 1,
      ),
    );
  }
}
