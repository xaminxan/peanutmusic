import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 金水相生 · 墨海星河主题体系
/// 避火燥、补金水：深黛蓝 / 墨海蓝 / 藏青为主调（大海水 · 天河水意象），
/// 辅以月银与淡素金点缀（金生水旺），通透清旷、不沉闷压抑。
class AppTheme {
  // 属水：墨海蓝 / 深黛蓝 / 藏青层次（通透有呼吸感，不死黑）
  static const Color deepSeaBg = Color(0xFF0F1E31); // 墨海深黛底
  static const Color midnightSurface = Color(0xFF152840); // 藏青浮层
  static const Color indigoCard = Color(0xFF1B324E); // 星海通透卡片
  static const Color abyssDeep = Color(0xFF1A314C); // 上半屏天河夜空底

  // 属金：月银 / 淡素金 / 星雾线
  static const Color moonSilver = Color(0xFFECF3FA); // 月白主字（高可读）
  static const Color mistSilver = Color(0xFF9CB2C9); // 雾银次字
  static const Color starBorder = Color(0x33C8D8E8); // 月银细边线

  // 核心点缀（金生水旺：天河水蓝 + 淡素金 + 清岚水青）
  static const Color celestialBlue = Color(0xFF6AB8E0); // 天河水蓝主强调
  static const Color paleGold = Color(0xFFD6C197); // 淡素金（属金点缀）
  static const Color waterTeal = Color(0xFF5FA8A5); // 清岚水青

  // Backward-compatible semantic aliases (mapped seamlessly to 金水相生 palette)
  static const Color xuanPaperBg = deepSeaBg;
  static const Color xuanPaperSurface = midnightSurface;
  static const Color xuanPaperCard = indigoCard;
  static const Color xuanPaperDeep = abyssDeep;

  static const Color inkPrimary = moonSilver;
  static const Color inkSecondary = mistSilver;
  static const Color inkBorder = starBorder;

  static const Color cinnabarRed = celestialBlue;
  static const Color antiqueGold = paleGold;
  static const Color jadeTeal = waterTeal;

  static const Color bgDark = deepSeaBg;
  static const Color surfaceDark = midnightSurface;
  static const Color cardDark = indigoCard;
  static const Color accentBlue = celestialBlue;
  static const Color accentCyan = waterTeal;
  static const Color textPrimary = moonSilver;
  static const Color textSecondary = mistSilver;

  static ThemeData buildXuanPaperTheme({Color seedColor = celestialBlue}) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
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
          return IconThemeData(
            color: selected ? paleGold : mistSilver,
          );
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
        side: BorderSide(color: starBorder),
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
}
