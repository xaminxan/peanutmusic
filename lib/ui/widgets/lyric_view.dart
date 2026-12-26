import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';
import '../../services/lyric_service.dart';

class LyricView extends ConsumerStatefulWidget {
  final VoidCallback? onOpenStyleSettings;

  const LyricView({
    super.key,
    this.onOpenStyleSettings,
  });

  @override
  ConsumerState<LyricView> createState() => _LyricViewState();
}

class _LyricViewState extends ConsumerState<LyricView> {
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _lineKeys = {};
  int _lastActiveIndex = -1;
  bool _userDragging = false;
  bool _translating = false;
  Timer? _resumeAutoScrollTimer;

  @override
  void dispose() {
    _resumeAutoScrollTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToLine(int index) {
    if (_userDragging) return;
    final key = _lineKeys[index];
    final ctx = key?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.38,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _triggerAiTranslate() async {
    if (_translating) return;
    setState(() => _translating = true);
    try {
      final msg =
          await ref.read(playerProvider.notifier).aiTranslateCurrentLyrics();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _translating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final playerState = ref.watch(playerProvider);
    final style = ref.watch(lyricStyleProvider);
    final aiConfig = ref.watch(aiConfigProvider);
    final doc = playerState.lyrics;

    if (playerState.isLoadingLyrics) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(strokeWidth: 2.2),
            SizedBox(height: 12),
            Text(
              '正在寻卷适配词律...',
              style: TextStyle(color: AppTheme.inkSecondary),
            ),
          ],
        ),
      );
    }

    if (doc.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.lyrics_outlined,
              size: 46,
              color: AppTheme.inkSecondary.withValues(alpha: 0.55),
            ),
            const SizedBox(height: 12),
            const Text(
              '暂未寻得本地或旁挂词卷',
              style: TextStyle(fontSize: 16, color: AppTheme.inkSecondary),
            ),
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              onPressed: () => ref
                  .read(playerProvider.notifier)
                  .reloadCurrentLyrics(forceOnline: true),
              icon: const Icon(Icons.auto_awesome_rounded),
              label: const Text('在线自动适配歌词'),
            ),
          ],
        ),
      );
    }

    final activeIndex = LyricService.findActiveIndex(
      doc,
      playerState.position,
      style.offsetMs,
    );

    if (activeIndex != _lastActiveIndex) {
      _lastActiveIndex = activeIndex;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToLine(activeIndex);
      });
    }

    final effectiveActiveColor = style.autoAdaptCoverColor
        ? playerState.coverAccentColor
        : style.activeColor;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          child: Row(
            children: [
              Flexible(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.xuanPaperCard,
                    border: Border.all(color: AppTheme.inkBorder),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    doc.sourceLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.inkSecondary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              if (aiConfig.isReady)
                TextButton.icon(
                  onPressed: _translating ? null : _triggerAiTranslate,
                  icon: _translating
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.translate_rounded, size: 16),
                  label: const Text('AI 译注'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.jadeTeal,
                  ),
                ),
              TextButton.icon(
                onPressed: widget.onOpenStyleSettings,
                icon: const Icon(Icons.palette_outlined, size: 17),
                label: const Text('墨色与字体'),
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.inkPrimary,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: NotificationListener<UserScrollNotification>(
            onNotification: (notification) {
              _userDragging = true;
              _resumeAutoScrollTimer?.cancel();
              _resumeAutoScrollTimer = Timer(const Duration(seconds: 3), () {
                if (mounted) _userDragging = false;
              });
              return false;
            },
            child: ShaderMask(
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.black,
                  Colors.black,
                  Colors.transparent,
                ],
                stops: [0.0, 0.09, 0.88, 1.0],
              ).createShader(rect),
              blendMode: BlendMode.dstIn,
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(24, 90, 24, 140),
                itemCount: doc.lines.length,
                itemBuilder: (context, index) {
                  final line = doc.lines[index];
                  final isActive = index == activeIndex;
                  final lineKey = _lineKeys.putIfAbsent(index, GlobalKey.new);

                  final baseSize = style.fontSize;
                  final displaySize = (isActive && style.autoScaleActiveLine)
                      ? baseSize * 1.12
                      : baseSize;

                  return GestureDetector(
                    key: lineKey,
                    onTap: doc.isSynced
                        ? () => ref.read(playerProvider.notifier).seek(line.time)
                        : null,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: style.lineSpacing / 2,
                      ),
                      child: Column(
                        crossAxisAlignment:
                            style.alignPreset.crossAxisAlignment,
                        children: [
                          AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 240),
                            curve: Curves.easeOut,
                            style: TextStyle(
                              fontFamily: style.fontPreset.fontFamily,
                              fontSize: displaySize,
                              height: style.lineHeight,
                              fontWeight: isActive
                                  ? style.activeFontWeight
                                  : FontWeight.w400,
                              color: isActive
                                  ? effectiveActiveColor
                                  : style.inactiveColor,
                            ),
                            child: Text(
                              line.text,
                              textAlign: style.alignPreset.textAlign,
                            ),
                          ),
                          if (style.showTranslation &&
                              line.translation != null &&
                              line.translation!.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              line.translation!,
                              textAlign: style.alignPreset.textAlign,
                              style: TextStyle(
                                fontFamily: style.fontPreset.fontFamily,
                                fontSize: baseSize * style.translationScale,
                                height: style.lineHeight,
                                color: isActive
                                    ? style.translationColor
                                    : style.translationColor
                                        .withValues(alpha: 0.58),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}
