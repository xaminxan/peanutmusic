import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import '../core/models/subsonic_config.dart';
import '../core/models/track.dart';

/// Subsonic / Navidrome / OpenSubsonic 服务端适配
/// 支持秒级曲库拉取、封面直链与移动端可选转码流式播放。
class SubsonicService {
  static const String schemePrefix = 'subsonic://';

  static bool isSubsonicPath(String remotePath) =>
      remotePath.startsWith(schemePrefix);

  static String extractSongId(String remotePath) =>
      remotePath.substring(schemePrefix.length);

  Dio _createDio(SubsonicConfig config) {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 40),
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
    return dio;
  }

  Map<String, dynamic>? _unwrapResponse(dynamic rawData) {
    final decoded = rawData is String ? jsonDecode(rawData) : rawData;
    if (decoded is Map<String, dynamic>) {
      final sub = decoded['subsonic-response'];
      if (sub is Map<String, dynamic>) return sub;
    }
    return null;
  }

  Future<({bool ok, String message})> testConnection(
    SubsonicConfig config,
  ) async {
    if (!config.isValid) {
      return (ok: false, message: '请先开启并填写 Subsonic / Navidrome 地址、用户名与密码');
    }
    final dio = _createDio(config);
    try {
      final resp = await dio.get<dynamic>(config.buildEndpointUrl('ping'));
      if (resp.statusCode != 200) {
        return (ok: false, message: '连接失败（HTTP ${resp.statusCode}）');
      }
      final sub = _unwrapResponse(resp.data);
      if (sub == null) {
        return (ok: false, message: '服务端未返回标准 Subsonic JSON 响应');
      }
      if (sub['status'] == 'ok') {
        final serverType = (sub['type'] ?? 'Subsonic').toString();
        final serverVer = (sub['serverVersion'] ?? sub['version'] ?? '').toString();
        return (
          ok: true,
          message: '连接成功：$serverType ${serverVer.isNotEmpty ? "v$serverVer" : ""}'.trim(),
        );
      }
      final err = sub['error'] as Map<String, dynamic>?;
      return (
        ok: false,
        message: '认证失败：${err?['message'] ?? '请检查账号密码'}',
      );
    } catch (e) {
      return (ok: false, message: '连接异常：$e');
    }
  }

  static Track parseSongToTrack(
    Map<String, dynamic> song,
    SubsonicConfig config,
  ) {
    final songId = (song['id'] ?? '').toString();
    final remotePath = '$schemePrefix$songId';
    final id = md5.convert(utf8.encode(remotePath)).toString();
    final title = (song['title'] ?? '未知歌曲').toString().trim();
    final artist = (song['artist'] ?? '未知歌手').toString().trim();
    final album = (song['album'] ?? '未知专辑').toString().trim();
    final suffix = (song['suffix'] ?? 'MP3').toString().toUpperCase();
    final size = (song['size'] as num?)?.toInt() ?? 0;
    final durationSec = (song['duration'] as num?)?.toInt() ?? 0;
    final coverArt = song['coverArt']?.toString();
    final pathRaw = (song['path'] ?? '').toString();
    final folder = pathRaw.contains('/')
        ? '/Subsonic/${pathRaw.substring(0, pathRaw.lastIndexOf('/'))}'
        : '/Subsonic/$artist';

    return Track(
      id: id,
      title: title.isEmpty ? '未知歌曲' : title,
      artist: artist.isEmpty ? '未知歌手' : artist,
      album: album.isEmpty ? '未知专辑' : album,
      remotePath: remotePath,
      folderPath: folder,
      fileSize: size,
      format: suffix,
      durationMs: durationSec * 1000,
      coverUrl: (coverArt != null && coverArt.isNotEmpty)
          ? config.buildCoverArtUrl(coverArt)
          : null,
      isScraped: true,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// Sync tracks from Subsonic / Navidrome via paged search3 (OpenSubsonic fast path).
  Future<List<Track>> syncTracks(
    SubsonicConfig config, {
    void Function(String status)? onProgress,
  }) async {
    if (!config.isValid) {
      throw Exception('请先配置 Subsonic / Navidrome 服务端');
    }
    final dio = _createDio(config);
    final tracks = <Track>[];
    final seen = <String>{};
    const pageSize = 500;
    var offset = 0;

    while (offset < 20000) {
      onProgress?.call('正在从 Navidrome/Subsonic 同步曲库（已获取 ${tracks.length} 首）...');
      final url = config.buildEndpointUrl(
        'search3',
        extraParams: {
          'query': '',
          'artistCount': '0',
          'albumCount': '0',
          'songCount': '$pageSize',
          'songOffset': '$offset',
        },
      );
      final resp = await dio.get<dynamic>(url);
      if (resp.statusCode != 200) {
        throw Exception('Subsonic 同步失败（HTTP ${resp.statusCode}）');
      }
      final sub = _unwrapResponse(resp.data);
      if (sub == null || sub['status'] != 'ok') {
        final err = sub?['error'] as Map<String, dynamic>?;
        throw Exception('Subsonic 返回错误：${err?['message'] ?? '未知错误'}');
      }
      final result3 = sub['searchResult3'] as Map<String, dynamic>?;
      final songs = result3?['song'] as List<dynamic>? ?? const [];
      if (songs.isEmpty) break;

      for (final item in songs) {
        if (item is! Map<String, dynamic>) continue;
        final t = parseSongToTrack(item, config);
        if (seen.add(t.id)) {
          tracks.add(t);
        }
      }

      if (songs.length < pageSize) break;
      offset += pageSize;
    }

    return tracks;
  }
}
