import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/playlist.dart';
import '../../core/models/track.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';
import '../widgets/cover_art.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final TextEditingController _searchController = TextEditingController();
  String? _selectedArtist;
  String? _selectedAlbum;
  String? _selectedFolder;
  SmartPlaylist? _selectedPlaylist;

  void _showMoodDjDialog() {
    final aiConfig = ref.read(aiConfigProvider);
    if (!aiConfig.isReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('请先在「设置 → 灵枢 AI」中启用并填写 API Key')),
      );
      return;
    }
    final tracks = ref.read(libraryProvider).tracks;
    if (tracks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('请先同步扫描 WebDAV 曲库后再使用灵枢点歌')),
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
            side: BorderSide(color: AppTheme.antiqueGold, width: 1.1),
          ),
          title: Row(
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
              Text(
                '告诉我此刻的心情或场景，AI 将从你的 NAS 曲库中精准挑歌并直接开播。',
                style: TextStyle(fontSize: 13, color: AppTheme.inkSecondary),
              ),
              SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: presets
                    .map(
                      (p) => ActionChip(
                        label: Text(p, style: TextStyle(fontSize: 12)),
                        onPressed: loading ? null : () => moodCtrl.text = p,
                      ),
                    )
                    .toList(),
              ),
              SizedBox(height: 10),
              TextField(
                controller: moodCtrl,
                enabled: !loading,
                decoration: InputDecoration(
                  labelText: '此刻想听什么感觉？',
                  hintText: '如：下班路上听点温柔的国语老歌',
                ),
              ),
              if (loading) ...[
                SizedBox(height: 12),
                LinearProgressIndicator(minHeight: 4),
                SizedBox(height: 6),
                Text(
                  statusText.isEmpty ? '灵枢 DJ 正在翻阅曲库择曲...' : statusText,
                  style: TextStyle(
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
                child: Text('取消'),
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
                              duration: Duration(seconds: 4),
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
          side: BorderSide(color: AppTheme.antiqueGold, width: 1.1),
        ),
        title: Row(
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
            Text(
              '遵循「宁缺毋滥、精准优先」原则：每个分类最多精选 100 首最经典/最贴切的歌曲，不强塞无关曲目；也可直接根据你的常听/收藏习惯生成专属同类歌单。',
              style: TextStyle(fontSize: 13, color: AppTheme.inkSecondary),
            ),
            SizedBox(height: 12),
            TextField(
              controller: hintCtrl,
              decoration: InputDecoration(
                labelText: '偏好分类（精选分类建单时生效）',
                hintText: '如：古风、流行、国语、经典、粤语',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('取消'),
          ),
          OutlinedButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(playlistsProvider.notifier).generateHabitPlaylistWithAi();
            },
            child: Text('按常听习惯建单'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref
                  .read(playlistsProvider.notifier)
                  .generateWithAi(customHint: hintCtrl.text.trim());
            },
            child: Text('精选分类建单'),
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

  List<Track> _applyFilter(
    List<Track> all,
    LibraryTabFilter filter,
    LibrarySortMode sortMode,
  ) {
    final q = _searchController.text.trim().toLowerCase();
    final list = all.where((t) {
      if (filter == LibraryTabFilter.favorites && !t.isFavorite) return false;
      if (filter == LibraryTabFilter.offline && !t.isDownloaded) return false;
      if (filter == LibraryTabFilter.artists &&
          _selectedArtist != null &&
          t.artist != _selectedArtist) {
        return false;
      }
      if (filter == LibraryTabFilter.albums &&
          _selectedAlbum != null &&
          t.album != _selectedAlbum) {
        return false;
      }
      if (filter == LibraryTabFilter.folders &&
          _selectedFolder != null &&
          t.folderPath != _selectedFolder) {
        return false;
      }
      if (q.isEmpty) return true;
      return t.title.toLowerCase().contains(q) ||
          t.artist.toLowerCase().contains(q) ||
          t.album.toLowerCase().contains(q);
    }).toList();

    switch (sortMode) {
      case LibrarySortMode.playCount:
        list.sort((a, b) => b.playCount.compareTo(a.playCount));
        break;
      case LibrarySortMode.recentPlayed:
        list.sort((a, b) => b.lastPlayedAt.compareTo(a.lastPlayedAt));
        break;
      case LibrarySortMode.artist:
        list.sort((a, b) => a.artist.toLowerCase().compareTo(b.artist.toLowerCase()));
        break;
      case LibrarySortMode.title:
        list.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        break;
    }
    return list;
  }

  void _showAddToPlaylistSheet(Track track) {
    final playlists = ref.read(playlistsProvider).playlists;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.xuanPaperSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                '加入歌单',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              trailing: TextButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _showCreateManualPlaylistDialog(initialTrack: track);
                },
                icon: Icon(Icons.add_rounded, size: 18),
                label: Text('新建歌单'),
              ),
            ),
            Divider(height: 1),
            if (playlists.isEmpty)
              Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  '暂无歌单，点击右上角「新建歌单」即可创建',
                  style: TextStyle(color: AppTheme.inkSecondary),
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: playlists.length,
                  itemBuilder: (_, i) {
                    final pl = playlists[i];
                    return ListTile(
                      leading: Icon(
                        Icons.queue_music_rounded,
                        color: AppTheme.cinnabarRed,
                      ),
                      title: Text(pl.name),
                      subtitle: Text('${pl.moodTag} · ${pl.trackIds.length} 首'),
                      onTap: () async {
                        Navigator.pop(ctx);
                        await ref
                            .read(playlistsProvider.notifier)
                            .addTrackToPlaylist(pl.id, track.id);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('已加入歌单「${pl.name}」')),
                          );
                        }
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _showCreateManualPlaylistDialog({Track? initialTrack}) {
    final nameCtrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.xuanPaperCard,
        title: Text('新建个人歌单'),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: '歌单名称',
            hintText: '如：通勤必听、深夜独处',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('取消'),
          ),
          FilledButton(
            onPressed: () async {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              Navigator.pop(ctx);
              await ref.read(playlistsProvider.notifier).createManualPlaylist(
                    name,
                    initialTrackIds:
                        initialTrack != null ? [initialTrack.id] : const [],
                  );
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('已创建歌单「$name」')),
                );
              }
            },
            child: Text('创建'),
          ),
        ],
      ),
    );
  }

  void _showTrackActions(Track track) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.xuanPaperSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                track.title,
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text('${track.artist} · ${track.remotePath}'),
            ),
            Divider(height: 1),
            ListTile(
              leading: Icon(
                Icons.playlist_play_rounded,
                color: AppTheme.cinnabarRed,
              ),
              title: Text('下一首播放'),
              subtitle: Text('插入当前播放队列的下一顺位'),
              onTap: () async {
                Navigator.pop(ctx);
                await ref.read(playerProvider.notifier).insertNext(track);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('已将「${track.title}」加入下一首播放')),
                  );
                }
              },
            ),
            ListTile(
              leading: Icon(
                Icons.playlist_add_rounded,
                color: AppTheme.antiqueGold,
              ),
              title: Text('加入歌单'),
              onTap: () {
                Navigator.pop(ctx);
                _showAddToPlaylistSheet(track);
              },
            ),
            ListTile(
              leading: Icon(
                Icons.auto_fix_high_rounded,
                color: AppTheme.jadeTeal,
              ),
              title: Text('刮削元数据、封面与词卷'),
              subtitle: Text('已开启灵枢 AI 时将自动洗名增强并写回 WebDAV'),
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
    final filter = ref.watch(libraryFilterProvider);
    final sortMode = ref.watch(librarySortProvider);
    final tracksById = {for (final t in library.tracks) t.id: t};

    final List<Track> filtered;
    if (filter == LibraryTabFilter.playlists && _selectedPlaylist != null) {
      final plTracks = _selectedPlaylist!.trackIds
          .map((id) => tracksById[id])
          .whereType<Track>()
          .toList();
      filtered = _applyFilter(plTracks, filter, sortMode);
    } else {
      filtered = _applyFilter(library.tracks, filter, sortMode);
    }

    final artistGroups = <String, List<Track>>{};
    final albumGroups = <String, List<Track>>{};
    final folderGroups = <String, List<Track>>{};
    for (final t in library.tracks) {
      artistGroups.putIfAbsent(t.artist, () => []).add(t);
      albumGroups.putIfAbsent(t.album, () => []).add(t);
      folderGroups.putIfAbsent(t.folderPath, () => []).add(t);
    }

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
            SizedBox(width: 10),
            Text('花生音乐'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '灵枢 DJ · 一句话点歌',
            icon: Icon(
              Icons.auto_awesome_rounded,
              color: AppTheme.cinnabarRed,
            ),
            onPressed: _showMoodDjDialog,
          ),
          if (library.isScanning)
            Padding(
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
              icon: Icon(Icons.sync_rounded),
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
                style: TextStyle(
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
                style: TextStyle(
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
                prefixIcon: Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.clear_rounded),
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

          Container(
            height: 42,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: AppTheme.indigoCard.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.starBorder, width: 0.7),
            ),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              children: [
                _filterChip('全部', LibraryTabFilter.all, filter),
                _filterChip('歌手', LibraryTabFilter.artists, filter),
                _filterChip('专辑', LibraryTabFilter.albums, filter),
                _filterChip('文件夹', LibraryTabFilter.folders, filter),
                _filterChip('歌单', LibraryTabFilter.playlists, filter),
                _filterChip('珍藏', LibraryTabFilter.favorites, filter),
                _filterChip('离线', LibraryTabFilter.offline, filter),
              ],
            ),
          ),

          if (filter == LibraryTabFilter.all ||
              filter == LibraryTabFilter.favorites ||
              filter == LibraryTabFilter.offline)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 12, 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      filter == LibraryTabFilter.all
                          ? '共 ${filtered.length} 首曲目 · ${artistGroups.length} 位歌手'
                          : filter == LibraryTabFilter.favorites
                              ? '我的珍藏 · ${filtered.length} 首'
                              : '本地离线 · ${filtered.length} 首',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.inkSecondary,
                      ),
                    ),
                  ),
                  PopupMenuButton<LibrarySortMode>(
                    tooltip: '排序方式',
                    initialValue: sortMode,
                    onSelected: (m) =>
                        ref.read(librarySortProvider.notifier).state = m,
                    itemBuilder: (_) => LibrarySortMode.values
                        .map(
                          (m) => PopupMenuItem(
                            value: m,
                            child: Text(m.label),
                          ),
                        )
                        .toList(),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.sort_rounded,
                            size: 16,
                            color: AppTheme.inkSecondary,
                          ),
                          SizedBox(width: 3),
                          Text(
                            sortMode.label,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (filtered.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => ref
                          .read(playerProvider.notifier)
                          .playQueue(filtered, 0),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: Icon(Icons.play_arrow_rounded, size: 18),
                      label: Text('播放全部', style: TextStyle(fontSize: 12.5)),
                    ),
                ],
              ),
            ),

          if (filter == LibraryTabFilter.playlists && _selectedPlaylist != null)
            _buildDrillBackBar(
              '返回全部歌单',
              '${_selectedPlaylist!.name} (${filtered.length})',
              () => setState(() => _selectedPlaylist = null),
            ),

          if (filter == LibraryTabFilter.artists && _selectedArtist != null)
            _buildDrillBackBar(
              '返回歌手列表',
              '$_selectedArtist (${filtered.length})',
              () => setState(() => _selectedArtist = null),
            ),

          if (filter == LibraryTabFilter.albums && _selectedAlbum != null)
            _buildDrillBackBar(
              '返回专辑列表',
              '$_selectedAlbum (${filtered.length})',
              () => setState(() => _selectedAlbum = null),
            ),

          if (filter == LibraryTabFilter.folders && _selectedFolder != null)
            _buildDrillBackBar(
              '返回文件夹列表',
              '$_selectedFolder (${filtered.length})',
              () => setState(() => _selectedFolder = null),
            ),

          SizedBox(height: 6),

          Expanded(
            child: (filter == LibraryTabFilter.playlists &&
                    _selectedPlaylist == null)
                ? _buildPlaylistsView(playlistsState, tracksById)
                : (filter == LibraryTabFilter.artists &&
                        _selectedArtist == null)
                    ? _buildGroupedCategoryView(
                        groups: artistGroups,
                        emptyText: '暂无歌手分类数据',
                        config: config,
                        onSelect: (key) =>
                            setState(() => _selectedArtist = key),
                      )
                    : (filter == LibraryTabFilter.albums &&
                            _selectedAlbum == null)
                        ? _buildGroupedCategoryView(
                            groups: albumGroups,
                            emptyText: '暂无专辑分类数据',
                            config: config,
                            showSubtitleArtist: true,
                            onSelect: (key) =>
                                setState(() => _selectedAlbum = key),
                          )
                        : (filter == LibraryTabFilter.folders &&
                                _selectedFolder == null)
                            ? _buildFolderListView(folderGroups)
                            : filtered.isEmpty
                                ? _emptyState(config.isValid)
                                : RefreshIndicator(
                    onRefresh: () =>
                        ref.read(libraryProvider.notifier).syncFromWebDav(),
                    child: Scrollbar(
                      interactive: true,
                      thickness: 5,
                      radius: Radius.circular(6),
                      child: ListView.separated(
                      padding: const EdgeInsets.only(bottom: 110),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => Divider(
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
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.paleGold,
                                    ),
                                  ),
                                ),
                              if (track.lyricRemotePath != null)
                                Padding(
                                  padding: EdgeInsets.only(right: 5),
                                  child: Icon(
                                    Icons.lyrics_rounded,
                                    size: 13,
                                    color: AppTheme.jadeTeal,
                                  ),
                                ),
                              if (track.isDownloaded)
                                Padding(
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
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: AppTheme.inkSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          trailing: IconButton(
                            icon: Icon(Icons.more_vert_rounded, size: 20),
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
                Icon(
                  Icons.auto_awesome_rounded,
                  color: AppTheme.antiqueGold,
                  size: 26,
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '灵枢 AI · 自动分卷建单',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      SizedBox(height: 2),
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
                SizedBox(width: 8),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton(
                      onPressed:
                          plState.isGenerating ? null : _showAiPlaylistDialog,
                      child: plState.isGenerating
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(plState.playlists.isEmpty ? 'AI 建单' : 'AI 归纳'),
                    ),
                    SizedBox(height: 4),
                    TextButton(
                      onPressed: () => _showCreateManualPlaylistDialog(),
                      style: TextButton.styleFrom(
                        minimumSize: Size.zero,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text('+ 新建歌单', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 10),
        if (plState.playlists.isEmpty)
          Padding(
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
                    Flexible(
                      child: Text(
                        pl.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15.5,
                        ),
                      ),
                    ),
                    SizedBox(width: 8),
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
                        style: TextStyle(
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
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.inkSecondary,
                    ),
                  ),
                ),
                trailing: IconButton(
                  tooltip: '播放此歌单',
                  color: AppTheme.cinnabarRed,
                  icon: Icon(Icons.play_circle_fill_rounded, size: 32),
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

  Widget _buildDrillBackBar(
    String backLabel,
    String currentTitle,
    VoidCallback onBack,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
      child: Row(
        children: [
          TextButton.icon(
            onPressed: onBack,
            icon: Icon(Icons.arrow_back_rounded, size: 18),
            label: Text(backLabel),
          ),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              currentTitle,
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppTheme.cinnabarRed,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupedCategoryView({
    required Map<String, List<Track>> groups,
    required String emptyText,
    required dynamic config,
    bool showSubtitleArtist = false,
    required ValueChanged<String> onSelect,
  }) {
    final q = _searchController.text.trim().toLowerCase();
    final entries = groups.entries
        .where((e) => q.isEmpty || e.key.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));

    if (entries.isEmpty) {
      return Center(
        child: Text(
          emptyText,
          style: TextStyle(color: AppTheme.inkSecondary),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 110),
      itemCount: entries.length,
      separatorBuilder: (_, _) => Divider(height: 1, indent: 68),
      itemBuilder: (_, idx) {
        final entry = entries[idx];
        final sample = entry.value.first;
        final subtitle = showSubtitleArtist
            ? '${sample.artist} · 共 ${entry.value.length} 首'
            : '共 ${entry.value.length} 首曲目';
        return ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          leading: CoverArt(
            track: sample,
            config: config,
            size: 48,
            borderRadius: 10,
          ),
          title: Text(
            entry.key,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              color: AppTheme.inkSecondary,
            ),
          ),
          trailing: IconButton(
            tooltip: '直接播放',
            color: AppTheme.cinnabarRed,
            icon: Icon(Icons.play_circle_outline_rounded, size: 28),
            onPressed: () =>
                ref.read(playerProvider.notifier).playQueue(entry.value, 0),
          ),
          onTap: () => onSelect(entry.key),
        );
      },
    );
  }

  Widget _buildFolderListView(Map<String, List<Track>> folderGroups) {
    final q = _searchController.text.trim().toLowerCase();
    final entries = folderGroups.entries
        .where((e) => q.isEmpty || e.key.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    if (entries.isEmpty) {
      return Center(
        child: Text(
          '暂无文件夹数据',
          style: TextStyle(color: AppTheme.inkSecondary),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 110),
      itemCount: entries.length,
      separatorBuilder: (_, _) => Divider(height: 1, indent: 64),
      itemBuilder: (_, idx) {
        final entry = entries[idx];
        final path = entry.key;
        final parts = path.split('/').where((s) => s.isNotEmpty).toList();
        final folderName = parts.isEmpty ? '根目录 /' : parts.last;
        return ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppTheme.jadeTeal.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.folder_rounded,
              color: AppTheme.jadeTeal,
              size: 24,
            ),
          ),
          title: Text(
            folderName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            '$path · ${entry.value.length} 首',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.inkSecondary,
            ),
          ),
          trailing: IconButton(
            tooltip: '播放该文件夹',
            color: AppTheme.cinnabarRed,
            icon: Icon(Icons.play_circle_outline_rounded, size: 28),
            onPressed: () =>
                ref.read(playerProvider.notifier).playQueue(entry.value, 0),
          ),
          onTap: () => setState(() => _selectedFolder = path),
        );
      },
    );
  }

  Widget _filterChip(
    String label,
    LibraryTabFilter filter,
    LibraryTabFilter current,
  ) {
    final selected = current == filter;
    return GestureDetector(
      onTap: () {
        ref.read(libraryFilterProvider.notifier).state = filter;
        setState(() {
          if (filter != LibraryTabFilter.artists) _selectedArtist = null;
          if (filter != LibraryTabFilter.albums) _selectedAlbum = null;
          if (filter != LibraryTabFilter.folders) _selectedFolder = null;
          if (filter != LibraryTabFilter.playlists) _selectedPlaylist = null;
        });
      },
      child: AnimatedContainer(
        duration: Duration(milliseconds: 180),
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(horizontal: 13),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.celestialBlue.withValues(alpha: 0.24)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          border: selected
              ? Border.all(
                  color: AppTheme.paleGold.withValues(alpha: 0.45),
                  width: 0.8,
                )
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
            color: selected ? AppTheme.paleGold : AppTheme.mistSilver,
          ),
        ),
      ),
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
            SizedBox(height: 16),
            Text(
              hasConfig ? '藏曲阁尚空' : '尚未连通 WebDAV',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppTheme.inkPrimary,
              ),
            ),
            SizedBox(height: 8),
            Text(
              hasConfig
                  ? '轻触右上角同步图标扫描 WebDAV 音乐卷宗，或前往「发现/刮削」寻曲入库。'
                  : '请前往底部「设置」页配置 WebDAV 服务器地址、目录与账号，并可开启灵枢 AI 助力刮削。',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppTheme.inkSecondary,
                height: 1.5,
              ),
            ),
            if (hasConfig) ...[
              SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () =>
                    ref.read(libraryProvider.notifier).syncFromWebDav(),
                icon: Icon(Icons.sync_rounded),
                label: Text('立即寻音同步'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
