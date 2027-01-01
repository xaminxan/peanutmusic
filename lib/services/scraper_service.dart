import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/painting.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/models/ai_config.dart';
import '../core/models/track.dart';
import '../core/models/webdav_config.dart';
import 'ai_skill_service.dart';
import 'lyric_service.dart';
import 'webdav_service.dart';

class ScrapeResult {
  final Track updatedTrack;
  final bool metadataMatched;
  final bool lyricMatched;
  final bool aiUsed;
  final bool wroteSidecarToWebDav;
  final String summary;

  const ScrapeResult({
    required this.updatedTrack,
    required this.metadataMatched,
    required this.lyricMatched,
    required this.aiUsed,
    required this.wroteSidecarToWebDav,
    required this.summary,
  });
}

class ScraperService {
  final WebDavService _webDavService;
  final LyricService _lyricService;
  final AiSkillService _aiSkillService;
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );

  ScraperService(
    this._webDavService,
    this._lyricService,
    this._aiSkillService,
  );

  /// Scrape metadata + HD cover + synced lyrics, optionally powered by
  /// 灵枢 AI Skill (smart filename cleaning & bilingual lyric translation).
  Future<ScrapeResult> scrapeTrack(
    Track track,
    WebDavConfig config, {
    AiConfig aiConfig = const AiConfig(),
  }) async {
    var updated = track;
    var metaMatched = false;
    var lyricMatched = false;
    var aiUsed = false;
    var wroteSidecar = false;

    var keyword = track.artist == '未知歌手'
        ? track.title
        : '${track.title} ${track.artist}';

    // 0. AI Skill: clean messy NAS filenames before querying online APIs
    if (aiConfig.isReady && aiConfig.useAiForScraping) {
      final cleaned =
          await _aiSkillService.cleanMetadataSkill(aiConfig, updated);
      if (cleaned != null) {
        aiUsed = true;
        updated = updated.copyWith(
          title: cleaned.title,
          artist: cleaned.artist,
          album: cleaned.album,
        );
        keyword = cleaned.searchQuery;
      }
    }

    // 1. Metadata & HD cover art via iTunes Search API
    try {
      final resp = await _dio.get<dynamic>(
        'https://itunes.apple.com/search',
        queryParameters: {
          'term': keyword,
          'media': 'music',
          'entity': 'song',
          'limit': 5,
        },
      );
      final data = resp.data is String
          ? jsonDecode(resp.data as String)
          : resp.data;
      if (data is Map<String, dynamic>) {
        final results = data['results'] as List<dynamic>? ?? const [];
        if (results.isNotEmpty) {
          final first = results.first as Map<String, dynamic>;
          final title = (first['trackName'] as String?)?.trim();
          final artist = (first['artistName'] as String?)?.trim();
          final album = (first['collectionName'] as String?)?.trim();
          final art100 = first['artworkUrl100'] as String?;
          final art600 = art100?.replaceAll('100x100bb', '600x600bb');

          updated = updated.copyWith(
            title: (title != null && title.isNotEmpty) ? title : updated.title,
            artist:
                (artist != null && artist.isNotEmpty) ? artist : updated.artist,
            album: (album != null && album.isNotEmpty) ? album : updated.album,
            coverUrl: art600 ?? updated.coverUrl,
            isScraped: true,
            updatedAt: DateTime.now().millisecondsSinceEpoch,
          );
          metaMatched = true;
        }
      }
    } catch (_) {}

    // 2. Synced lyrics via LRCLIB (duration-aware matching)
    var lrc = await _lyricService.fetchOnlineLyrics(
      title: updated.title,
      artist: updated.artist,
      album: updated.album,
      durationSec:
          updated.durationMs > 0 ? (updated.durationMs / 1000).round() : null,
    );
    if (lrc != null && lrc.trim().isNotEmpty) {
      lyricMatched = true;
      // Optional AI bilingual translation skill
      if (aiConfig.isReady && aiConfig.autoTranslateForeignLyrics) {
        try {
          lrc = await _aiSkillService.translateLyricsSkill(aiConfig, lrc);
          aiUsed = true;
        } catch (_) {}
      }
    }

    // 3. Write sidecar files back to fnOS WebDAV (safe, non-destructive)
    if (config.isValid && config.autoWriteSidecarOnScrape) {
      final dir = p.posix.dirname(updated.remotePath);
      final stem = p.posix.basenameWithoutExtension(updated.remotePath);

      if (lrc != null && lrc.trim().isNotEmpty) {
        final lrcPath = p.posix.join(dir, '$stem.lrc');
        final ok = await _webDavService.uploadTextFile(config, lrcPath, lrc);
        if (ok) {
          wroteSidecar = true;
          updated = updated.copyWith(lyricRemotePath: lrcPath);
        }
      }

      if (metaMatched || aiUsed) {
        final infoPath = p.posix.join(dir, '$stem.info.json');
        final payload = jsonEncode({
          'title': updated.title,
          'artist': updated.artist,
          'album': updated.album,
          'coverUrl': updated.coverUrl,
          'aiEnhanced': aiUsed,
          'scrapedAt': DateTime.now().toIso8601String(),
        });
        final ok = await _webDavService.uploadTextFile(
          config,
          infoPath,
          payload,
        );
        if (ok) wroteSidecar = true;

        if (updated.coverUrl != null && updated.coverUrl!.isNotEmpty) {
          try {
            final imgResp = await _dio.get<List<int>>(
              updated.coverUrl!,
              options: Options(responseType: ResponseType.bytes),
            );
            if (imgResp.statusCode == 200 &&
                imgResp.data != null &&
                imgResp.data!.length > 512) {
              // 1. Save directly to local app cover store for instant UI & lockscreen refresh
              try {
                final docsDir = await getApplicationDocumentsDirectory();
                final coverDir = Directory(p.join(docsDir.path, 'covers'));
                if (!await coverDir.exists()) {
                  await coverDir.create(recursive: true);
                }
                final localCover = File(p.join(coverDir.path, '${updated.id}.jpg'));
                await localCover.writeAsBytes(imgResp.data!, flush: true);
                try {
                  await FileImage(localCover).evict();
                } catch (_) {}
                updated = updated.copyWith(
                  localCoverPath: localCover.path,
                  updatedAt: DateTime.now().millisecondsSinceEpoch,
                );
              } catch (_) {}

              // 2. Also write sidecar <stem>.jpg back to WebDAV
              final coverPath = p.posix.join(dir, '$stem.jpg');
              final imgOk = await _webDavService.uploadBytes(
                config,
                coverPath,
                imgResp.data!,
                contentType: 'image/jpeg',
              );
              if (imgOk) {
                updated = updated.copyWith(
                  coverRemotePath: coverPath,
                  updatedAt: DateTime.now().millisecondsSinceEpoch,
                );
              }
            }
          } catch (_) {}
        }
      }
    }

    final parts = <String>[
      if (aiUsed) '灵枢 AI 增强',
      if (metaMatched) '元数据/封面',
      if (lyricMatched) '同步歌词',
      if (wroteSidecar) '已写回 WebDAV',
    ];
    final summary = parts.isEmpty ? '未匹配到在线信息' : '刮削完成：${parts.join(' + ')}';

    return ScrapeResult(
      updatedTrack: updated,
      metadataMatched: metaMatched,
      lyricMatched: lyricMatched,
      aiUsed: aiUsed,
      wroteSidecarToWebDav: wroteSidecar,
      summary: summary,
    );
  }
}
