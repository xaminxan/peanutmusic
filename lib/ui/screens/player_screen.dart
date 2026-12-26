import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/track.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';
import '../../services/audio_player_service.dart';
import '../../services/lyric_service.dart';
import '../widgets/cover_art.dart';
import '../widgets/lyric_style_sheet.dart';
import '../widgets/lyric_view.dart';

class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key});

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  bool _showLyrics = false;
  bool _scrapingCurrent = false;
  bool _divining = false;
  bool _findingSimilar = false;

  void _openSoundSettingsSheet() {
    const speeds = [0.75, 1.0, 1.25, 1.5, 2.0];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.xuanPaperSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Consumer(
        builder: (ctx, sheetRef, _) {
          final currentSpeed = sheetRef.watch(playerProvider).playbackSpeed;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.equalizer_rounded, color: AppTheme.cinnabarRed),
                      SizedBox(width: 8),
                      Text(
                        '音效与播放倍速',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    '播放倍速',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppTheme.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: speeds
                        .map(
                          (s) => ChoiceChip(
                            label: Text('${s}x'),
                            selected: (currentSpeed - s).abs() < 0.01,
                            onSelected: (_) => sheetRef
                                .read(playerProvider.notifier)
                                .setPlaybackSpeed(s),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        final ok = await ref
                            .read(playerProvider.notifier)
                            .openSystemEqualizer();
                        if (!ok && mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('当前设备未提供系统内置均衡器面板'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.graphic_eq_rounded),
                      label: const Text('打开 Android 系统均衡器 (EQ / 杜比音效)'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openSleepTimerSheet() {
    final playerState = ref.read(playerProvider);
    final options = <(String, Duration?, bool)>[
      ('关闭定时', null, false),
      ('播完当前曲停止', null, true),
      ('15 分钟后停止', const Duration(minutes: 15), false),
      ('30 分钟后停止', const Duration(minutes: 30), false),
      ('45 分钟后停止', const Duration(minutes: 45), false),
      ('60 分钟后停止', const Duration(minutes: 60), false),
    ];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.xuanPaperSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.bedtime_rounded,
                    color: AppTheme.cinnabarRed,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    playerState.sleepTimerRemaining != null
                        ? '定时关闭（剩余 ${(playerState.sleepTimerRemaining!.inSeconds / 60).ceil()} 分钟）'
                        : playerState.stopAfterCurrentTrack
                            ? '定时关闭（播完当前曲停止）'
                            : '定时关闭',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            ...options.map(
              (opt) => ListTile(
                title: Text(opt.$1),
                onTap: () {
                  Navigator.pop(ctx);
                  ref.read(playerProvider.notifier).setSleepTimer(
                        opt.$2,
                        afterCurrentTrack: opt.$3,
                      );
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('已设置：${opt.$1}')),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openStyleSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const LyricStyleSheet(),
    );
  }

  Future<void> _scrapeCurrent(Track track) async {
    if (_scrapingCurrent) return;
    setState(() => _scrapingCurrent = true);
    try {
      final res =
          await ref.read(libraryProvider.notifier).scrapeSingleTrack(track);
      ref
          .read(playerProvider.notifier)
          .updateCurrentTrackMetadata(res.updatedTrack);
      await ref.read(playerProvider.notifier).reloadCurrentLyrics();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res.summary)),
        );
      }
    } finally {
      if (mounted) setState(() => _scrapingCurrent = false);
    }
  }

  Future<void> _openSimilarTracks(Track track) async {
    if (_findingSimilar) return;
    final aiConfig = ref.read(aiConfigProvider);
    if (!aiConfig.isReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先在「设置 → 灵枢 AI」中启用并填写 API Key')),
      );
      return;
    }
    final libraryTracks = ref.read(libraryProvider).tracks;
    setState(() => _findingSimilar = true);
    try {
      final curated = await ref
          .read(aiSkillServiceProvider)
          .recommendSimilarTracksSkill(aiConfig, track, libraryTracks);
      if (!mounted) return;
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppTheme.xuanPaperSurface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        builder: (ctx) => SafeArea(
          child: SizedBox(
            height: 460,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 14, 8),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.spatial_audio_off_rounded,
                        color: AppTheme.cinnabarRed,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          curated.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      FilledButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          ref
                              .read(playerProvider.notifier)
                              .playQueue(curated.tracks, 0);
                        },
                        child: const Text('立即连播'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                  child: Text(
                    curated.intro,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.inkSecondary,
                    ),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.builder(
                    itemCount: curated.tracks.length,
                    itemBuilder: (_, i) {
                      final item = curated.tracks[i];
                      return ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          radius: 14,
                          backgroundColor:
                              AppTheme.cinnabarRed.withValues(alpha: 0.12),
                          child: Text(
                            '${i + 1}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.cinnabarRed,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        title: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${item.artist} · ${item.album}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () {
                          Navigator.pop(ctx);
                          ref
                              .read(playerProvider.notifier)
                              .playQueue(curated.tracks, i);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('同韵续播失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _findingSimilar = false);
    }
  }

  Future<void> _openAiDivination(Track track) async {
    if (_divining) return;
    final aiConfig = ref.read(aiConfigProvider);
    if (!aiConfig.isReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先在「设置 → 灵枢 AI」中启用并填写 API Key')),
      );
      return;
    }
    setState(() => _divining = true);
    try {
      final text = await ref
          .read(aiSkillServiceProvider)
          .divineTrackAppreciationSkill(aiConfig, track);
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppTheme.xuanPaperCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppTheme.antiqueGold, width: 1.2),
          ),
          title: Row(
            children: [
              const Icon(Icons.auto_awesome, color: AppTheme.cinnabarRed),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '灵枢赏析 · ${track.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.inkPrimary,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            text,
            style: const TextStyle(
              fontSize: 15,
              height: 1.75,
              color: AppTheme.inkPrimary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('收卷'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('灵枢赏析失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _divining = false);
    }
  }

  void _showQueueSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.xuanPaperSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Consumer(
        builder: (ctx, sheetRef, _) {
          final playerState = sheetRef.watch(playerProvider);
          return SafeArea(
            child: SizedBox(
              height: 460,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 16, 10),
                    child: Row(
                      children: [
                        Text(
                          '当前曲单 (${playerState.queue.length})',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.inkPrimary,
                          ),
                        ),
                        const Spacer(),
                        const Text(
                          '长按拖拽排序',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ReorderableListView.builder(
                      itemCount: playerState.queue.length,
                      onReorderItem: (oldIndex, newIndex) {
                        sheetRef
                            .read(playerProvider.notifier)
                            .reorderQueue(oldIndex, newIndex);
                      },
                      itemBuilder: (_, i) {
                        final item = playerState.queue[i];
                        final active = i == playerState.currentIndex;
                        return ListTile(
                          key: ValueKey('${item.id}_$i'),
                          dense: true,
                          leading: Icon(
                            active
                                ? Icons.equalizer_rounded
                                : Icons.drag_handle_rounded,
                            color: active
                                ? AppTheme.cinnabarRed
                                : AppTheme.inkSecondary,
                          ),
                          title: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: active
                                  ? AppTheme.cinnabarRed
                                  : AppTheme.inkPrimary,
                              fontWeight:
                                  active ? FontWeight.w700 : FontWeight.normal,
                            ),
                          ),
                          subtitle: Text(
                            item.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: IconButton(
                            tooltip: '从队列移除',
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () => sheetRef
                                .read(playerProvider.notifier)
                                .removeFromQueue(i),
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            sheetRef
                                .read(playerProvider.notifier)
                                .playQueue(playerState.queue, i);
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _formatDuration(Duration d) {
    final totalSec = d.inSeconds;
    final min = totalSec ~/ 60;
    final sec = totalSec % 60;
    return '${min.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final playerState = ref.watch(playerProvider);
    final config = ref.watch(webDavConfigProvider);
    final style = ref.watch(lyricStyleProvider);
    final track = playerState.currentTrack;

    if (track == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('当前暂无奏乐')),
      );
    }

    final accent = style.autoAdaptCoverColor
        ? playerState.coverAccentColor
        : AppTheme.cinnabarRed;
    final maxMs = playerState.duration.inMilliseconds.toDouble();
    final curMs = playerState.position.inMilliseconds
        .toDouble()
        .clamp(0.0, maxMs > 0 ? maxMs : 1.0);

    final activeLyricIdx = LyricService.findActiveIndex(
      playerState.lyrics,
      playerState.position,
      style.offsetMs,
    );
    final previewLine = playerState.lyrics.lines.isNotEmpty
        ? playerState.lyrics.lines[activeLyricIdx]
        : null;

    return Scaffold(
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 600),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(AppTheme.xuanPaperDeep, accent, 0.12)!,
              AppTheme.xuanPaperBg,
              AppTheme.xuanPaperSurface,
            ],
            stops: const [0.0, 0.48, 1.0],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Top bar
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.keyboard_arrow_down_rounded,
                          size: 32),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _modeChip('听曲', !_showLyrics,
                              () => setState(() => _showLyrics = false)),
                          const SizedBox(width: 10),
                          _modeChip('词卷', _showLyrics,
                              () => setState(() => _showLyrics = true)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: '灵枢同韵续播',
                      icon: _findingSimilar
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(
                              Icons.spatial_audio_off_rounded,
                              color: AppTheme.cinnabarRed,
                            ),
                      onPressed: () => _openSimilarTracks(track),
                    ),
                    IconButton(
                      tooltip: '灵枢玄学赏析',
                      icon: _divining
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(
                              Icons.auto_awesome_rounded,
                              color: AppTheme.antiqueGold,
                            ),
                      onPressed: () => _openAiDivination(track),
                    ),
                    IconButton(
                      tooltip: '音效与倍速',
                      icon: Icon(
                        Icons.equalizer_rounded,
                        color: (playerState.playbackSpeed - 1.0).abs() > 0.01
                            ? AppTheme.cinnabarRed
                            : null,
                      ),
                      onPressed: _openSoundSettingsSheet,
                    ),
                    IconButton(
                      tooltip: '定时关闭',
                      icon: Icon(
                        (playerState.sleepTimerRemaining != null ||
                                playerState.stopAfterCurrentTrack)
                            ? Icons.bedtime_rounded
                            : Icons.bedtime_outlined,
                        color: (playerState.sleepTimerRemaining != null ||
                                playerState.stopAfterCurrentTrack)
                            ? AppTheme.cinnabarRed
                            : null,
                      ),
                      onPressed: _openSleepTimerSheet,
                    ),
                    IconButton(
                      tooltip: '词卷墨色与字体',
                      icon: const Icon(Icons.text_format_rounded),
                      onPressed: _openStyleSheet,
                    ),
                  ],
                ),
              ),

              // Main content
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  child: _showLyrics
                      ? LyricView(
                          key: const ValueKey('lyric_view'),
                          onOpenStyleSettings: _openStyleSheet,
                        )
                      : GestureDetector(
                          key: const ValueKey('cover_view'),
                          onTap: () => setState(() => _showLyrics = true),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 28),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: AppTheme.xuanPaperCard,
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(
                                      color: AppTheme.antiqueGold
                                          .withValues(alpha: 0.55),
                                      width: 1.4,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppTheme.inkPrimary
                                            .withValues(alpha: 0.12),
                                        blurRadius: 28,
                                        offset: const Offset(0, 14),
                                      ),
                                    ],
                                  ),
                                  child: CoverArt(
                                    track: track,
                                    config: config,
                                    size: 264,
                                    borderRadius: 18,
                                  ),
                                ),
                                const SizedBox(height: 26),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            track.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 22,
                                              fontWeight: FontWeight.w700,
                                              color: AppTheme.inkPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            '${track.artist} · ${track.album}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              color: AppTheme.inkSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: '刮削当前曲目',
                                      icon: _scrapingCurrent
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.auto_fix_high_rounded,
                                              color: AppTheme.jadeTeal,
                                            ),
                                      onPressed: () => _scrapeCurrent(track),
                                    ),
                                    IconButton(
                                      icon: Icon(
                                        track.isFavorite
                                            ? Icons.favorite_rounded
                                            : Icons.favorite_border_rounded,
                                        color: track.isFavorite
                                            ? AppTheme.cinnabarRed
                                            : AppTheme.inkSecondary,
                                      ),
                                      onPressed: () {
                                        ref
                                            .read(libraryProvider.notifier)
                                            .toggleFavorite(track);
                                        ref
                                            .read(playerProvider.notifier)
                                            .updateCurrentTrackMetadata(
                                              track.copyWith(
                                                isFavorite: !track.isFavorite,
                                              ),
                                            );
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 11,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.xuanPaperCard,
                                    borderRadius: BorderRadius.circular(14),
                                    border:
                                        Border.all(color: AppTheme.inkBorder),
                                  ),
                                  child: Column(
                                    children: [
                                      Text(
                                        previewLine?.text ??
                                            '轻触展卷观词 · 自动适配歌词',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontFamily:
                                              style.fontPreset.fontFamily,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: style.autoAdaptCoverColor
                                              ? playerState.coverAccentColor
                                              : style.activeColor,
                                        ),
                                      ),
                                      if (style.showTranslation &&
                                          previewLine?.translation != null) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          previewLine!.translation!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: style.translationColor,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
              ),

              // Playback controls
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 6, 22, 18),
                child: Column(
                  children: [
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3.5,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        activeTrackColor: AppTheme.cinnabarRed,
                        thumbColor: AppTheme.cinnabarRed,
                        inactiveTrackColor: AppTheme.inkBorder,
                      ),
                      child: Slider(
                        min: 0,
                        max: maxMs > 0 ? maxMs : 1.0,
                        value: curMs,
                        onChanged: (v) {
                          ref
                              .read(playerProvider.notifier)
                              .seek(Duration(milliseconds: v.round()));
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Row(
                        children: [
                          Text(
                            _formatDuration(playerState.position),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.inkSecondary,
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(6),
                              color: track.isLossless
                                  ? AppTheme.antiqueGold.withValues(alpha: 0.16)
                                  : AppTheme.xuanPaperDeep,
                              border: Border.all(
                                color: track.isLossless
                                    ? AppTheme.antiqueGold
                                    : AppTheme.inkBorder,
                              ),
                            ),
                            child: Text(
                              track.isDownloaded
                                  ? '${track.format} · 离线'
                                  : '${track.format} · WebDAV',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: track.isLossless
                                    ? const Color(0xFF8B6224)
                                    : AppTheme.inkSecondary,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            _formatDuration(playerState.duration),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          color: AppTheme.inkPrimary,
                          icon: Icon(_repeatIcon(playerState.repeatMode)),
                          onPressed: () => ref
                              .read(playerProvider.notifier)
                              .cycleRepeatMode(),
                        ),
                        IconButton(
                          color: AppTheme.inkPrimary,
                          iconSize: 36,
                          icon: const Icon(Icons.skip_previous_rounded),
                          onPressed: () =>
                              ref.read(playerProvider.notifier).previous(),
                        ),
                        Container(
                          width: 66,
                          height: 66,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppTheme.cinnabarRed,
                            boxShadow: [
                              BoxShadow(
                                color: AppTheme.cinnabarRed
                                    .withValues(alpha: 0.35),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: IconButton(
                            iconSize: 36,
                            color: const Color(0xFFFFFBF4),
                            icon: playerState.isBuffering
                                ? const SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Color(0xFFFFFBF4),
                                    ),
                                  )
                                : Icon(
                                    playerState.isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                  ),
                            onPressed: () => ref
                                .read(playerProvider.notifier)
                                .togglePlayPause(),
                          ),
                        ),
                        IconButton(
                          color: AppTheme.inkPrimary,
                          iconSize: 36,
                          icon: const Icon(Icons.skip_next_rounded),
                          onPressed: () =>
                              ref.read(playerProvider.notifier).next(),
                        ),
                        IconButton(
                          color: AppTheme.inkPrimary,
                          icon: const Icon(Icons.queue_music_rounded),
                          onPressed: _showQueueSheet,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _modeChip(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? AppTheme.cinnabarRed.withValues(alpha: 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: active
              ? Border.all(color: AppTheme.cinnabarRed.withValues(alpha: 0.45))
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: active ? FontWeight.w700 : FontWeight.w400,
            color: active ? AppTheme.cinnabarRed : AppTheme.inkSecondary,
          ),
        ),
      ),
    );
  }

  IconData _repeatIcon(PlayRepeatMode mode) {
    switch (mode) {
      case PlayRepeatMode.all:
        return Icons.repeat_rounded;
      case PlayRepeatMode.one:
        return Icons.repeat_one_rounded;
      case PlayRepeatMode.shuffle:
        return Icons.shuffle_rounded;
    }
  }
}
