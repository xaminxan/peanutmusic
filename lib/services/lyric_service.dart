import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/models/lyric_model.dart';
import '../core/models/track.dart';
import '../core/models/webdav_config.dart';
import 'webdav_service.dart';

class LyricCandidate {
  final String trackName;
  final String artistName;
  final String albumName;
  final int durationSec;
  final String sourceName;
  final String? syncedLyrics;
  final String? plainLyrics;
  final int score;

  const LyricCandidate({
    required this.trackName,
    required this.artistName,
    required this.albumName,
    required this.durationSec,
    this.sourceName = 'LRCLIB',
    this.syncedLyrics,
    this.plainLyrics,
    required this.score,
  });

  bool get hasSynced => syncedLyrics != null && syncedLyrics!.trim().isNotEmpty;
  String get bestLyrics => hasSynced ? syncedLyrics! : (plainLyrics ?? '');

  String get formattedDuration {
    if (durationSec <= 0) return '--:--';
    final m = durationSec ~/ 60;
    final s = durationSec % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
}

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

    // 3. Online auto-adaptation via LRCLIB (free, duration-scored)
    if (allowOnlineFallback) {
      final durSec =
          track.durationMs > 0 ? (track.durationMs / 1000).round() : null;
      final onlineRaw = await fetchOnlineLyrics(
        title: track.title,
        artist: track.artist,
        album: track.album,
        durationSec: durSec,
      );
      if (onlineRaw != null && onlineRaw.trim().isNotEmpty) {
        await saveLyricsForTrack(track, onlineRaw, config);
        return parseLrc(onlineRaw, source: LyricSource.onlineScraped);
      }
    }

    return const LyricDocument(source: LyricSource.none);
  }

  /// Persist lyrics to local cache and optionally write sidecar .lrc to WebDAV.
  Future<void> saveLyricsForTrack(
    Track track,
    String rawLrc,
    WebDavConfig config,
  ) async {
    await _saveLocalCache(track.id, rawLrc);
    if (config.isValid &&
        config.autoWriteSidecarOnScrape &&
        !track.remotePath.startsWith('subsonic://')) {
      final lrcRemotePath = _deriveSidecarPath(track.remotePath, '.lrc');
      await _webDavService.uploadTextFile(config, lrcRemotePath, rawLrc);
    }
  }

  /// Check whether a loaded lyric document looks missing, unsynced, truncated,
  /// or clearly mismatched in duration against the real audio length.
  static bool isLyricSuspicious(
    LyricDocument doc, {
    int? audioDurationMs,
  }) {
    if (doc.isEmpty) return true;
    if (!doc.isSynced) return true;
    if (doc.lines.length < 4) return true;

    if (audioDurationMs != null && audioDurationMs >= 30000) {
      final lastLineMs = doc.lines.last.time.inMilliseconds;
      // Lyrics extend > 15s beyond the actual audio track -> wrong version
      if (lastLineMs > audioDurationMs + 15000) return true;
      // Lyrics stop abnormally early with very few lines -> truncated/wrong
      if (lastLineMs < (audioDurationMs * 0.25).round() &&
          doc.lines.length < 10) {
        return true;
      }
    }
    return false;
  }

  /// Score a LRCLIB candidate based on synced availability, duration match,
  /// title similarity, and artist similarity.
  static int scoreCandidate({
    required String candidateTitle,
    required String candidateArtist,
    required int candidateDurationSec,
    required bool hasSynced,
    required String queryTitle,
    required String queryArtist,
    int? targetDurationSec,
  }) {
    var score = hasSynced ? 40 : 5;

    final qt = queryTitle.trim().toLowerCase();
    final qa = queryArtist.trim().toLowerCase();
    final ct = candidateTitle.trim().toLowerCase();
    final ca = candidateArtist.trim().toLowerCase();

    if (qt.isNotEmpty) {
      if (ct == qt) {
        score += 30;
      } else if (ct.contains(qt) || qt.contains(ct)) {
        score += 15;
      }
    }
    if (qa.isNotEmpty && qa != '未知歌手') {
      if (ca == qa) {
        score += 25;
      } else if (ca.contains(qa) || qa.contains(ca)) {
        score += 12;
      } else {
        score -= 10;
      }
    }

    if (targetDurationSec != null &&
        targetDurationSec > 10 &&
        candidateDurationSec > 10) {
      final diff = (candidateDurationSec - targetDurationSec).abs();
      if (diff <= 2) {
        score += 50;
      } else if (diff <= 5) {
        score += 35;
      } else if (diff <= 10) {
        score += 15;
      } else if (diff <= 20) {
        score -= 10;
      } else {
        score -= 45;
      }
    }

    return score;
  }

  /// Decode Kugou base64-encoded UTF-8 LRC (stripping optional UTF-8 BOM).
  static String decodeKugouBase64Lrc(String b64) {
    final bytes = base64Decode(b64.trim());
    var text = utf8.decode(bytes, allowMalformed: true);
    if (text.startsWith('\uFEFF')) {
      text = text.substring(1);
    }
    return text.trim();
  }

  Future<List<LyricCandidate>> searchOnlineCandidates({
    required String title,
    required String artist,
    int? durationSec,
  }) async {
    // If artist is unknown and title still contains "Artist-Title", split it cleanly
    var qTitle = title.trim();
    var qArtist = artist == '未知歌手' ? '' : artist.trim();
    if (qArtist.isEmpty) {
      final parsed = Track.parseFileName(qTitle);
      if (parsed.artist != '未知歌手') {
        qTitle = parsed.title;
        qArtist = parsed.artist;
      }
    }

    // Query LRCLIB, Kugou, and NetEase in parallel for high Chinese + Global hit rate
    final results = await Future.wait<List<LyricCandidate>>([
      _searchLrclib(qTitle, qArtist, durationSec),
      _searchKugou(qTitle, qArtist, durationSec),
      _searchNetEase(qTitle, qArtist, durationSec),
    ]);

    final combined = <LyricCandidate>[
      ...results[0],
      ...results[1],
      ...results[2],
    ];
    combined.sort((a, b) => b.score.compareTo(a.score));
    return combined;
  }

  Future<List<LyricCandidate>> _searchLrclib(
    String qTitle,
    String qArtist,
    int? durationSec,
  ) async {
    try {
      Future<List<dynamic>> query(Map<String, dynamic> params) async {
        final resp = await _dio.get<dynamic>(
          'https://lrclib.net/api/search',
          queryParameters: params,
        );
        if (resp.statusCode == 200 && resp.data is List) {
          return resp.data as List<dynamic>;
        }
        return const [];
      }

      var list = await query({
        'track_name': qTitle,
        if (qArtist.isNotEmpty) 'artist_name': qArtist,
      });

      // Relaxed fallback query if strict artist+track search returns empty
      if (list.isEmpty) {
        final combinedQ =
            qArtist.isNotEmpty ? '$qTitle $qArtist' : qTitle;
        list = await query({'q': combinedQ});
      }

      final candidates = <LyricCandidate>[];
      for (final item in list) {
        if (item is! Map<String, dynamic>) continue;
        final synced = item['syncedLyrics'] as String?;
        final plain = item['plainLyrics'] as String?;
        final hasSynced = synced != null && synced.trim().isNotEmpty;
        final hasPlain = plain != null && plain.trim().isNotEmpty;
        if (!hasSynced && !hasPlain) continue;

        final cTitle = (item['trackName'] ?? '').toString();
        final cArtist = (item['artistName'] ?? '').toString();
        final cAlbum = (item['albumName'] ?? '').toString();
        final cDur = (item['duration'] as num?)?.round() ?? 0;

        candidates.add(
          LyricCandidate(
            trackName: cTitle,
            artistName: cArtist,
            albumName: cAlbum,
            durationSec: cDur,
            sourceName: 'LRCLIB',
            syncedLyrics: hasSynced ? synced : null,
            plainLyrics: hasPlain ? plain : null,
            score: scoreCandidate(
              candidateTitle: cTitle,
              candidateArtist: cArtist,
              candidateDurationSec: cDur,
              hasSynced: hasSynced,
              queryTitle: qTitle,
              queryArtist: qArtist,
              targetDurationSec: durationSec,
            ),
          ),
        );
      }
      return candidates;
    } catch (_) {
      return const [];
    }
  }

  Future<List<LyricCandidate>> _searchKugou(
    String qTitle,
    String qArtist,
    int? durationSec,
  ) async {
    try {
      final keyword = qArtist.isNotEmpty ? '$qArtist $qTitle' : qTitle;
      final resp = await _dio.get<dynamic>(
        'https://lyrics.kugou.com/search',
        queryParameters: {
          'ver': '1',
          'man': 'yes',
          'client': 'pc',
          'keyword': keyword,
          if (durationSec != null && durationSec > 0)
            'duration': '${durationSec * 1000}',
        },
        options: Options(
          headers: const {'User-Agent': 'Mozilla/5.0'},
          receiveTimeout: const Duration(seconds: 8),
        ),
      );
      final data =
          resp.data is String ? jsonDecode(resp.data as String) : resp.data;
      if (data is! Map<String, dynamic>) return const [];
      final rawList = data['candidates'] as List<dynamic>? ?? const [];
      if (rawList.isEmpty) return const [];

      final out = <LyricCandidate>[];
      // Download top 3 Kugou candidates
      for (final item in rawList.take(3)) {
        if (item is! Map<String, dynamic>) continue;
        final id = (item['id'] ?? '').toString();
        final accessKey = (item['accesskey'] ?? '').toString();
        if (id.isEmpty || accessKey.isEmpty) continue;

        try {
          final dlResp = await _dio.get<dynamic>(
            'https://lyrics.kugou.com/download',
            queryParameters: {
              'ver': '1',
              'client': 'pc',
              'id': id,
              'accesskey': accessKey,
              'fmt': 'lrc',
              'charset': 'utf8',
            },
            options: Options(
              headers: const {'User-Agent': 'Mozilla/5.0'},
              receiveTimeout: const Duration(seconds: 8),
            ),
          );
          final dlData = dlResp.data is String
              ? jsonDecode(dlResp.data as String)
              : dlResp.data;
          if (dlData is! Map<String, dynamic>) continue;
          final contentB64 = dlData['content']?.toString() ?? '';
          if (contentB64.isEmpty) continue;

          final lrc = decodeKugouBase64Lrc(contentB64);
          if (lrc.isEmpty) continue;

          final cTitle = (item['song'] ?? qTitle).toString();
          final cArtist = (item['singer'] ?? qArtist).toString();
          final cDur = (((item['duration'] as num?)?.toInt() ?? 0) / 1000).round();
          final doc = parseLrc(lrc);
          final hasSynced = doc.isSynced && doc.lines.length >= 3;

          out.add(
            LyricCandidate(
              trackName: cTitle,
              artistName: cArtist,
              albumName: '',
              durationSec: cDur,
              sourceName: '酷狗',
              syncedLyrics: hasSynced ? lrc : null,
              plainLyrics: hasSynced ? null : lrc,
              score: scoreCandidate(
                candidateTitle: cTitle,
                candidateArtist: cArtist,
                candidateDurationSec: cDur,
                hasSynced: hasSynced,
                queryTitle: qTitle,
                queryArtist: qArtist,
                targetDurationSec: durationSec,
              ),
            ),
          );
        } catch (_) {}
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  Future<List<LyricCandidate>> _searchNetEase(
    String qTitle,
    String qArtist,
    int? durationSec,
  ) async {
    try {
      final keyword = qArtist.isNotEmpty ? '$qTitle $qArtist' : qTitle;
      const headers = {
        'Referer': 'https://music.163.com/',
        'User-Agent': 'Mozilla/5.0',
      };
      final resp = await _dio.get<dynamic>(
        'https://music.163.com/api/search/get/web',
        queryParameters: {
          's': keyword,
          'type': '1',
          'limit': '4',
        },
        options: Options(
          headers: headers,
          sendTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
        ),
      );
      final data =
          resp.data is String ? jsonDecode(resp.data as String) : resp.data;
      if (data is! Map<String, dynamic>) return const [];
      final result = data['result'] as Map<String, dynamic>?;
      final songs = result?['songs'] as List<dynamic>? ?? const [];
      if (songs.isEmpty) return const [];

      final out = <LyricCandidate>[];
      for (final s in songs.take(2)) {
        if (s is! Map<String, dynamic>) continue;
        final songId = s['id'];
        if (songId == null) continue;
        try {
          final lyResp = await _dio.get<dynamic>(
            'https://music.163.com/api/song/lyric',
            queryParameters: {'id': '$songId', 'lv': '1', 'tv': '1'},
            options: Options(
              headers: headers,
              receiveTimeout: const Duration(seconds: 8),
            ),
          );
          final lyData = lyResp.data is String
              ? jsonDecode(lyResp.data as String)
              : lyResp.data;
          if (lyData is! Map<String, dynamic>) continue;
          final rawLrc =
              (lyData['lrc'] as Map<String, dynamic>?)?['lyric']?.toString() ??
                  '';
          final rawTrans =
              (lyData['tlyric'] as Map<String, dynamic>?)?['lyric']
                      ?.toString() ??
                  '';
          if (rawLrc.trim().isEmpty) continue;

          final mergedLrc = rawTrans.trim().isNotEmpty
              ? '$rawLrc\n$rawTrans'
              : rawLrc;
          final cTitle = (s['name'] ?? qTitle).toString();
          final artists = s['artists'] as List<dynamic>? ?? const [];
          final cArtist = artists.isNotEmpty && artists.first is Map
              ? ((artists.first as Map)['name'] ?? '').toString()
              : qArtist;
          final cAlbum =
              (s['album'] is Map ? (s['album'] as Map)['name'] : '')?.toString() ??
                  '';
          final cDur = (((s['duration'] as num?)?.toInt() ?? 0) / 1000).round();
          final doc = parseLrc(mergedLrc);
          final hasSynced = doc.isSynced && doc.lines.length >= 3;

          out.add(
            LyricCandidate(
              trackName: cTitle,
              artistName: cArtist,
              albumName: cAlbum,
              durationSec: cDur,
              sourceName: '网易云',
              syncedLyrics: hasSynced ? mergedLrc : null,
              plainLyrics: hasSynced ? null : mergedLrc,
              score: scoreCandidate(
                candidateTitle: cTitle,
                candidateArtist: cArtist,
                candidateDurationSec: cDur,
                hasSynced: hasSynced,
                queryTitle: qTitle,
                queryArtist: qArtist,
                targetDurationSec: durationSec,
              ),
            ),
          );
        } catch (_) {}
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  Future<String?> fetchOnlineLyrics({
    required String title,
    required String artist,
    String? album,
    int? durationSec,
  }) async {
    final candidates = await searchOnlineCandidates(
      title: title,
      artist: artist,
      durationSec: durationSec,
    );
    if (candidates.isEmpty) return null;
    final best = candidates.first;
    // Reject severely mismatched duration candidates when we know real audio duration
    if (durationSec != null && durationSec > 20 && best.score < 10) {
      return null;
    }
    return best.bestLyrics;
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
