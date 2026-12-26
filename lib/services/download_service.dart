import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/models/online_source.dart';
import '../core/models/track.dart';
import '../core/models/webdav_config.dart';
import 'lyric_service.dart';
import 'webdav_service.dart';

class DownloadService {
  final WebDavService _webDavService;
  final LyricService _lyricService;
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 60),
    ),
  );

  DownloadService(this._webDavService, this._lyricService);

  Future<List<OnlineTrack>> searchOnline(
    String keyword,
    List<CustomMusicSource> sources,
  ) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return const [];

    final allResults = <OnlineTrack>[];
    for (final src in sources.where((s) => s.enabled)) {
      if (src.searchUrlTemplate.trim().isEmpty) continue;
      try {
        final url = src.searchUrlTemplate
            .replaceAll('{keyword}', Uri.encodeQueryComponent(trimmed));
        final resp = await _dio.get<dynamic>(url);
        final raw = resp.data is String
            ? jsonDecode(resp.data as String)
            : resp.data;

        List<dynamic> list = const [];
        if (raw is List) {
          list = raw;
        } else if (raw is Map<String, dynamic>) {
          final nested = raw[src.resultsField];
          if (nested is List) list = nested;
        }

        for (final item in list) {
          if (item is! Map<String, dynamic>) continue;
          final title = (item[src.titleField] ?? '').toString().trim();
          final artist = (item[src.artistField] ?? '未知歌手').toString().trim();
          final album = (item[src.albumField] ?? '单曲').toString().trim();
          final downloadUrl = item[src.urlField]?.toString();
          var coverUrl = item[src.coverField]?.toString();
          if (coverUrl != null && coverUrl.contains('100x100bb')) {
            coverUrl = coverUrl.replaceAll('100x100bb', '600x600bb');
          }
          if (title.isEmpty) continue;

          final id = md5
              .convert(utf8.encode('${src.id}|$title|$artist|${downloadUrl ?? ''}'))
              .toString();
          allResults.add(
            OnlineTrack(
              id: id,
              title: title,
              artist: artist.isEmpty ? '未知歌手' : artist,
              album: album.isEmpty ? '单曲' : album,
              coverUrl: coverUrl,
              downloadUrl: downloadUrl,
              sourceName: src.name,
              durationMs: (item['trackTimeMillis'] as num?)?.toInt() ?? 0,
              format: _guessFormat(downloadUrl),
            ),
          );
        }
      } catch (_) {
        // Ignore single source failure so other sources still return results.
      }
    }
    return allResults;
  }

  /// Download an existing WebDAV track to local storage for offline playback.
  Future<String> downloadWebDavTrackOffline(
    Track track,
    WebDavConfig config, {
    void Function(double progress)? onProgress,
  }) async {
    final dir = await getApplicationDocumentsDirectory();
    final ext = p.posix.extension(track.remotePath);
    final savePath = p.join(
      dir.path,
      'offline_audio',
      '${track.id}${ext.isEmpty ? '.mp3' : ext}',
    );
    await _webDavService.downloadToFile(
      config,
      track.remotePath,
      savePath,
      onProgress: onProgress,
    );
    return savePath;
  }

  /// Download an online track, auto-fetch lyrics, and optionally upload
  /// directly to fnOS WebDAV `/Downloads` folder.
  Future<Track> downloadOnlineTrack(
    OnlineTrack online,
    WebDavConfig config, {
    void Function(double progress, DownloadStatus status)? onProgress,
  }) async {
    if (online.downloadUrl == null || online.downloadUrl!.isEmpty) {
      throw Exception('该曲目暂无可用下载链接');
    }

    onProgress?.call(0.05, DownloadStatus.downloading);
    final docsDir = await getApplicationDocumentsDirectory();
    final ext = '.${online.format.toLowerCase()}';
    final safeName = _sanitizeFileName('${online.artist} - ${online.title}');
    final localPath = p.join(docsDir.path, 'downloads', '$safeName$ext');
    await File(localPath).parent.create(recursive: true);

    await _dio.download(
      online.downloadUrl!,
      localPath,
      onReceiveProgress: (received, total) {
        if (total > 0) {
          onProgress?.call(
            0.05 + (received / total) * 0.65,
            DownloadStatus.downloading,
          );
        }
      },
    );

    final fileSize = await File(localPath).length();
    var remotePath = '/local_downloads/$safeName$ext';
    var folderPath = '/local_downloads';
    String? lyricRemotePath;

    // Fetch synced lyrics automatically
    final lrc = await _lyricService.fetchOnlineLyrics(
      title: online.title,
      artist: online.artist,
      album: online.album,
    );

    if (config.isValid && config.autoUploadDownloads) {
      onProgress?.call(0.75, DownloadStatus.uploadingToNas);
      final targetDir = p.posix.join(config.normalizedRootPath, 'Downloads');
      await _webDavService.ensureDirectory(config, targetDir);

      final targetAudioPath = p.posix.join(targetDir, '$safeName$ext');
      final bytes = await File(localPath).readAsBytes();
      final uploaded = await _webDavService.uploadBytes(
        config,
        targetAudioPath,
        bytes,
      );
      if (uploaded) {
        remotePath = targetAudioPath;
        folderPath = targetDir;

        if (lrc != null && lrc.trim().isNotEmpty) {
          final targetLrc = p.posix.join(targetDir, '$safeName.lrc');
          final lrcOk =
              await _webDavService.uploadTextFile(config, targetLrc, lrc);
          if (lrcOk) lyricRemotePath = targetLrc;
        }

        final targetInfo = p.posix.join(targetDir, '$safeName.info.json');
        await _webDavService.uploadTextFile(
          config,
          targetInfo,
          jsonEncode({
            'title': online.title,
            'artist': online.artist,
            'album': online.album,
            'coverUrl': online.coverUrl,
            'source': online.sourceName,
          }),
        );
      }
    }

    final trackId = md5.convert(utf8.encode(remotePath)).toString();
    if (lrc != null && lrc.trim().isNotEmpty) {
      final lrcCache = File(p.join(docsDir.path, 'lyrics', '$trackId.lrc'));
      await lrcCache.parent.create(recursive: true);
      await lrcCache.writeAsString(lrc);
    }

    onProgress?.call(1.0, DownloadStatus.completed);
    return Track(
      id: trackId,
      title: online.title,
      artist: online.artist,
      album: online.album,
      remotePath: remotePath,
      folderPath: folderPath,
      fileSize: fileSize,
      format: online.format,
      durationMs: online.durationMs,
      coverUrl: online.coverUrl,
      lyricRemotePath: lyricRemotePath,
      localAudioPath: localPath,
      isScraped: true,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
  }

  String _guessFormat(String? url) {
    if (url == null) return 'MP3';
    final lower = url.toLowerCase();
    if (lower.contains('.flac')) return 'FLAC';
    if (lower.contains('.m4a')) return 'M4A';
    if (lower.contains('.wav')) return 'WAV';
    if (lower.contains('.ogg')) return 'OGG';
    return 'MP3';
  }

  String _sanitizeFileName(String name) {
    return name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
  }
}
