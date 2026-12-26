import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../core/models/track.dart';
import '../core/models/webdav_config.dart';

class WebDavEntry {
  final String path;
  final String name;
  final bool isDirectory;
  final int size;

  const WebDavEntry({
    required this.path,
    required this.name,
    required this.isDirectory,
    this.size = 0,
  });
}

class WebDavService {
  static const String _propfindBody = '''<?xml version="1.0" encoding="utf-8"?>
<d:propfind xmlns:d="DAV:">
  <d:prop>
    <d:resourcetype/>
    <d:getcontentlength/>
  </d:prop>
</d:propfind>''';

  static const Set<String> audioExtensions = {
    '.mp3',
    '.flac',
    '.m4a',
    '.aac',
    '.wav',
    '.ogg',
    '.opus',
  };

  static const Set<String> imageExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
  };

  static const Set<String> folderCoverNames = {
    'cover',
    'folder',
    'front',
    'album',
    'albumart',
  };

  static const Set<String> ignoredDirNames = {
    '@eadir',
    '#recycle',
    r'$recycle.bin',
    '.trash',
    '__macosx',
    'system volume information',
  };

  Dio _createDio(WebDavConfig config) {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 35),
        followRedirects: true,
        maxRedirects: 5,
        validateStatus: (_) => true,
        headers: const {
          'User-Agent': 'FnMusic-WebDAV/1.0',
          'Accept': '*/*',
          'Connection': 'keep-alive',
        },
      ),
    );
    if (config.allowBadCertificate) {
      dio.httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () {
          final client = HttpClient();
          client.maxConnectionsPerHost = 4;
          client.idleTimeout = const Duration(seconds: 15);
          client.badCertificateCallback = (cert, host, port) => true;
          return client;
        },
      );
    }
    return dio;
  }

  Future<({bool ok, int statusCode, String message})> testConnection(
    WebDavConfig config,
  ) async {
    if (!config.isValid) {
      return (ok: false, statusCode: 0, message: '请先填写 WebDAV 服务器地址');
    }
    final dio = _createDio(config);
    try {
      final url = config.buildUrl(
        config.normalizedRootPath,
        trailingSlash: true,
      );
      var response = await dio.request<String>(
        url,
        options: Options(
          method: 'PROPFIND',
          headers: {
            ...config.authHeaders,
            'Depth': '0',
            'Content-Type': 'application/xml; charset=utf-8',
          },
          responseType: ResponseType.plain,
        ),
        data: _propfindBody,
      );

      var code = response.statusCode ?? 0;

      // Some reverse proxies reject Depth: 0; retry with Depth: 1 automatically.
      if (code == 400 || code == 405) {
        response = await dio.request<String>(
          url,
          options: Options(
            method: 'PROPFIND',
            headers: {
              ...config.authHeaders,
              'Depth': '1',
              'Content-Type': 'application/xml; charset=utf-8',
            },
            responseType: ResponseType.plain,
          ),
          data: _propfindBody,
        );
        code = response.statusCode ?? 0;
      }

      if (code == 207 || code == 200) {
        return (ok: true, statusCode: code, message: '连接成功（HTTP $code），可开始扫描曲库');
      }
      if (code == 401 || code == 403) {
        return (
          ok: false,
          statusCode: code,
          message: '认证失败（HTTP $code）：请检查 WebDAV 账号密码，以及该账号是否有权访问此文件夹。',
        );
      }
      if (code == 404) {
        return (
          ok: false,
          statusCode: code,
          message: '目录不存在（HTTP 404）：服务器已连通，但未找到「${config.normalizedRootPath}」。请改为「/」后点「浏览目录」选择正确文件夹。',
        );
      }
      if (code == 502 || code == 503 || code == 504) {
        return (
          ok: false,
          statusCode: code,
          message: '反代网关错误（HTTP $code）：域名可访问，但反向代理连不上后端 WebDAV 服务。\n'
              '排查建议：\n'
              '1) 确认 NAS 设置中 WebDAV 已开启（常见端口 HTTP 5005 / HTTPS 5006）；\n'
              '2) 检查反代（Nginx/Lucky/Cloudflare）指向的内网 IP、端口与 HTTP/HTTPS 协议是否匹配；\n'
              '3) 局域网内可先填 http://NAS局域网IP:5005 验证。',
        );
      }
      return (
        ok: false,
        statusCode: code,
        message: '服务器返回异常状态码 HTTP $code，请确认该地址为 WebDAV 端点（部分服务需加 /dav 后缀）。',
      );
    } on DioException catch (e) {
      return (
        ok: false,
        statusCode: e.response?.statusCode ?? 0,
        message: '网络连接异常：${e.message ?? e.type.name}',
      );
    } catch (e) {
      return (ok: false, statusCode: 0, message: '连接失败：$e');
    }
  }

  Future<List<WebDavEntry>> listDirectory(
    WebDavConfig config,
    String dirPath, {
    Dio? sharedDio,
  }) async {
    final dio = sharedDio ?? _createDio(config);
    final normalizedDir = dirPath.isEmpty ? '/' : dirPath;
    final url = config.buildUrl(normalizedDir, trailingSlash: true);

    Response<String>? response;
    Object? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        response = await dio.request<String>(
          url,
          options: Options(
            method: 'PROPFIND',
            headers: {
              ...config.authHeaders,
              'Depth': '1',
              'Content-Type': 'application/xml; charset=utf-8',
            },
            responseType: ResponseType.plain,
          ),
          data: _propfindBody,
        );
        if (response.statusCode == 207 || response.statusCode == 200) {
          break;
        }
      } catch (e) {
        lastError = e;
      }
      if (attempt < 2) {
        await Future<void>.delayed(Duration(milliseconds: 350 * (attempt + 1)));
      }
    }

    if (response == null) {
      throw Exception('WebDAV 目录读取失败: $lastError');
    }
    if (response.statusCode != 207 && response.statusCode != 200) {
      throw Exception('WebDAV 目录读取失败: HTTP ${response.statusCode}');
    }

    final body = response.data ?? '';
    if (body.trim().isEmpty) return const [];

    final doc = XmlDocument.parse(body);
    final responses = doc.findAllElements('response', namespace: '*');

    final serverUri = Uri.parse(config.normalizedBaseUrl);
    final basePath = serverUri.path == '/' ? '' : serverUri.path;
    final cleanTarget = _trimTrailingSlash(normalizedDir);

    final entries = <WebDavEntry>[];
    for (final res in responses) {
      final hrefElem = res.findElements('href', namespace: '*').firstOrNull;
      if (hrefElem == null) continue;
      final rawHref = hrefElem.innerText.trim();
      String decodedPath;
      try {
        final parsed = Uri.parse(rawHref);
        decodedPath = Uri.decodeComponent(parsed.path);
      } catch (_) {
        decodedPath = Uri.decodeComponent(rawHref);
      }

      if (basePath.isNotEmpty && decodedPath.startsWith(basePath)) {
        decodedPath = decodedPath.substring(basePath.length);
      }
      if (!decodedPath.startsWith('/')) {
        decodedPath = '/$decodedPath';
      }
      final trimmed = _trimTrailingSlash(decodedPath);
      if (trimmed == cleanTarget) continue;

      final isDir =
          res.findAllElements('collection', namespace: '*').isNotEmpty;
      final lenElem =
          res.findAllElements('getcontentlength', namespace: '*').firstOrNull;
      final size = int.tryParse(lenElem?.innerText.trim() ?? '') ?? 0;

      final name = p.posix.basename(trimmed);
      if (name.isEmpty || name.startsWith('.')) continue;

      entries.add(
        WebDavEntry(
          path: trimmed,
          name: name,
          isDirectory: isDir,
          size: size,
        ),
      );
    }
    return entries;
  }

  /// List only subdirectories for the interactive folder picker.
  Future<List<WebDavEntry>> listSubDirectories(
    WebDavConfig config,
    String dirPath,
  ) async {
    final all = await listDirectory(config, dirPath);
    return all.where((e) => e.isDirectory).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  Future<List<Track>> scanMusicLibrary(
    WebDavConfig config, {
    void Function(String currentDir, int foundCount)? onProgress,
    Future<void> Function(List<Track> batch)? onBatchFound,
    int maxDepth = 6,
  }) async {
    final results = <Track>[];
    final visited = <String>{};
    // Reuse a single HTTP keep-alive Dio instance across the entire scan!
    final sharedDio = _createDio(config);

    Future<void> walk(String dirPath, int depth) async {
      if (depth > maxDepth) return;
      final normalized = _trimTrailingSlash(dirPath);
      if (!visited.add(normalized)) return;

      final baseNameLower = p.posix.basename(normalized).toLowerCase();
      if (ignoredDirNames.contains(baseNameLower)) return;

      onProgress?.call(normalized, results.length);
      List<WebDavEntry> entries;
      try {
        entries = await listDirectory(config, normalized, sharedDio: sharedDio);
      } catch (_) {
        // Root directory failure should still throw; subdirectory failures skip gracefully.
        if (depth == 0) rethrow;
        return;
      }

      final audioFiles = <WebDavEntry>[];
      final lrcByStem = <String, String>{};
      final imageByStem = <String, String>{};
      final jsonByStem = <String, String>{};
      String? folderCoverPath;

      for (final entry in entries) {
        if (entry.isDirectory) continue;
        final ext = p.posix.extension(entry.name).toLowerCase();
        final stem = p.posix.basenameWithoutExtension(entry.name).toLowerCase();

        if (audioExtensions.contains(ext)) {
          audioFiles.add(entry);
        } else if (ext == '.lrc') {
          lrcByStem[stem] = entry.path;
        } else if (imageExtensions.contains(ext)) {
          imageByStem[stem] = entry.path;
          if (folderCoverPath == null && folderCoverNames.contains(stem)) {
            folderCoverPath = entry.path;
          }
        } else if (entry.name.toLowerCase().endsWith('.info.json')) {
          final infoStem = entry.name
              .substring(0, entry.name.length - '.info.json'.length)
              .toLowerCase();
          jsonByStem[infoStem] = entry.path;
        }
      }

      folderCoverPath ??=
          imageByStem.isNotEmpty ? imageByStem.values.first : null;

      final folderName = p.posix.basename(normalized);
      final now = DateTime.now().millisecondsSinceEpoch;
      final dirBatch = <Track>[];

      for (final audio in audioFiles) {
        final ext = p.posix.extension(audio.name).toLowerCase();
        final stem = p.posix.basenameWithoutExtension(audio.name).toLowerCase();
        final parsed = Track.parseFileName(audio.name);

        var title = parsed.title;
        var artist = parsed.artist;
        var album = (folderName.isNotEmpty &&
                folderName.toLowerCase() != 'music' &&
                folderName != '/')
            ? folderName
            : '未知专辑';
        String? coverUrl;
        var isScraped = false;

        final infoPath = jsonByStem[stem];
        if (infoPath != null) {
          try {
            final rawJson =
                await readTextFile(config, infoPath, sharedDio: sharedDio);
            if (rawJson != null && rawJson.trim().isNotEmpty) {
              final map = jsonDecode(rawJson) as Map<String, dynamic>;
              title = (map['title'] as String?)?.trim().isNotEmpty == true
                  ? map['title'] as String
                  : title;
              artist = (map['artist'] as String?)?.trim().isNotEmpty == true
                  ? map['artist'] as String
                  : artist;
              album = (map['album'] as String?)?.trim().isNotEmpty == true
                  ? map['album'] as String
                  : album;
              coverUrl = map['coverUrl'] as String?;
              isScraped = true;
            }
          } catch (_) {}
        }

        final id = md5.convert(utf8.encode(audio.path)).toString();
        final track = Track(
          id: id,
          title: title,
          artist: artist,
          album: album,
          remotePath: audio.path,
          folderPath: normalized,
          fileSize: audio.size,
          format: ext.replaceFirst('.', '').toUpperCase(),
          coverRemotePath: imageByStem[stem] ?? folderCoverPath,
          coverUrl: coverUrl,
          lyricRemotePath: lrcByStem[stem],
          isScraped: isScraped ||
              lrcByStem.containsKey(stem) ||
              imageByStem.containsKey(stem),
          updatedAt: now,
        );
        results.add(track);
        dirBatch.add(track);
      }

      if (dirBatch.isNotEmpty && onBatchFound != null) {
        await onBatchFound(dirBatch);
      }

      onProgress?.call(normalized, results.length);

      for (final entry in entries) {
        if (entry.isDirectory) {
          await walk(entry.path, depth + 1);
        }
      }
    }

    try {
      await walk(config.normalizedRootPath, 0);
    } finally {
      sharedDio.close(force: false);
    }
    return results;
  }

  Future<String?> readTextFile(
    WebDavConfig config,
    String remotePath, {
    Dio? sharedDio,
  }) async {
    final dio = sharedDio ?? _createDio(config);
    try {
      final url = config.buildUrl(remotePath);
      final response = await dio.get<List<int>>(
        url,
        options: Options(
          headers: config.authHeaders,
          responseType: ResponseType.bytes,
        ),
      );
      if (response.statusCode == 200 && response.data != null) {
        return utf8.decode(response.data!, allowMalformed: true);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> uploadTextFile(
    WebDavConfig config,
    String remotePath,
    String content,
  ) async {
    return uploadBytes(
      config,
      remotePath,
      utf8.encode(content),
      contentType: 'text/plain; charset=utf-8',
    );
  }

  Future<bool> uploadBytes(
    WebDavConfig config,
    String remotePath,
    List<int> bytes, {
    String contentType = 'application/octet-stream',
  }) async {
    final dio = _createDio(config);
    try {
      final url = config.buildUrl(remotePath);
      final response = await dio.put<dynamic>(
        url,
        data: bytes,
        options: Options(
          headers: {
            ...config.authHeaders,
            'Content-Type': contentType,
          },
        ),
      );
      final code = response.statusCode ?? 0;
      return code >= 200 && code < 300;
    } catch (_) {
      return false;
    }
  }

  Future<bool> ensureDirectory(WebDavConfig config, String dirPath) async {
    final dio = _createDio(config);
    try {
      final url = config.buildUrl(dirPath, trailingSlash: true);
      final response = await dio.request<dynamic>(
        url,
        options: Options(
          method: 'MKCOL',
          headers: config.authHeaders,
        ),
      );
      final code = response.statusCode ?? 0;
      return code == 201 || code == 200 || code == 405;
    } catch (_) {
      return false;
    }
  }

  Future<void> downloadToFile(
    WebDavConfig config,
    String remotePath,
    String savePath, {
    void Function(double progress)? onProgress,
  }) async {
    final dio = _createDio(config);
    final url = config.buildUrl(remotePath);
    final file = File(savePath);
    await file.parent.create(recursive: true);
    await dio.download(
      url,
      savePath,
      options: Options(headers: config.authHeaders),
      onReceiveProgress: (received, total) {
        if (total > 0) {
          onProgress?.call(received / total);
        }
      },
    );
  }

  String _trimTrailingSlash(String path) {
    var result = path;
    while (result.length > 1 && result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    return result.isEmpty ? '/' : result;
  }
}
