import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/models/track.dart';
import '../core/models/webdav_config.dart';

class AudioCacheStats {
  final int fileCount;
  final int totalBytes;

  const AudioCacheStats({
    required this.fileCount,
    required this.totalBytes,
  });

  String get formattedSize {
    if (totalBytes < 1024 * 1024) {
      return '${(totalBytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

/// 边听边缓存（LRU 自动淘汰，默认上限 1 GB）
class AudioCacheService {
  static const int defaultMaxBytes = 1024 * 1024 * 1024; // 1 GB

  final Set<String> _inFlight = {};
  final Set<String> _coverInFlight = {};
  Directory? _cacheDir;
  Directory? _coverDir;

  Future<Directory> _getDir() async {
    if (_cacheDir != null && await _cacheDir!.exists()) {
      return _cacheDir!;
    }
    final temp = await getTemporaryDirectory();
    final dir = Directory(p.join(temp.path, 'peanut_audio_cache'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _cacheDir = dir;
    return dir;
  }

  Future<Directory> _getCoverDir() async {
    if (_coverDir != null && await _coverDir!.exists()) {
      return _coverDir!;
    }
    final temp = await getTemporaryDirectory();
    final dir = Directory(p.join(temp.path, 'peanut_cover_cache'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _coverDir = dir;
    return dir;
  }

  String? getCachedCoverPathSync(Track track) {
    final dir = _coverDir;
    if (dir == null) return null;
    final f = File(p.join(dir.path, '${track.id}.jpg'));
    if (f.existsSync() && f.lengthSync() > 1024) {
      return f.path;
    }
    return null;
  }

  /// Download private WebDAV cover art to local cache so Android lockscreen/car audio can display it.
  void cacheCoverInBackground(Track track, WebDavConfig config) {
    if (track.coverRemotePath == null ||
        track.coverRemotePath!.trim().isEmpty ||
        !config.isValid) {
      return;
    }
    if (_coverInFlight.contains(track.id)) return;
    _coverInFlight.add(track.id);

    unawaited(() async {
      try {
        final dir = await _getCoverDir();
        final target = File(p.join(dir.path, '${track.id}.jpg'));
        if (await target.exists() && await target.length() > 1024) return;

        final dio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 30),
            followRedirects: true,
            validateStatus: (_) => true,
          ),
        );
        if (config.allowBadCertificate) {
          dio.httpClientAdapter = IOHttpClientAdapter(
            createHttpClient: () {
              final client = HttpClient();
              client.badCertificateCallback = (cert, host, port) => true;
              return client;
            },
          );
        }
        final url = config.buildUrl(track.coverRemotePath!);
        final resp = await dio.download(
          url,
          '${target.path}.part',
          options: Options(headers: config.authHeaders),
        );
        final tmp = File('${target.path}.part');
        if (resp.statusCode == 200 &&
            await tmp.exists() &&
            await tmp.length() > 1024) {
          if (await target.exists()) await target.delete();
          await tmp.rename(target.path);
        } else if (await tmp.exists()) {
          await tmp.delete();
        }
      } catch (_) {
      } finally {
        _coverInFlight.remove(track.id);
      }
    }());
  }

  String _fileNameFor(Track track) {
    final ext = p.extension(track.remotePath).toLowerCase();
    final safeExt = ext.isNotEmpty && ext.length <= 6 ? ext : '.mp3';
    return '${track.id}$safeExt';
  }

  /// Synchronously check if a cached copy already exists (touch mtime if needed).
  String? getCachedPathSync(Track track) {
    final dir = _cacheDir;
    if (dir == null) return null;
    final f = File(p.join(dir.path, _fileNameFor(track)));
    if (f.existsSync() && f.lengthSync() > 16 * 1024) {
      return f.path;
    }
    return null;
  }

  Future<String?> getCachedPath(Track track) async {
    final dir = await _getDir();
    final f = File(p.join(dir.path, _fileNameFor(track)));
    if (await f.exists() && await f.length() > 16 * 1024) {
      // Touch modified time for LRU freshness
      try {
        await f.setLastModified(DateTime.now());
      } catch (_) {}
      return f.path;
    }
    return null;
  }

  /// Pre-initialize cache dirs so sync lookups work immediately.
  Future<void> warmUp() async {
    await _getDir();
    await _getCoverDir();
  }

  /// Download track into LRU audio cache in the background without blocking playback.
  void cacheTrackInBackground(
    Track track,
    WebDavConfig config, {
    int maxBytes = defaultMaxBytes,
  }) {
    if (track.isDownloaded || !config.isValid) return;
    if (_inFlight.contains(track.id)) return;
    _inFlight.add(track.id);

    unawaited(() async {
      try {
        final existing = await getCachedPath(track);
        if (existing != null) return;

        final dir = await _getDir();
        final targetPath = p.join(dir.path, _fileNameFor(track));
        final tmpPath = '$targetPath.part';

        final dio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 20),
            receiveTimeout: const Duration(minutes: 5),
            followRedirects: true,
            validateStatus: (_) => true,
          ),
        );
        if (config.allowBadCertificate) {
          dio.httpClientAdapter = IOHttpClientAdapter(
            createHttpClient: () {
              final client = HttpClient();
              client.badCertificateCallback = (cert, host, port) => true;
              return client;
            },
          );
        }

        final url = config.buildUrl(track.remotePath);
        final resp = await dio.download(
          url,
          tmpPath,
          options: Options(headers: config.authHeaders),
        );

        final tmpFile = File(tmpPath);
        if (resp.statusCode == 200 &&
            await tmpFile.exists() &&
            await tmpFile.length() > 16 * 1024) {
          final dest = File(targetPath);
          if (await dest.exists()) await dest.delete();
          await tmpFile.rename(targetPath);
          await evictIfNeeded(maxBytes: maxBytes);
        } else if (await tmpFile.exists()) {
          await tmpFile.delete();
        }
      } catch (_) {
      } finally {
        _inFlight.remove(track.id);
      }
    }());
  }

  Future<void> evictIfNeeded({int maxBytes = defaultMaxBytes}) async {
    final dir = await _getDir();
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => !f.path.endsWith('.part'))
        .toList();

    final entries = <(File, int, DateTime)>[];
    var total = 0;
    for (final f in files) {
      try {
        final stat = await f.stat();
        total += stat.size;
        entries.add((f, stat.size, stat.modified));
      } catch (_) {}
    }

    if (total <= maxBytes) return;
    // Sort oldest modified first (LRU)
    entries.sort((a, b) => a.$3.compareTo(b.$3));
    for (final item in entries) {
      if (total <= (maxBytes * 0.85).round()) break;
      try {
        await item.$1.delete();
        total -= item.$2;
      } catch (_) {}
    }
  }

  Future<AudioCacheStats> getCacheStats() async {
    final dir = await _getDir();
    var count = 0;
    var total = 0;
    for (final entity in dir.listSync()) {
      if (entity is File && !entity.path.endsWith('.part')) {
        try {
          total += await entity.length();
          count++;
        } catch (_) {}
      }
    }
    return AudioCacheStats(fileCount: count, totalBytes: total);
  }

  Future<void> clearCache() async {
    final dir = await _getDir();
    for (final entity in dir.listSync()) {
      if (entity is File) {
        try {
          await entity.delete();
        } catch (_) {}
      }
    }
  }
}
