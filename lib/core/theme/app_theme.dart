import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum AppThemeMode {
  jinShui('金水相生 · 墨海星河'),
  xuanPaper('仿宣纸 · 古韵雅集');

  final String label;
  const AppThemeMode(this.label);
}

/// 动态双主题体系：支持「金水相生 · 墨海星河」与「仿宣纸 · 古韵雅集」实时切换
class AppTheme {
  static AppThemeMode currentMode = AppThemeMode.jinShui;

  static bool get isJinShui => currentMode == AppThemeMode.jinShui;

  // ── 金水相生 · 墨海星河固定色 ────────────────────────────────────────────────
  static const Color deepSeaBg = Color(0xFF0F1E31);
  static const Color midnightSurface = Color(0xFF152840);
  static const Color indigoCard = Color(0xFF1B324E);
  static const Color abyssDeep = Color(0xFF1A314C);
  static const Color moonSilver = Color(0xFFECF3FA);
  static const Color mistSilver = Color(0xFF9CB2C9);
  static const Color starBorder = Color(0x33C8D8E8);
  static const Color celestialBlue = Color(0xFF6AB8E0);
  static const Color paleGold = Color(0xFFD6C197);
  static const Color waterTeal = Color(0xFF5FA8A5);

  // ── 仿宣纸 · 古韵雅集固定色 ─────────────────────────────────────────────────
  static const Color paperBg = Color(0xFFF3ECE0);
  static const Color paperSurface = Color(0xFFFAF5EB);
  static const Color paperCard = Color(0xFFFDF9F1);
  static const Color paperDeep = Color(0xFFE7DEC9);
  static const Color paperInkPrimary = Color(0xFF231D18);
  static const Color paperInkSecondary = Color(0xFF6B6054);
  static const Color paperInkBorder = Color(0x22231D18);
  static const Color paperCinnabar = Color(0xFFA83B2B);
  static const Color paperGold = Color(0xFFB38846);
  static const Color paperJade = Color(0xFF395B55);

  // ── 响应式主题语义色（随 currentMode 自动切换）──────────────────────────────────
  static Color get xuanPaperBg => isJinShui ? deepSeaBg : paperBg;
  static Color get xuanPaperSurface => isJinShui ? midnightSurface : paperSurface;
  static Color get xuanPaperCard => isJinShui ? indigoCard : paperCard;
  static Color get xuanPaperDeep => isJinShui ? abyssDeep : paperDeep;

  static Color get inkPrimary => isJinShui ? moonSilver : paperInkPrimary;
  static Color get inkSecondary => isJinShui ? mistSilver : paperInkSecondary;
  static Color get inkBorder => isJinShui ? starBorder : paperInkBorder;

  static Color get cinnabarRed => isJinShui ? celestialBlue : paperCinnabar;
  static Color get antiqueGold => isJinShui ? paleGold : paperGold;
  static Color get jadeTeal => isJinShui ? waterTeal : paperJade;

  static Color get bgDark => xuanPaperBg;
  static Color get surfaceDark => xuanPaperSurface;
  static Color get cardDark => xuanPaperCard;
  static Color get accentBlue => cinnabarRed;
  static Color get accentCyan => jadeTeal;
  static Color get textPrimary => inkPrimary;
  static Color get textSecondary => inkSecondary;

  static void applySystemUi(AppThemeMode mode) {
    currentMode = mode;
    final dark = mode == AppThemeMode.jinShui;
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: dark ? midnightSurface : paperSurface,
        systemNavigationBarIconBrightness:
            dark ? Brightness.light : Brightness.dark,
      ),
    );
  }

  static ThemeData buildTheme(AppThemeMode mode) {
    currentMode = mode;
    return mode == AppThemeMode.jinShui
        ? _buildJinShuiTheme()
        : _buildPaperTheme();
  }

  static ThemeData buildXuanPaperTheme({Color? seedColor}) =>
      buildTheme(currentMode);

  static ThemeData _buildJinShuiTheme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: celestialBlue,
      brightness: Brightness.dark,
      surface: midnightSurface,
      primary: celestialBlue,
      secondary: waterTeal,
      tertiary: paleGold,
    ).copyWith(
      surface: midnightSurface,
      onSurface: moonSilver,
      primary: celestialBlue,
      onPrimary: const Color(0xFF0A1626),
      secondary: waterTeal,
      onSecondary: const Color(0xFF0A1626),
      tertiary: paleGold,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent,
      fontFamily: 'LXGWWenKai',
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: moonSilver,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
        titleTextStyle: TextStyle(
          fontFamily: 'LXGWWenKai',
          color: moonSilver,
          fontSize: 21,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: indigoCard.withValues(alpha: 0.78),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: paleGold.withValues(alpha: 0.22),
            width: 0.9,
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: starBorder,
        thickness: 0.7,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: midnightSurface.withValues(alpha: 0.96),
        surfaceTintColor: Colors.transparent,
        indicatorColor: celestialBlue.withValues(alpha: 0.2),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(color: selected ? paleGold : mistSilver);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: 'LXGWWenKai',
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
            color: selected ? paleGold : mistSilver,
          );
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: indigoCard.withValues(alpha: 0.8),
        selectedColor: celestialBlue.withValues(alpha: 0.25),
        side: const BorderSide(color: starBorder),
        labelStyle: const TextStyle(
          fontFamily: 'LXGWWenKai',
          color: moonSilver,
          fontSize: 13,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: celestialBlue,
          foregroundColor: const Color(0xFF0A1626),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontFamily: 'LXGWWenKai',
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: moonSilver,
          side: BorderSide(color: paleGold.withValues(alpha: 0.45)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontFamily: 'LXGWWenKai',
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: deepSeaBg.withValues(alpha: 0.55),
        labelStyle: const TextStyle(color: mistSilver),
        hintStyle: TextStyle(color: mistSilver.withValues(alpha: 0.65)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: starBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: starBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: paleGold, width: 1.3),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: const Color(0xFF213C5E),
        contentTextStyle: const TextStyle(
          fontFamily: 'LXGWWenKai',
          color: moonSilver,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: paleGold.withValues(alpha: 0.35)),
        ),
      ),
    );
  }

  static ThemeData _buildPaperTheme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: paperCinnabar,
      brightness: Brightness.light,
      surface: paperSurface,
      primary: paperCinnabar,
      secondary: paperJade,
      tertiary: paperGold,
    ).copyWith(
      surface: paperSurface,
      onSurface: paperInkPrimary,
      primary: paperCinnabar,
      onPrimary: const Color(0xFFFFFBF4),
      secondary: paperJade,
      onSecondary: const Color(0xFFFFFBF4),
      tertiary: paperGold,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent,
      fontFamily: 'LXGWWenKai',
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: paperInkPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
        ),
        titleTextStyle: TextStyle(
          fontFamily: 'LXGWWenKai',
          color: paperInkPrimary,
          fontSize: 21,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: paperCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: paperInkBorder, width: 1),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: paperInkBorder,
        thickness: 0.8,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: paperSurface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: paperCinnabar.withValues(alpha: 0.14),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? paperCinnabar : paperInkSecondary,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: 'LXGWWenKai',
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
            color: selected ? paperCinnabar : paperInkSecondary,
          );
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: paperCard,
        selectedColor: paperCinnabar.withValues(alpha: 0.15),
        side: const BorderSide(color: paperInkBorder),
        labelStyle: const TextStyle(
          fontFamily: 'LXGWWenKai',
          color: paperInkPrimary,
          fontSize: 13,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: paperCinnabar,
          foregroundColor: const Color(0xFFFFFBF4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontFamily: 'LXGWWenKai',
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: paperInkPrimary,
          side: const BorderSide(color: Color(0x44231D18)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontFamily: 'LXGWWenKai',
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: paperBg.withValues(alpha: 0.65),
        labelStyle: const TextStyle(color: paperInkSecondary),
        hintStyle: TextStyle(color: paperInkSecondary.withValues(alpha: 0.65)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: paperInkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: paperInkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: paperCinnabar, width: 1.4),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: paperInkPrimary,
        contentTextStyle: const TextStyle(
          fontFamily: 'LXGWWenKai',
          color: paperCard,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
