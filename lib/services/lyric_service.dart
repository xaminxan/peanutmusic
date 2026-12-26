import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/models/lyric_model.dart';
import '../core/models/track.dart';
import '../core/models/webdav_config.dart';
import 'webdav_service.dart';

class LyricService {
  final WebDavService _webDavService;
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );

  LyricService(this._webDavService);

  /// Auto-adapt lyrics pipeline:
  /// 1. WebDAV sidecar .lrc
  /// 2. Local cached .lrc
  /// 3. Online LRCLIB auto-match (+ optional write-back to WebDAV)
  Future<LyricDocument> loadLyricsForTrack(
    Track track,
    WebDavConfig config, {
    bool allowOnlineFallback = true,
  }) async {
    // 1. WebDAV sidecar .lrc
    if (config.isValid &&
        track.lyricRemotePath != null &&
        track.lyricRemotePath!.isNotEmpty) {
      final raw = await _webDavService.readTextFile(
        config,
        track.lyricRemotePath!,
      );
      if (raw != null && raw.trim().isNotEmpty) {
        await _saveLocalCache(track.id, raw);
        return parseLrc(raw, source: LyricSource.webdavSidecar);
      }
    }

    // 2. Local cache
    final cached = await _readLocalCache(track.id);
    if (cached != null && cached.trim().isNotEmpty) {
      return parseLrc(cached, source: LyricSource.localCache);
    }

    // 3. Online auto-adaptation via LRCLIB (free, no key required)
    if (allowOnlineFallback) {
      final onlineRaw = await fetchOnlineLyrics(
        title: track.title,
        artist: track.artist,
        album: track.album,
      );
      if (onlineRaw != null && onlineRaw.trim().isNotEmpty) {
        await _saveLocalCache(track.id, onlineRaw);
        if (config.isValid && config.autoWriteSidecarOnScrape) {
          final lrcRemotePath = _deriveSidecarPath(track.remotePath, '.lrc');
          await _webDavService.uploadTextFile(config, lrcRemotePath, onlineRaw);
        }
        return parseLrc(onlineRaw, source: LyricSource.onlineScraped);
      }
    }

    return const LyricDocument(source: LyricSource.none);
  }

  Future<String?> fetchOnlineLyrics({
    required String title,
    required String artist,
    String? album,
  }) async {
    try {
      final cleanArtist = artist == '未知歌手' ? '' : artist;
      final queryParams = <String, dynamic>{
        'track_name': title,
        if (cleanArtist.isNotEmpty) 'artist_name': cleanArtist,
      };
      final resp = await _dio.get<dynamic>(
        'https://lrclib.net/api/search',
        queryParameters: queryParams,
      );
      if (resp.statusCode == 200 && resp.data is List) {
        final list = resp.data as List<dynamic>;
        if (list.isEmpty) return null;

        // Prefer syncedLyrics over plainLyrics.
        for (final item in list) {
          if (item is Map<String, dynamic>) {
            final synced = item['syncedLyrics'] as String?;
            if (synced != null && synced.trim().isNotEmpty) {
              return synced;
            }
          }
        }
        for (final item in list) {
          if (item is Map<String, dynamic>) {
            final plain = item['plainLyrics'] as String?;
            if (plain != null && plain.trim().isNotEmpty) {
              return plain;
            }
          }
        }
      }
    } catch (_) {
      // Network unavailable or LRCLIB timeout.
    }
    return null;
  }

  /// Parse standard LRC with multi-timestamp support, [offset:ms],
  /// bilingual translation merging (same timestamp), and plain-text fallback.
  static LyricDocument parseLrc(
    String rawText, {
    LyricSource source = LyricSource.localCache,
  }) {
    final normalized = rawText.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final rawLines = normalized.split('\n');

    final timeTagRegex = RegExp(r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');
    final offsetRegex = RegExp(r'\[offset:\s*([+-]?\d+)\s*\]', caseSensitive: false);

    int offsetMs = 0;
    final parsedEntries = <({Duration time, String text})>[];
    final plainLines = <String>[];

    for (final line in rawLines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;

      final offsetMatch = offsetRegex.firstMatch(trimmed);
      if (offsetMatch != null) {
        offsetMs = int.tryParse(offsetMatch.group(1) ?? '0') ?? 0;
        continue;
      }

      final matches = timeTagRegex.allMatches(trimmed).toList();
      if (matches.isEmpty) {
        // Ignore metadata tags like [ar:...], [ti:...], [al:...], [by:...]
        if (!RegExp(r'^\[[a-zA-Z]+:.*\]$').hasMatch(trimmed)) {
          plainLines.add(trimmed);
        }
        continue;
      }

      final lyricText = trimmed.replaceAll(timeTagRegex, '').trim();
      if (lyricText.isEmpty) continue;

      for (final m in matches) {
        final minutes = int.tryParse(m.group(1) ?? '0') ?? 0;
        final seconds = int.tryParse(m.group(2) ?? '0') ?? 0;
        final fracStr = m.group(3) ?? '0';
        int millis = 0;
        if (fracStr.length == 1) {
          millis = (int.tryParse(fracStr) ?? 0) * 100;
        } else if (fracStr.length == 2) {
          millis = (int.tryParse(fracStr) ?? 0) * 10;
        } else {
          millis = int.tryParse(fracStr.substring(0, 3)) ?? 0;
        }
        parsedEntries.add((
          time: Duration(minutes: minutes, seconds: seconds, milliseconds: millis),
          text: lyricText,
        ));
      }
    }

    if (parsedEntries.isEmpty) {
      if (plainLines.isEmpty) {
        return LyricDocument(source: LyricSource.none);
      }
      return LyricDocument(
        lines: [
          for (var i = 0; i < plainLines.length; i++)
            LyricLine(time: Duration(seconds: i * 4), text: plainLines[i]),
        ],
        source: source,
        isSynced: false,
      );
    }

    parsedEntries.sort((a, b) => a.time.compareTo(b.time));

    // Merge identical timestamps as bilingual (original + translation).
    final merged = <LyricLine>[];
    for (final entry in parsedEntries) {
      if (merged.isNotEmpty &&
          (merged.last.time - entry.time).abs().inMilliseconds <= 50) {
        final prev = merged.removeLast();
        merged.add(prev.copyWith(translation: entry.text));
      } else {
        merged.add(LyricLine(time: entry.time, text: entry.text));
      }
    }

    return LyricDocument(
      lines: merged,
      source: source,
      isSynced: true,
      offsetMs: offsetMs,
      rawLrc: rawText,
    );
  }

  /// Find active lyric line index for current playback position.
  static int findActiveIndex(
    LyricDocument doc,
    Duration position,
    int userOffsetMs,
  ) {
    if (doc.lines.isEmpty || !doc.isSynced) return 0;
    final adjustedMs = position.inMilliseconds + doc.offsetMs + userOffsetMs;
    int low = 0;
    int high = doc.lines.length - 1;
    int result = 0;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (doc.lines[mid].time.inMilliseconds <= adjustedMs) {
        result = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return result;
  }

  Future<File> _cacheFile(String trackId) async {
    final dir = await getApplicationDocumentsDirectory();
    return File(p.join(dir.path, 'lyrics', '$trackId.lrc'));
  }

  Future<void> _saveLocalCache(String trackId, String content) async {
    final file = await _cacheFile(trackId);
    await file.parent.create(recursive: true);
    await file.writeAsString(content);
  }

  Future<String?> _readLocalCache(String trackId) async {
    final file = await _cacheFile(trackId);
    if (await file.exists()) {
      return file.readAsString();
    }
    return null;
  }

  String _deriveSidecarPath(String remoteAudioPath, String newExt) {
    final dir = p.posix.dirname(remoteAudioPath);
    final stem = p.posix.basenameWithoutExtension(remoteAudioPath);
    return p.posix.join(dir, '$stem$newExt');
  }
}
