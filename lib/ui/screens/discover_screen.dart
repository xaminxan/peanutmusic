import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/online_source.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';
import '../widgets/cover_art.dart';

class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key});

  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _searchController = TextEditingController();

  List<OnlineTrack> _results = const [];
  bool _searching = false;
  bool _batchScraping = false;
  String _scrapeProgressText = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _doSearch() async {
    final q = _searchController.text.trim();
    if (q.isEmpty) return;
    setState(() => _searching = true);
    try {
      final sources = ref.read(onlineSourcesProvider);
      final list =
          await ref.read(downloadServiceProvider).searchOnline(q, sources);
      if (mounted) {
        setState(() {
          _results = list;
          _searching = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _batchScrapeUnscraped() async {
    if (_batchScraping) return;
    final tracks = ref
        .read(libraryProvider)
        .tracks
        .where((t) => !t.isScraped || t.lyricRemotePath == null)
        .toList();
    if (tracks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('全部曲目皆已完成刮削与词卷适配')),
      );
      return;
    }
    setState(() {
      _batchScraping = true;
      _scrapeProgressText = '准备刮削 ${tracks.length} 首曲目...';
    });
    var successCount = 0;
    final aiEnabled = ref.read(aiConfigProvider).isReady;
    for (var i = 0; i < tracks.length; i++) {
      final t = tracks[i];
      if (!mounted) break;
      setState(() {
        _scrapeProgressText = '(${i + 1}/${tracks.length}) 正在刮削: ${t.title}';
      });
      try {
        final res =
            await ref.read(libraryProvider.notifier).scrapeSingleTrack(t);
        if (res.metadataMatched || res.lyricMatched) successCount++;
      } catch (_) {}
      // Gentle pacing when AI is enabled to avoid hitting per-minute rate limits
      if (aiEnabled && i + 1 < tracks.length) {
        await Future<void>.delayed(const Duration(milliseconds: 800));
      }
    }
    if (mounted) {
      setState(() {
        _batchScraping = false;
        _scrapeProgressText = '批量刮削完成：成功补全 $successCount / ${tracks.length} 首';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(webDavConfigProvider);
    final aiConfig = ref.watch(aiConfigProvider);
    final tasks = ref.watch(downloadQueueProvider);
    final library = ref.watch(libraryProvider);
    final playlistsState = ref.watch(playlistsProvider);
    final unscrapedCount = library.tracks
        .where((t) => !t.isScraped || t.lyricRemotePath == null)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('寻音与灵枢刮削'),
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppTheme.cinnabarRed,
          unselectedLabelColor: AppTheme.inkSecondary,
          indicatorColor: AppTheme.cinnabarRed,
          tabs: const [
            Tab(text: '在线寻曲下载'),
            Tab(text: 'AI 刮削中心'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // Tab 1: Online search & download
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _doSearch(),
                        decoration: const InputDecoration(
                          hintText: '搜索在线音乐并下载回 WebDAV...',
                          prefixIcon: Icon(Icons.search_rounded),
                          contentPadding: EdgeInsets.symmetric(vertical: 0),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _searching ? null : _doSearch,
                      child: _searching
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('寻曲'),
                    ),
                  ],
                ),
              ),
              if (tasks.isNotEmpty)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.xuanPaperCard,
                    border: Border.all(color: AppTheme.inkBorder),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '下载与回传队列',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...tasks.take(3).map(
                            (t) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${t.title} - ${t.artist}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12.5),
                                        ),
                                      ),
                                      Text(
                                        _statusLabel(t),
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: AppTheme.jadeTeal,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  LinearProgressIndicator(
                                    value: t.progress,
                                    minHeight: 3,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ],
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              Expanded(
                child: _results.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            '输入曲名或歌者开始寻音。\n可在「设置」中添加插件化自定义音源 API，下载后自动适配词卷并回传 WebDAV。',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppTheme.inkSecondary,
                              height: 1.6,
                            ),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 110),
                        itemCount: _results.length,
                        separatorBuilder: (_, _) => const Divider(
                          height: 1,
                          indent: 76,
                          endIndent: 16,
                        ),
                        itemBuilder: (_, i) {
                          final item = _results[i];
                          return ListTile(
                            leading: CoverArt(
                              config: config,
                              fallbackUrl: item.coverUrl,
                              size: 48,
                              borderRadius: 10,
                            ),
                            title: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              '${item.artist} · ${item.album} (${item.sourceName})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.inkSecondary,
                              ),
                            ),
                            trailing: IconButton(
                              tooltip: '下载并入库',
                              color: AppTheme.cinnabarRed,
                              icon: const Icon(Icons.download_rounded),
                              onPressed: () {
                                ref
                                    .read(downloadQueueProvider.notifier)
                                    .enqueueOnlineDownload(item);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('已加入下载队列：${item.title}'),
                                  ),
                                );
                              },
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),

          // Tab 2: AI Scraper Center
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.auto_fix_high_rounded,
                            color: AppTheme.cinnabarRed,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              '灵枢 AI · 无损旁挂刮削',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: aiConfig.isReady
                                  ? AppTheme.jadeTeal.withValues(alpha: 0.15)
                                  : AppTheme.xuanPaperDeep,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              aiConfig.isReady ? 'AI Skill 已激活' : '基础模式',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: aiConfig.isReady
                                    ? AppTheme.jadeTeal
                                    : AppTheme.inkSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        '开启灵枢 AI 后，刮削将自动启用「智能洗名 Skill」精准识别杂乱文件名，再联动高清封面与同步词卷（可选 AI 双语翻译），并以 .lrc / .info.json / .jpg 旁挂写回 WebDAV，绝不损伤原无损音轨。',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.55,
                          color: AppTheme.inkSecondary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          _statBox('藏曲总数', '${library.tracks.length}'),
                          const SizedBox(width: 10),
                          _statBox('待补全/缺词', '$unscrapedCount'),
                        ],
                      ),
                      if (_scrapeProgressText.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text(
                          _scrapeProgressText,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.jadeTeal,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed:
                              _batchScraping ? null : _batchScrapeUnscraped,
                          icon: _batchScraping
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.auto_awesome_rounded),
                          label: Text(
                            _batchScraping ? '正在批量刮削...' : '一键批量刮削缺失项',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.queue_music_rounded,
                            color: AppTheme.antiqueGold,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '灵枢 AI · 自动分卷建单 Skill',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        '根据已扫描的全部曲库，自动识别曲风与语种，归纳生成「古风雅韵」「华语流行」「国语经典」等专属歌单，生成后可在「曲库 → AI 歌单」中直接播放。',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.55,
                          color: AppTheme.inkSecondary,
                        ),
                      ),
                      if (playlistsState.progressText.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          playlistsState.progressText,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.jadeTeal,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      if (playlistsState.errorMessage != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          playlistsState.errorMessage!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.cinnabarRed,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: playlistsState.isGenerating
                              ? null
                              : () => ref
                                  .read(playlistsProvider.notifier)
                                  .generateWithAi(
                                    customHint: '古风、流行、国语、经典',
                                  ),
                          icon: playlistsState.isGenerating
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.auto_awesome_mosaic_rounded),
                          label: Text(
                            playlistsState.isGenerating
                                ? '灵枢 AI 正在分卷建单...'
                                : '一键 AI 自动构建分类歌单',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statBox(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
        decoration: BoxDecoration(
          color: AppTheme.xuanPaperBg,
          border: Border.all(color: AppTheme.inkBorder),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppTheme.inkPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.inkSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _statusLabel(DownloadTaskItem item) {
    switch (item.status) {
      case DownloadStatus.queued:
        return '候命中';
      case DownloadStatus.downloading:
        return '下载中 ${(item.progress * 100).toStringAsFixed(0)}%';
      case DownloadStatus.uploadingToNas:
        return '回传 WebDAV...';
      case DownloadStatus.completed:
        return item.message ?? '已完成';
      case DownloadStatus.failed:
        return '失败';
    }
  }
}
