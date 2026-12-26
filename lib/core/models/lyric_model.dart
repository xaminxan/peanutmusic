import 'package:flutter/material.dart';

class LyricLine {
  final Duration time;
  final String text;
  final String? translation;

  const LyricLine({
    required this.time,
    required this.text,
    this.translation,
  });

  LyricLine copyWith({
    Duration? time,
    String? text,
    String? translation,
  }) {
    return LyricLine(
      time: time ?? this.time,
      text: text ?? this.text,
      translation: translation ?? this.translation,
    );
  }
}

enum LyricSource {
  none,
  webdavSidecar,
  localCache,
  onlineScraped,
  aiEnhanced,
}

class LyricDocument {
  final List<LyricLine> lines;
  final LyricSource source;
  final bool isSynced;
  final int offsetMs;
  final String? rawLrc;

  const LyricDocument({
    this.lines = const [],
    this.source = LyricSource.none,
    this.isSynced = true,
    this.offsetMs = 0,
    this.rawLrc,
  });

  bool get isEmpty => lines.isEmpty;

  String get sourceLabel {
    switch (source) {
      case LyricSource.webdavSidecar:
        return 'WebDAV 旁挂词卷';
      case LyricSource.localCache:
        return '本地缓存词卷';
      case LyricSource.onlineScraped:
        return '在线自动适配';
      case LyricSource.aiEnhanced:
        return '灵枢 AI 译注';
      case LyricSource.none:
        return '暂无词卷';
    }
  }
}

enum LyricFontPreset {
  wenkai('霞鹜文楷', 'LXGWWenKai'),
  serif('古韵衬线', 'serif'),
  system('系统默认', null),
  monospace('碑刻等宽', 'monospace'),
  sansClean('现代无衬线', 'sans-serif-light');

  final String label;
  final String? fontFamily;
  const LyricFontPreset(this.label, this.fontFamily);
}

enum LyricAlignPreset {
  left('左对齐', TextAlign.left, CrossAxisAlignment.start),
  center('居中', TextAlign.center, CrossAxisAlignment.center),
  right('右对齐', TextAlign.right, CrossAxisAlignment.end);

  final String label;
  final TextAlign textAlign;
  final CrossAxisAlignment crossAxisAlignment;
  const LyricAlignPreset(this.label, this.textAlign, this.crossAxisAlignment);
}

class LyricStyleConfig {
  final double fontSize;
  final double translationScale;
  final int activeColorValue;
  final int inactiveColorValue;
  final int translationColorValue;
  final bool autoAdaptCoverColor;
  final LyricFontPreset fontPreset;
  final int fontWeightIndex; // 0: regular(400), 1: medium(600), 2: bold(700)
  final double lineHeight;
  final double lineSpacing;
  final LyricAlignPreset alignPreset;
  final bool showTranslation;
  final bool autoScaleActiveLine;
  final int offsetMs;

  const LyricStyleConfig({
    this.fontSize = 21.0,
    this.translationScale = 0.74,
    this.activeColorValue = 0xFFD6C197, // 淡素金
    this.inactiveColorValue = 0x889CB2C9, // 雾银蓝
    this.translationColorValue = 0xFF6AB8E0, // 天河水蓝
    this.autoAdaptCoverColor = false,
    this.fontPreset = LyricFontPreset.wenkai,
    this.fontWeightIndex = 2,
    this.lineHeight = 1.5,
    this.lineSpacing = 18.0,
    this.alignPreset = LyricAlignPreset.left,
    this.showTranslation = true,
    this.autoScaleActiveLine = true,
    this.offsetMs = 0,
  });

  Color get activeColor => Color(activeColorValue);
  Color get inactiveColor => Color(inactiveColorValue);
  Color get translationColor => Color(translationColorValue);

  FontWeight get activeFontWeight {
    switch (fontWeightIndex) {
      case 0:
        return FontWeight.w400;
      case 1:
        return FontWeight.w600;
      default:
        return FontWeight.w700;
    }
  }

  LyricStyleConfig copyWith({
    double? fontSize,
    double? translationScale,
    int? activeColorValue,
    int? inactiveColorValue,
    int? translationColorValue,
    bool? autoAdaptCoverColor,
    LyricFontPreset? fontPreset,
    int? fontWeightIndex,
    double? lineHeight,
    double? lineSpacing,
    LyricAlignPreset? alignPreset,
    bool? showTranslation,
    bool? autoScaleActiveLine,
    int? offsetMs,
  }) {
    return LyricStyleConfig(
      fontSize: fontSize ?? this.fontSize,
      translationScale: translationScale ?? this.translationScale,
      activeColorValue: activeColorValue ?? this.activeColorValue,
      inactiveColorValue: inactiveColorValue ?? this.inactiveColorValue,
      translationColorValue:
          translationColorValue ?? this.translationColorValue,
      autoAdaptCoverColor: autoAdaptCoverColor ?? this.autoAdaptCoverColor,
      fontPreset: fontPreset ?? this.fontPreset,
      fontWeightIndex: fontWeightIndex ?? this.fontWeightIndex,
      lineHeight: lineHeight ?? this.lineHeight,
      lineSpacing: lineSpacing ?? this.lineSpacing,
      alignPreset: alignPreset ?? this.alignPreset,
      showTranslation: showTranslation ?? this.showTranslation,
      autoScaleActiveLine: autoScaleActiveLine ?? this.autoScaleActiveLine,
      offsetMs: offsetMs ?? this.offsetMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'fontSize': fontSize,
        'translationScale': translationScale,
        'activeColorValue': activeColorValue,
        'inactiveColorValue': inactiveColorValue,
        'translationColorValue': translationColorValue,
        'autoAdaptCoverColor': autoAdaptCoverColor,
        'fontPreset': fontPreset.name,
        'fontWeightIndex': fontWeightIndex,
        'lineHeight': lineHeight,
        'lineSpacing': lineSpacing,
        'alignPreset': alignPreset.name,
        'showTranslation': showTranslation,
        'autoScaleActiveLine': autoScaleActiveLine,
        'offsetMs': offsetMs,
      };

  factory LyricStyleConfig.fromJson(Map<String, dynamic> json) {
    final fontName = json['fontPreset'] as String?;
    final alignName = json['alignPreset'] as String?;
    return LyricStyleConfig(
      fontSize: (json['fontSize'] as num?)?.toDouble() ?? 21.0,
      translationScale: (json['translationScale'] as num?)?.toDouble() ?? 0.74,
      activeColorValue: json['activeColorValue'] as int? ?? 0xFFD6C197,
      inactiveColorValue: json['inactiveColorValue'] as int? ?? 0x889CB2C9,
      translationColorValue:
          json['translationColorValue'] as int? ?? 0xFF6AB8E0,
      autoAdaptCoverColor: json['autoAdaptCoverColor'] as bool? ?? false,
      fontPreset: LyricFontPreset.values.firstWhere(
        (e) => e.name == fontName,
        orElse: () => LyricFontPreset.wenkai,
      ),
      fontWeightIndex: json['fontWeightIndex'] as int? ?? 2,
      lineHeight: (json['lineHeight'] as num?)?.toDouble() ?? 1.5,
      lineSpacing: (json['lineSpacing'] as num?)?.toDouble() ?? 18.0,
      alignPreset: LyricAlignPreset.values.firstWhere(
        (e) => e.name == alignName,
        orElse: () => LyricAlignPreset.left,
      ),
      showTranslation: json['showTranslation'] as bool? ?? true,
      autoScaleActiveLine: json['autoScaleActiveLine'] as bool? ?? true,
      offsetMs: json['offsetMs'] as int? ?? 0,
    );
  }
}
