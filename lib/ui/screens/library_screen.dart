import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/playlist.dart';
import '../../core/models/track.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';
import '../widgets/cover_art.dart';

enum _LibraryFilter { all, playlists, favorites, offline, folders }

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final TextEditingController _searchController = TextEditingController();
  _LibraryFilter _filter = _LibraryFilter.all;
  String? _selectedFolder;
  SmartPlaylist? _selectedPlaylist;

  void _showMoodDjDialog() {
    final aiConfig = ref.read(aiConfigProvider);
    if (!aiConfig.isReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先在「设置 → 灵枢 AI」中启用并填写 API Key')),
      );
      return;
    }
    final tracks = ref.read(libraryProvider).tracks;
    if (tracks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先同步扫描 WebDAV 曲库后再使用灵枢点歌')),
      );
      return;
    }

    final moodCtrl = TextEditingController();
    const presets = ['深夜静听', '雨天怀旧', '开车提神', '古风茶歇', '专注轻音'];
    var loading = false;
    var statusText = '';

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: AppTheme.xuanPaperCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppTheme.antiqueGold, width: 1.1),
          ),
          title: const Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: AppTheme.cinnabarRed),
              SizedBox(width: 8),
              Text('灵枢 DJ · 一句话点歌'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '告诉我此刻的心情或场景，AI 将从你的 NAS 曲库中精准挑歌并直接开播。',
                style: TextStyle(fontSize: 13, color: AppTheme.inkSecondary),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: presets
                    .map(
                      (p) => ActionChip(
                        label: Text(p, style: const TextStyle(fontSize: 12)),
                        onPressed: loading ? null : () => moodCtrl.text = p,
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: moodCtrl,
                enabled: !loading,
                decoration: const InputDecoration(
                  labelText: '此刻想听什么感觉？',
                  hintText: '如：下班路上听点温柔的国语老歌',
                ),
              ),
              if (loading) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(minHeight: 4),
                const SizedBox(height: 6),
                Text(
                  statusText.isEmpty ? '灵枢 DJ 正在翻阅曲库择曲...' : statusText,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.jadeTeal,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            if (!loading)
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('取消'),
              ),
            FilledButton(
              onPressed: loading
                  ? null
                  : () async {
                      final prompt = moodCtrl.text.trim();
                      if (prompt.isEmpty) return;
                      setDlgState(() {
                        loading = true;
                        statusText = '灵枢 DJ 正在翻阅曲库择曲...';
                      });
                      try {
                        final curated = await ref
                            .read(aiSkillServiceProvider)
                            .curateMoodQueueSkill(
                              aiConfig,
                              tracks,
                              prompt,
                              onStatus: (s) {
                                if (ctx.mounted) {
                                  setDlgState(() => statusText = s);
                                }
                              },
                            );
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        await ref
                            .read(playerProvider.notifier)
                            .playQueue(curated.tracks, 0);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                '「${curated.title}」已开播（${curated.tracks.length} 首）：${curated.intro}',
                              ),
                              duration: const Duration(seconds: 4),
                            ),
                          );
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          setDlgState(() {
                            loading = false;
                            statusText = '';
                          });
                        }
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('灵枢点歌失败：$e')),
                          );
                        }
                      }
                    },
              child: Text(loading ? '择曲中...' : '一键点歌开播'),
            ),
          ],
        ),
      ),
    );
  }

  void _showAiPlaylistDialog() {
    final hintCtrl = TextEditingController(text: '古风、流行、国语、经典');
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.xuanPaperCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppTheme.antiqueGold, width: 1.1),
        ),
        title: const Row(
          children: [
            Icon(Icons.auto_awesome_rounded, color: AppTheme.cinnabarRed),
            SizedBox(width: 8),
            Text('灵枢 AI · 自动分卷建单'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '遵循「宁缺毋滥、精准优先」原则：每个分类最多精选 100 首最经典/最贴切的歌曲，不强塞无关曲目；也可直接根据你的常听/收藏习惯生成专属同类歌单。',
              style: TextStyle(fontSize: 13, color: AppTheme.inkSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: hintCtrl,
              decoration: const InputDecoration(
                labelText: '偏好分类（精选分类建单时生效）',
                hintText: '如：古风、流行、国语、经典、粤语',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          OutlinedButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(playlistsProvider.notifier).generateHabitPlaylistWithAi();
            },
            child: const Text('按常听习惯建单'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref
                  .read(playlistsProvider.notifier)
                  .generateWithAi(customHint: hintCtrl.text.trim());
            },
            child: const Text('精选分类建单'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Track> _applyFilter(List<Track> all) {
    final q = _searchController.text.trim().toLowerCase();
    return all.where((t) {
      if (_filter == _LibraryFilter.favorites && !t.isFavorite) return false;
      if (_filter == _LibraryFilter.offline && !t.isDownloaded) return false;
      if (_filter == _LibraryFilter.folders &&
          _selectedFolder != null &&
          t.folderPath != _selectedFolder) {
        return false;
      }
      if (q.isEmpty) return true;
      return t.title.toLowerCase().contains(q) ||
          t.artist.toLowerCase().contains(q) ||
          t.album.toLowerCase().contains(q);
    }).toList();
  }

  void _showTrackActions(Track track) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.xuanPaperSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                track.title,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text('${track.artist} · ${track.remotePath}'),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(
                Icons.auto_fix_high_rounded,
                color: AppTheme.jadeTeal,
              ),
              title: const Text('刮削元数据、封面与词卷'),
              subtitle: const Text('已开启灵枢 AI 时将自动洗名增强并写回 WebDAV'),
              onTap: () async {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('正在刮削「${track.title}」...')),
                );
                final res = await ref
                    .read(libraryProvider.notifier)
                    .scrapeSingleTrack(track);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(res.summary)),
                  );
                }
              },
            ),
            ListTile(
              leading: Icon(
                track.isDownloaded
                    ? Icons.offline_pin_rounded
                    : Icons.download_for_offline_rounded,
                color: AppTheme.antiqueGold,
              ),
              title: Text(track.isDownloaded ? '已离线缓存到本地' : '离线缓存到本地'),
              onTap: track.isDownloaded
                  ? null
                  : () async {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('正在下载「${track.title}」...')),
                      );
                      try {
                        await ref
                            .read(libraryProvider.notifier)
                            .downloadTrackOffline(track);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('「${track.title}」离线缓存完成')),
                          );
                        }
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('缓存失败: $e')),
                          );
                        }
                      }
                    },
            ),
            ListTile(
              leading: Icon(
                track.isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: track.isFavorite ? AppTheme.cinnabarRed : null,
              ),
              title: Text(track.isFavorite ? '取消收藏' : '纳入珍藏'),
              onTap: () {
                Navigator.pop(ctx);
                ref.read(libraryProvider.notifier).toggleFavorite(track);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider);
    final playlistsState = ref.watch(playlistsProvider);
    final config = ref.watch(webDavConfigProvider);
    final currentTrackId = ref.watch(playerProvider).currentTrack?.id;
    final tracksById = {for (final t in library.tracks) t.id: t};

    final List<Track> filtered;
    if (_filter == _LibraryFilter.playlists && _selectedPlaylist != null) {
      final plTracks = _selectedPlaylist!.trackIds
          .map((id) => tracksById[id])
          .whereType<Track>()
          .toList();
      filtered = _applyFilter(plTracks);
    } else {
      filtered = _applyFilter(library.tracks);
    }

    final folders = library.tracks.map((e) => e.folderPath).toSet().toList()
      ..sort();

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
            const Text('花生音乐'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '灵枢 DJ · 一句话点歌',
            icon: const Icon(
              Icons.auto_awesome_rounded,
              color: AppTheme.cinnabarRed,
            ),
            onPressed: _showMoodDjDialog,
          ),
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
      body: Column(
        children: [
          if (library.scanStatus.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.jadeTeal.withValues(alpha: 0.12),
                border: Border.all(
                  color: AppTheme.jadeTeal.withValues(alpha: 0.35),
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                library.scanStatus,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppTheme.jadeTeal,
                ),
              ),
            ),
          if (library.errorMessage != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.cinnabarRed.withValues(alpha: 0.1),
                border: Border.all(
                  color: AppTheme.cinnabarRed.withValues(alpha: 0.35),
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                library.errorMessage!,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppTheme.cinnabarRed,
                ),
              ),
            ),

          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: '寻曲名、歌者、专辑...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
              ),
            ),
          ),

          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _filterChip('全部 (${library.tracks.length})', _LibraryFilter.all),
                const SizedBox(width: 8),
                _filterChip(
                  'AI 歌单 (${playlistsState.playlists.length})',
                  _LibraryFilter.playlists,
                ),
                const SizedBox(width: 8),
                _filterChip('珍藏', _LibraryFilter.favorites),
                const SizedBox(width: 8),
                _filterChip('离线', _LibraryFilter.offline),
                const SizedBox(width: 8),
                _filterChip('卷宗 (${folders.length})', _LibraryFilter.folders),
              ],
            ),
          ),

          if (_filter == _LibraryFilter.playlists && _selectedPlaylist != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
              child: Row(
                children: [
                  TextButton.icon(
                    onPressed: () => setState(() => _selectedPlaylist = null),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text('返回全部歌单'),
                  ),
                  const Spacer(),
                  Text(
                    '${_selectedPlaylist!.name} (${filtered.length})',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.cinnabarRed,
                    ),
                  ),
                ],
              ),
            ),

          if (_filter == _LibraryFilter.folders && folders.isNotEmpty)
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                itemCount: folders.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final folder = folders[i];
                  final selected = _selectedFolder == folder;
                  return ActionChip(
                    label: Text(folder),
                    backgroundColor: selected
                        ? AppTheme.cinnabarRed.withValues(alpha: 0.16)
                        : null,
                    onPressed: () => setState(() {
                      _selectedFolder = selected ? null : folder;
                    }),
                  );
                },
              ),
            ),

          const SizedBox(height: 6),

          Expanded(
            child: (_filter == _LibraryFilter.playlists &&
                    _selectedPlaylist == null)
                ? _buildPlaylistsView(playlistsState, tracksById)
                : filtered.isEmpty
                    ? _emptyState(config.isValid)
                    : RefreshIndicator(
                    onRefresh: () =>
                        ref.read(libraryProvider.notifier).syncFromWebDav(),
                    child: ListView.separated(
                      padding: const EdgeInsets.only(bottom: 110),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const Divider(
                        height: 1,
                        indent: 78,
                        endIndent: 16,
                      ),
                      itemBuilder: (_, index) {
                        final track = filtered[index];
                        final playing = track.id == currentTrackId;
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 4,
                          ),
                          leading: CoverArt(
                            track: track,
                            config: config,
                            size: 50,
                            borderRadius: 10,
                          ),
                          title: Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: playing
                                  ? AppTheme.cinnabarRed
                                  : AppTheme.inkPrimary,
                            ),
                          ),
                          subtitle: Row(
                            children: [
                              if (track.isLossless)
                                Container(
                                  margin: const EdgeInsets.only(right: 6),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.antiqueGold
                                        .withValues(alpha: 0.16),
                                    border: Border.all(
                                      color: AppTheme.antiqueGold
                                          .withValues(alpha: 0.6),
                                      width: 0.7,
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    track.format,
                                    style: const TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF8B6224),
                                    ),
                                  ),
                                ),
                              if (track.lyricRemotePath != null)
                                const Padding(
                                  padding: EdgeInsets.only(right: 5),
                                  child: Icon(
                                    Icons.lyrics_rounded,
                                    size: 13,
                                    color: AppTheme.jadeTeal,
                                  ),
                                ),
                              if (track.isDownloaded)
                                const Padding(
                                  padding: EdgeInsets.only(right: 5),
                                  child: Icon(
                                    Icons.offline_pin_rounded,
                                    size: 13,
                                    color: AppTheme.cinnabarRed,
                                  ),
                                ),
                              Expanded(
                                child: Text(
                                  '${track.artist} · ${track.album}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppTheme.inkSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.more_vert_rounded, size: 20),
                            onPressed: () => _showTrackActions(track),
                          ),
                          onTap: () => ref
                              .read(playerProvider.notifier)
                              .playQueue(filtered, index),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlaylistsView(
    PlaylistsState plState,
    Map<String, Track> tracksById,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const Icon(
                  Icons.auto_awesome_rounded,
                  color: AppTheme.antiqueGold,
                  size: 26,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '灵枢 AI · 自动分卷建单',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        plState.isGenerating
                            ? plState.progressText
                            : (plState.errorMessage ??
                                '按古风、流行、国语、经典等自动归纳曲库'),
                        style: TextStyle(
                          fontSize: 12,
                          color: plState.errorMessage != null
                              ? AppTheme.cinnabarRed
                              : AppTheme.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: plState.isGenerating ? null : _showAiPlaylistDialog,
                  child: plState.isGenerating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(plState.playlists.isEmpty ? '一键建单' : '重新归纳'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (plState.playlists.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 42),
            child: Center(
              child: Text(
                '尚未生成雅集歌单，点击上方「一键建单」\n让灵枢 AI 自动为你分类整理曲库。',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.inkSecondary, height: 1.6),
              ),
            ),
          )
        else
          ...plState.playlists.map((pl) {
            final validTracks = pl.trackIds
                .map((id) => tracksById[id])
                .whereType<Track>()
                .toList();
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                title: Row(
                  children: [
                    Text(
                      pl.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.cinnabarRed.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        pl.moodTag,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: AppTheme.cinnabarRed,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${pl.description} · 共 ${validTracks.length} 曲',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.inkSecondary,
                    ),
                  ),
                ),
                trailing: IconButton(
                  tooltip: '播放此歌单',
                  color: AppTheme.cinnabarRed,
                  icon: const Icon(Icons.play_circle_fill_rounded, size: 32),
                  onPressed: validTracks.isEmpty
                      ? null
                      : () => ref
                          .read(playerProvider.notifier)
                          .playQueue(validTracks, 0),
                ),
                onTap: () => setState(() => _selectedPlaylist = pl),
              ),
            );
          }),
      ],
    );
  }

  Widget _filterChip(String label, _LibraryFilter filter) {
    final selected = _filter == filter;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() {
        _filter = filter;
        if (filter != _LibraryFilter.folders) _selectedFolder = null;
        if (filter != _LibraryFilter.playlists) _selectedPlaylist = null;
      }),
    );
  }

  Widget _emptyState(bool hasConfig) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.asset(
                'assets/images/logo.png',
                width: 86,
                height: 86,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              hasConfig ? '藏曲阁尚空' : '尚未连通 WebDAV',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppTheme.inkPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hasConfig
                  ? '轻触右上角同步图标扫描 WebDAV 音乐卷宗，或前往「发现/刮削」寻曲入库。'
                  : '请前往底部「设置」页配置 WebDAV 服务器地址、目录与账号，并可开启灵枢 AI 助力刮削。',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.inkSecondary,
                height: 1.5,
              ),
            ),
            if (hasConfig) ...[
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () =>
                    ref.read(libraryProvider.notifier).syncFromWebDav(),
                icon: const Icon(Icons.sync_rounded),
                label: const Text('立即寻音同步'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
