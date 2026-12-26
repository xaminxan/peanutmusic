import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/lyric_model.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';

class LyricStyleSheet extends ConsumerWidget {
  const LyricStyleSheet({super.key});

  // 传统国风宣纸高亮色板
  static const List<int> _presetActiveColors = [
    0xFFA83B2B, // 朱砂红
    0xFF231D18, // 浓松烟墨
    0xFF395B55, // 松石黛青
    0xFF9C6D2E, // 古铜鎏金
    0xFF4A3C6E, // 紫檀靛蓝
    0xFF6B2D38, // 绛紫胭脂
  ];

  // 淡墨/茶灰未高亮色板
  static const List<int> _presetInactiveColors = [
    0x886B6054,
    0x66231D18,
    0x887B8B82,
    0x889C8360,
    0x554E463F,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = ref.watch(lyricStyleProvider);
    final notifier = ref.read(lyricStyleProvider.notifier);

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.xuanPaperSurface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: AppTheme.inkBorder)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.inkBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              SizedBox(height: 14),
              Row(
                children: [
                  Text(
                    '词卷墨色与字体',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                  Spacer(),
                  TextButton(
                    onPressed: notifier.reset,
                    child: Text('恢复古宣默认'),
                  ),
                ],
              ),
              SizedBox(height: 8),

              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('高亮色随封面意境自适应'),
                subtitle: Text('从当前专辑封面提取主色作为高亮墨色'),
                value: style.autoAdaptCoverColor,
                onChanged: (v) =>
                    notifier.update(style.copyWith(autoAdaptCoverColor: v)),
              ),

              if (!style.autoAdaptCoverColor) ...[
                SizedBox(height: 6),
                Text(
                  '高亮词句墨色',
                  style: TextStyle(color: AppTheme.inkSecondary),
                ),
                SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  children: _presetActiveColors.map((hex) {
                    final selected = style.activeColorValue == hex;
                    return GestureDetector(
                      onTap: () => notifier.update(
                        style.copyWith(activeColorValue: hex),
                      ),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: Color(hex),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected
                                ? AppTheme.antiqueGold
                                : AppTheme.inkBorder,
                            width: selected ? 3 : 1,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],

              SizedBox(height: 14),
              Text(
                '未唱词句淡墨色',
                style: TextStyle(color: AppTheme.inkSecondary),
              ),
              SizedBox(height: 8),
              Wrap(
                spacing: 12,
                children: _presetInactiveColors.map((hex) {
                  final selected = style.inactiveColorValue == hex;
                  return GestureDetector(
                    onTap: () => notifier.update(
                      style.copyWith(inactiveColorValue: hex),
                    ),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: Color(hex),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected
                              ? AppTheme.cinnabarRed
                              : AppTheme.inkBorder,
                          width: selected ? 3 : 1,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),

              SizedBox(height: 18),
              Text(
                '字体风格',
                style: TextStyle(color: AppTheme.inkSecondary),
              ),
              SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: LyricFontPreset.values.map((preset) {
                  final selected = style.fontPreset == preset;
                  return ChoiceChip(
                    label: Text(
                      preset.label,
                      style: TextStyle(fontFamily: preset.fontFamily),
                    ),
                    selected: selected,
                    onSelected: (_) =>
                        notifier.update(style.copyWith(fontPreset: preset)),
                  );
                }).toList(),
              ),

              SizedBox(height: 16),
              Row(
                children: [
                  Text(
                    '字号大小',
                    style: TextStyle(color: AppTheme.inkSecondary),
                  ),
                  Spacer(),
                  Text('${style.fontSize.toStringAsFixed(0)} px'),
                ],
              ),
              Slider(
                min: 14,
                max: 32,
                divisions: 18,
                value: style.fontSize,
                onChanged: (v) => notifier.update(style.copyWith(fontSize: v)),
              ),

              Row(
                children: [
                  Text(
                    '行间距',
                    style: TextStyle(color: AppTheme.inkSecondary),
                  ),
                  Spacer(),
                  Text('${style.lineSpacing.toStringAsFixed(0)} px'),
                ],
              ),
              Slider(
                min: 8,
                max: 34,
                divisions: 13,
                value: style.lineSpacing,
                onChanged: (v) =>
                    notifier.update(style.copyWith(lineSpacing: v)),
              ),

              SizedBox(height: 8),
              Text(
                '对齐与字重',
                style: TextStyle(color: AppTheme.inkSecondary),
              ),
              SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: SegmentedButton<LyricAlignPreset>(
                      segments: LyricAlignPreset.values
                          .map(
                            (a) => ButtonSegment(
                              value: a,
                              label: Text(a.label),
                            ),
                          )
                          .toList(),
                      selected: {style.alignPreset},
                      onSelectionChanged: (s) => notifier
                          .update(style.copyWith(alignPreset: s.first)),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    '高亮字重',
                    style: TextStyle(color: AppTheme.inkSecondary),
                  ),
                  Spacer(),
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: 0, label: Text('常规')),
                      ButtonSegment(value: 1, label: Text('中等')),
                      ButtonSegment(value: 2, label: Text('浓墨')),
                    ],
                    selected: {style.fontWeightIndex},
                    onSelectionChanged: (s) => notifier
                        .update(style.copyWith(fontWeightIndex: s.first)),
                  ),
                ],
              ),

              SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('显示双语翻译歌词'),
                value: style.showTranslation,
                onChanged: (v) =>
                    notifier.update(style.copyWith(showTranslation: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('当前高亮行自动放大'),
                value: style.autoScaleActiveLine,
                onChanged: (v) =>
                    notifier.update(style.copyWith(autoScaleActiveLine: v)),
              ),

              Divider(height: 24),
              Row(
                children: [
                  Text(
                    '歌词时间轴微调',
                    style: TextStyle(color: AppTheme.inkSecondary),
                  ),
                  Spacer(),
                  IconButton.outlined(
                    icon: Icon(Icons.remove, size: 18),
                    onPressed: () => notifier.update(
                      style.copyWith(offsetMs: style.offsetMs - 500),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      '${style.offsetMs >= 0 ? '+' : ''}${(style.offsetMs / 1000).toStringAsFixed(1)}s',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton.outlined(
                    icon: Icon(Icons.add, size: 18),
                    onPressed: () => notifier.update(
                      style.copyWith(offsetMs: style.offsetMs + 500),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
