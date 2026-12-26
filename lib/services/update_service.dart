import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/models/update_config.dart';
import '../core/models/webdav_config.dart';

class UpdateCheckResult {
  final AppVersionInfo current;
  final AppReleaseInfo? latest;
  final bool hasUpdate;
  final String message;

  const UpdateCheckResult({
    required this.current,
    this.latest,
    required this.hasUpdate,
    required this.message,
  });
}

class UpdateService {
  static const MethodChannel _channel = MethodChannel('com.fnmusic.app/updater');

  /// Compare semantic version strings such as "v1.0.2" vs "1.0.1".
  static bool isNewerVersion(String latestRaw, String currentRaw) {
    List<int> parse(String raw) {
      final cleaned = raw
          .trim()
          .replaceFirst(RegExp(r'^[vV]'), '')
          .split(RegExp(r'[-+]'))
          .first;
      return cleaned
          .split('.')
          .map((s) => int.tryParse(s.trim()) ?? 0)
          .toList();
    }

    final latest = parse(latestRaw);
    final current = parse(currentRaw);
    final maxLen =
        latest.length > current.length ? latest.length : current.length;
    for (var i = 0; i < maxLen; i++) {
      final l = i < latest.length ? latest[i] : 0;
      final c = i < current.length ? current[i] : 0;
      if (l > c) return true;
      if (l < c) return false;
    }
    return false;
  }

  Future<AppVersionInfo> getCurrentVersion() async {
    try {
      final map =
          await _channel.invokeMapMethod<String, dynamic>('getAppVersion');
      if (map != null) {
        return AppVersionInfo(
          versionName: (map['versionName'] ?? '1.4.1').toString(),
          buildNumber: (map['buildNumber'] as num?)?.toInt() ?? 11,
        );
      }
    } catch (_) {}
    return const AppVersionInfo(versionName: '1.4.1', buildNumber: 11);
  }

  Dio _createDio({bool allowBadCert = true}) {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(minutes: 5),
        followRedirects: true,
        validateStatus: (_) => true,
      ),
    );
    if (allowBadCert) {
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

  /// Check for updates from GitHub Releases, WebDAV `/Updates/version.json`,
  /// or a custom HTTP(S) manifest URL.
  Future<UpdateCheckResult> checkForUpdate(
    UpdateConfig updateCfg,
    WebDavConfig webDavCfg,
  ) async {
    final current = await getCurrentVersion();

    if (updateCfg.sourceType == UpdateSourceType.github) {
      return _checkFromGitHub(current, updateCfg);
    }

    final dio = _createDio(allowBadCert: webDavCfg.allowBadCertificate);

    String manifestUrl;
    Map<String, String> headers = const {};
    String baseDirForRelativeApk = '';
    bool needsAuth = false;

    if (updateCfg.sourceType == UpdateSourceType.webDav) {
      if (!webDavCfg.isValid) {
        return UpdateCheckResult(
          current: current,
          hasUpdate: false,
          message: '请先配置 WebDAV 服务器，或切换为 GitHub / 自定义更新链接',
        );
      }
      var dir = updateCfg.webDavUpdateDir.trim();
      if (dir.isEmpty) dir = '/Updates';
      if (!dir.startsWith('/')) dir = '/$dir';
      baseDirForRelativeApk = dir;
      manifestUrl = webDavCfg.buildUrl(p.posix.join(dir, 'version.json'));
      headers = webDavCfg.authHeaders;
      needsAuth = true;
    } else {
      manifestUrl = updateCfg.customManifestUrl.trim();
      if (manifestUrl.isEmpty) {
        return UpdateCheckResult(
          current: current,
          hasUpdate: false,
          message: '请先填写更新清单 version.json 的完整地址',
        );
      }
    }

    try {
      final resp = await dio.get<String>(
        manifestUrl,
        options: Options(
          headers: headers,
          responseType: ResponseType.plain,
        ),
      );
      if (resp.statusCode != 200 || resp.data == null) {
        return UpdateCheckResult(
          current: current,
          hasUpdate: false,
          message: '未获取到更新清单（HTTP ${resp.statusCode}），请确认 $manifestUrl 存在',
        );
      }

      final json = jsonDecode(resp.data!) as Map<String, dynamic>;
      final version = (json['version'] ?? '').toString().trim();
      final buildNumber = (json['buildNumber'] as num?)?.toInt() ?? 0;
      final notes = (json['notes'] ?? '修复问题并优化体验').toString().trim();
      var apkUrl = (json['apkUrl'] ?? json['apkPath'] ?? 'app-release.apk')
          .toString()
          .trim();

      if (!apkUrl.startsWith('http://') && !apkUrl.startsWith('https://')) {
        if (updateCfg.sourceType == UpdateSourceType.webDav) {
          final remoteApkPath = apkUrl.startsWith('/')
              ? apkUrl
              : p.posix.join(baseDirForRelativeApk, apkUrl);
          apkUrl = webDavCfg.buildUrl(remoteApkPath);
        } else {
          final uri = Uri.parse(manifestUrl);
          apkUrl = uri.resolve(apkUrl).toString();
        }
      }

      final hasUpdate = buildNumber > current.buildNumber ||
          (version.isNotEmpty && isNewerVersion(version, current.versionName));

      final release = AppReleaseInfo(
        version: version.isEmpty ? '新版本' : version,
        buildNumber: buildNumber,
        apkUrl: apkUrl,
        notes: notes,
        needsAuthHeaders: needsAuth &&
            !apkUrl.startsWith('https://github.com') &&
            !apkUrl.startsWith('https://objects.githubusercontent.com'),
      );

      return UpdateCheckResult(
        current: current,
        latest: release,
        hasUpdate: hasUpdate,
        message: hasUpdate
            ? '发现新版本 v${release.version}${release.buildNumber > 0 ? ' (build ${release.buildNumber})' : ''}'
            : '当前已是最新版本 (${current.display})',
      );
    } catch (e) {
      return UpdateCheckResult(
        current: current,
        hasUpdate: false,
        message: '检查更新失败：$e',
      );
    }
  }

  Future<UpdateCheckResult> _checkFromGitHub(
    AppVersionInfo current,
    UpdateConfig updateCfg,
  ) async {
    final repo = updateCfg.githubRepo.trim().isEmpty
        ? UpdateConfig.defaultGithubRepo
        : updateCfg.githubRepo.trim();
    final apiUrl = 'https://api.github.com/repos/$repo/releases/latest';
    final dio = _createDio(allowBadCert: false);

    try {
      final resp = await dio.get<String>(
        apiUrl,
        options: Options(
          headers: const {
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'PeanutMusic-Updater',
          },
          responseType: ResponseType.plain,
        ),
      );

      if (resp.statusCode == 404) {
        return UpdateCheckResult(
          current: current,
          hasUpdate: false,
          message: '仓库 $repo 暂未发布 Release 版本',
        );
      }
      if (resp.statusCode != 200 || resp.data == null) {
        return UpdateCheckResult(
          current: current,
          hasUpdate: false,
          message: '获取 GitHub 更新失败（HTTP ${resp.statusCode}）',
        );
      }

      final json = jsonDecode(resp.data!) as Map<String, dynamic>;
      final rawTag = (json['tag_name'] ?? json['name'] ?? '').toString().trim();
      final version = rawTag.replaceFirst(RegExp(r'^[vV]'), '');
      final notes = (json['body'] ?? '修复问题并优化体验').toString().trim();

      final assets = (json['assets'] as List<dynamic>? ?? const []);
      String? apkUrl;
      for (final item in assets) {
        if (item is! Map<String, dynamic>) continue;
        final name = (item['name'] ?? '').toString().toLowerCase();
        final url = (item['browser_download_url'] ?? '').toString().trim();
        if (name.endsWith('.apk') && url.isNotEmpty) {
          // Prefer slim arm64-v8a APK if available; otherwise fallback to release/any apk
          if (name.contains('arm64')) {
            apkUrl = url;
            break;
          }
          apkUrl ??= url;
          if (name.contains('release') || name.contains('peanut')) {
            apkUrl = url;
          }
        }
      }

      if (apkUrl == null) {
        return UpdateCheckResult(
          current: current,
          hasUpdate: false,
          message: '最新 Release ($rawTag) 中未找到可安装的 APK 文件',
        );
      }

      final hasUpdate =
          version.isNotEmpty && isNewerVersion(version, current.versionName);

      final release = AppReleaseInfo(
        version: version.isEmpty ? rawTag : version,
        buildNumber: 0,
        apkUrl: apkUrl,
        notes: notes.isEmpty ? '修复问题并优化体验' : notes,
        needsAuthHeaders: false,
      );

      return UpdateCheckResult(
        current: current,
        latest: release,
        hasUpdate: hasUpdate,
        message: hasUpdate
            ? '发现 GitHub 新版本 v${release.version}'
            : '当前已是最新版本 (${current.display})',
      );
    } catch (e) {
      return UpdateCheckResult(
        current: current,
        hasUpdate: false,
        message: '检查 GitHub 更新失败：$e',
      );
    }
  }

  /// Download APK in-app with real-time progress and directly invoke Android installer.
  Future<void> downloadAndInstallApk(
    AppReleaseInfo release,
    WebDavConfig webDavCfg, {
    void Function(double progress, int receivedBytes, int totalBytes)?
        onProgress,
  }) async {
    final dio = _createDio(allowBadCert: webDavCfg.allowBadCertificate);
    final tempDir = await getTemporaryDirectory();
    final safeVer = release.version.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
    final savePath = p.join(
      tempDir.path,
      'peanut_music_v${safeVer}_${release.buildNumber}.apk',
    );
    final file = File(savePath);
    if (await file.exists()) {
      await file.delete();
    }

    final resp = await dio.download(
      release.apkUrl,
      savePath,
      options: Options(
        headers: release.needsAuthHeaders
            ? webDavCfg.authHeaders
            : const {'User-Agent': 'PeanutMusic-Updater'},
      ),
      onReceiveProgress: (received, total) {
        final progress = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
        onProgress?.call(progress, received, total);
      },
    );

    if (resp.statusCode != 200) {
      throw Exception('安装包下载失败（HTTP ${resp.statusCode}）');
    }

    if (!await file.exists() || await file.length() < 100 * 1024) {
      throw Exception('下载的安装包不完整或无效，请稍后重试');
    }

    await _channel.invokeMethod<bool>('installApk', {'path': savePath});
  }
}
