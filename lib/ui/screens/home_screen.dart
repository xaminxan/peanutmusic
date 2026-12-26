import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/track.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';
import '../widgets/cover_art.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 6) return '夜深静听';
    if (hour < 12) return '早安听曲';
    if (hour < 14) return '午间小憩';
    if (hour < 19) return '午后清音';
    return '晚安乐律';
  }

  void _startRandomWalk(BuildContext context, WidgetRef ref, List<Track> all) {
    if (all.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('曲库为空，请先同步 WebDAV 曲库')),
      );
      return;
    }
    final shuffled = List<Track>.from(all)..shuffle(Random());
    final queue = shuffled.take(50).toList();
    ref.read(playerProvider.notifier).playQueue(queue, 0);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('随机漫步已开启（精选 ${queue.length} 首）：${queue.first.title}'),
      ),
    );
  }

  void _playFrequentMix(BuildContext context, WidgetRef ref, List<Track> all) {
    final frequent = all
        .where((t) => t.playCount > 0 || t.isFavorite)
        .toList()
      ..sort((a, b) {
        final sa = a.playCount * 3 + (a.isFavorite ? 5 : 0);
        final sb = b.playCount * 3 + (b.isFavorite ? 5 : 0);
        if (sb != sa) return sb.compareTo(sa);
        return b.lastPlayedAt.compareTo(a.lastPlayedAt);
      });
    if (frequent.isEmpty) {
      _startRandomWalk(context, ref, all);
      return;
    }
    final queue = frequent.take(40).toList();
    ref.read(playerProvider.notifier).playQueue(queue, 0);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已为你连播 ${queue.length} 首常听与珍藏曲目')),
    );
  }

  void _jumpToLibrary(WidgetRef ref, LibraryTabFilter filter) {
    ref.read(libraryFilterProvider.notifier).state = filter;
    ref.read(homeTabIndexProvider.notifier).state = 1;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider);
    final playlistsState = ref.watch(playlistsProvider);
    final config = ref.watch(webDavConfigProvider);
    final currentTrackId = ref.watch(playerProvider).currentTrack?.id;
    final tracks = library.tracks;
    final tracksById = {for (final t in tracks) t.id: t};

    final artistCount = tracks.map((t) => t.artist).toSet().length;
    final albumCount = tracks.map((t) => t.album).toSet().length;
    final folderCount = tracks.map((t) => t.folderPath).toSet().length;
    final favCount = tracks.where((t) => t.isFavorite).length;

    final recentTracks = tracks.where((t) => t.lastPlayedAt > 0).toList()
      ..sort((a, b) => b.lastPlayedAt.compareTo(a.lastPlayedAt));
    final displayRecent =
        (recentTracks.isNotEmpty ? recentTracks : tracks).take(12).toList();

    final frequentTracks = tracks
        .where((t) => t.playCount > 0)
        .toList()
      ..sort((a, b) => b.playCount.compareTo(a.playCount));

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/logo.png',
                width: 30,
                height: 30,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '花生音乐',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                Text(
                  '${_greeting()} · 共 ${tracks.length} 曲',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.inkSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          if (library.isScanning)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              tooltip: '同步 WebDAV 曲库',
              icon: const Icon(Icons.sync_rounded),
              onPressed: () =>
                  ref.read(libraryProvider.notifier).syncFromWebDav(),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(libraryProvider.notifier).syncFromWebDav(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 115),
          children: [
            // 1. Hero Cards: 随机漫步 & 常听私人电台
            Row(
              children: [
                Expanded(
                  child: _HeroActionCard(
                    title: '随机漫步',
                    subtitle: tracks.isEmpty
                        ? '同步曲库后畅听'
                        : '大海水韵 · 随机 50 首',
                    icon: Icons.shuffle_rounded,
                    gradientColors: const [
                      Color(0xFF1F4B73),
                      Color(0xFF132D4A),
                    ],
                    onTap: () => _startRandomWalk(context, ref, tracks),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _HeroActionCard(
                    title: '常听私藏',
                    subtitle: frequentTracks.isEmpty
                        ? '天河清音 · 珍藏随心听'
                        : '已记录 ${frequentTracks.length} 首常听',
                    icon: Icons.favorite_rounded,
                    gradientColors: const [
                      Color(0xFF215A66),
                      Color(0xFF153747),
                    ],
                    onTap: () => _playFrequentMix(context, ref, tracks),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 2. Quick Category Grid: 歌手 / 专辑 / 文件夹 / 珍藏
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _CategoryShortcut(
                      icon: Icons.person_rounded,
                      label: '歌手',
                      count: artistCount,
                      color: AppTheme.cinnabarRed,
                      onTap: () =>
                          _jumpToLibrary(ref, LibraryTabFilter.artists),
                    ),
                    _CategoryShortcut(
                      icon: Icons.album_rounded,
                      label: '专辑',
                      count: albumCount,
                      color: AppTheme.antiqueGold,
                      onTap: () => _jumpToLibrary(ref, LibraryTabFilter.albums),
                    ),
                    _CategoryShortcut(
                      icon: Icons.folder_rounded,
                      label: '文件夹',
                      count: folderCount,
                      color: AppTheme.jadeTeal,
                      onTap: () =>
                          _jumpToLibrary(ref, LibraryTabFilter.folders),
                    ),
                    _CategoryShortcut(
                      icon: Icons.favorite_border_rounded,
                      label: '珍藏',
                      count: favCount,
                      color: AppTheme.paleGold,
                      onTap: () =>
                          _jumpToLibrary(ref, LibraryTabFilter.favorites),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),

            // 3. 最近播放 / 曲库推荐
            _SectionHeader(
              title: recentTracks.isNotEmpty ? '最近播放' : '曲库速览',
              actionLabel: '全部曲库',
              onAction: () => _jumpToLibrary(ref, LibraryTabFilter.all),
            ),
            const SizedBox(height: 10),
            if (displayRecent.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.library_music_outlined,
                        size: 38,
                        color: AppTheme.inkSecondary,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        '曲库空空如也，先去设置连接飞牛 WebDAV 同步音乐吧',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: AppTheme.inkSecondary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      FilledButton(
                        onPressed: () =>
                            ref.read(homeTabIndexProvider.notifier).state = 3,
                        child: const Text('前往配置 WebDAV'),
                      ),
                    ],
                  ),
                ),
              )
            else
              SizedBox(
                height: 168,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: displayRecent.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (_, idx) {
                    final track = displayRecent[idx];
                    final active = track.id == currentTrackId;
                    return GestureDetector(
                      onTap: () => ref
                          .read(playerProvider.notifier)
                          .playQueue(displayRecent, idx),
                      child: SizedBox(
                        width: 112,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Stack(
                              children: [
                                CoverArt(
                                  track: track,
                                  config: config,
                                  size: 112,
                                  borderRadius: 14,
                                ),
                                if (track.playCount > 0)
                                  Positioned(
                                    right: 6,
                                    bottom: 6,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black54,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '${track.playCount}次',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: active
                                    ? AppTheme.cinnabarRed
                                    : AppTheme.inkPrimary,
                              ),
                            ),
                            Text(
                              track.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppTheme.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),

            // 4. 我的歌单速览
            if (playlistsState.playlists.isNotEmpty) ...[
              const SizedBox(height: 18),
              _SectionHeader(
                title: '灵枢精选歌单',
                actionLabel: '管理歌单',
                onAction: () => _jumpToLibrary(ref, LibraryTabFilter.playlists),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 108,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: playlistsState.playlists.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, idx) {
                    final pl = playlistsState.playlists[idx];
                    final plTracks = pl.trackIds
                        .map((id) => tracksById[id])
                        .whereType<Track>()
                        .toList();
                    return GestureDetector(
                      onTap: plTracks.isEmpty
                          ? null
                          : () => ref
                              .read(playerProvider.notifier)
                              .playQueue(plTracks, 0),
                      child: Container(
                        width: 175,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.xuanPaperCard,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AppTheme.antiqueGold.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.cinnabarRed
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    pl.moodTag,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.cinnabarRed,
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '${plTracks.length} 首',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.inkSecondary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              pl.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              pl.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppTheme.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HeroActionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final List<Color> gradientColors;
  final VoidCallback onTap;

  const _HeroActionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.gradientColors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: gradientColors,
            ),
            boxShadow: [
              BoxShadow(
                color: gradientColors.first.withValues(alpha: 0.25),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: AppTheme.paleGold, size: 24),
                  const Spacer(),
                  const Icon(
                    Icons.play_circle_fill_rounded,
                    color: AppTheme.moonSilver,
                    size: 24,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.moonSilver,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryShortcut extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final Color color;
  final VoidCallback onTap;

  const _CategoryShortcut({
    required this.icon,
    required this.label,
    required this.count,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: color, size: 23),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.inkPrimary,
              ),
            ),
            Text(
              '$count',
              style: const TextStyle(
                fontSize: 11,
                color: AppTheme.inkSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  const _SectionHeader({
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
            color: AppTheme.inkPrimary,
          ),
        ),
        const Spacer(),
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(actionLabel, style: const TextStyle(fontSize: 12.5)),
              const Icon(Icons.chevron_right_rounded, size: 17),
            ],
          ),
        ),
      ],
    );
  }
}
