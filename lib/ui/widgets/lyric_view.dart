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
        duration: Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final playerState = ref.watch(playerProvider);
    final style = ref.watch(lyricStyleProvider);
    final doc = playerState.lyrics;

    if (playerState.isLoadingLyrics) {
      return Center(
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
            SizedBox(height: 12),
            Text(
              '暂未寻得本地或旁挂词卷',
              style: TextStyle(fontSize: 16, color: AppTheme.inkSecondary),
            ),
            SizedBox(height: 16),
            FilledButton.tonalIcon(
              onPressed: () => ref
                  .read(playerProvider.notifier)
                  .reloadCurrentLyrics(forceOnline: true),
              icon: Icon(Icons.auto_awesome_rounded),
              label: Text('在线自动适配歌词'),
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

    return NotificationListener<UserScrollNotification>(
            onNotification: (notification) {
              _userDragging = true;
              _resumeAutoScrollTimer?.cancel();
              _resumeAutoScrollTimer = Timer(Duration(seconds: 3), () {
                if (mounted) _userDragging = false;
              });
              return false;
            },
            child: ShaderMask(
              shaderCallback: (rect) => LinearGradient(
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
                            duration: Duration(milliseconds: 240),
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
                            SizedBox(height: 4),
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
          );
  }
}
