import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 仿宣纸 · 玄学雅韵主题体系
class AppTheme {
  // 宣纸底色与层次
  static const Color xuanPaperBg = Color(0xFFF3ECE0); // 温润古宣纸底
  static const Color xuanPaperSurface = Color(0xFFFAF5EB); // 素绢浮层
  static const Color xuanPaperCard = Color(0xFFFDF9F1); // 宣纸卡片
  static const Color xuanPaperDeep = Color(0xFFE7DEC9); // 略深古纸底

  // 松烟墨文字色
  static const Color inkPrimary = Color(0xFF231D18); // 浓松烟墨
  static const Color inkSecondary = Color(0xFF6B6054); // 淡茶墨
  static const Color inkBorder = Color(0x22231D18); // 细墨线

  // 玄学点缀色
  static const Color cinnabarRed = Color(0xFFA83B2B); // 朱砂印章红
  static const Color antiqueGold = Color(0xFFB38846); // 古铜鎏金
  static const Color jadeTeal = Color(0xFF395B55); // 松石黛青

  // Backward-compatible aliases for clean component usage
  static const Color bgDark = xuanPaperBg;
  static const Color surfaceDark = xuanPaperSurface;
  static const Color cardDark = xuanPaperCard;
  static const Color accentBlue = cinnabarRed;
  static const Color accentCyan = jadeTeal;
  static const Color textPrimary = inkPrimary;
  static const Color textSecondary = inkSecondary;

  static ThemeData buildXuanPaperTheme({Color seedColor = cinnabarRed}) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.light,
      surface: xuanPaperSurface,
      primary: cinnabarRed,
      secondary: jadeTeal,
      tertiary: antiqueGold,
    ).copyWith(
      surface: xuanPaperSurface,
      onSurface: inkPrimary,
      primary: cinnabarRed,
      onPrimary: const Color(0xFFFFFBF4),
      secondary: jadeTeal,
      onSecondary: const Color(0xFFFFFBF4),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: xuanPaperBg,
      fontFamily: 'serif',
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: inkPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
        ),
        titleTextStyle: TextStyle(
          fontFamily: 'serif',
          color: inkPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: xuanPaperCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: inkBorder, width: 1),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: inkBorder,
        thickness: 0.8,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: xuanPaperSurface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: cinnabarRed.withValues(alpha: 0.14),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? cinnabarRed : inkSecondary,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: 'serif',
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
            color: selected ? cinnabarRed : inkSecondary,
          );
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: xuanPaperCard,
        selectedColor: cinnabarRed.withValues(alpha: 0.15),
        side: const BorderSide(color: inkBorder),
        labelStyle: const TextStyle(
          fontFamily: 'serif',
          color: inkPrimary,
          fontSize: 13,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: cinnabarRed,
          foregroundColor: const Color(0xFFFFFBF4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontFamily: 'serif',
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: inkPrimary,
          side: const BorderSide(color: Color(0x44231D18)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontFamily: 'serif',
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: xuanPaperBg.withValues(alpha: 0.65),
        labelStyle: const TextStyle(color: inkSecondary),
        hintStyle: TextStyle(color: inkSecondary.withValues(alpha: 0.65)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: inkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: inkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: cinnabarRed, width: 1.4),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: inkPrimary,
        contentTextStyle: const TextStyle(
          fontFamily: 'serif',
          color: xuanPaperCard,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
