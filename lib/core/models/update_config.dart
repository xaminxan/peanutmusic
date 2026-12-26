enum UpdateSourceType {
  github,
  webDav,
  customUrl,
}

class UpdateConfig {
  static const String defaultGithubRepo = 'xaminxan/peanutmusic';

  /// 更新源类型：
  /// - github: 直接从 GitHub Releases 拉取最新版本与 APK
  /// - webDav: 从已配置的 WebDAV 更新目录读取 version.json 与 APK
  /// - customUrl: 从自定义 HTTP(S) version.json URL 读取
  final UpdateSourceType sourceType;
  final String githubRepo;
  final String webDavUpdateDir;
  final String customManifestUrl;

  const UpdateConfig({
    this.sourceType = UpdateSourceType.github,
    this.githubRepo = defaultGithubRepo,
    this.webDavUpdateDir = '/Updates',
    this.customManifestUrl = '',
  });

  bool get useWebDavSource => sourceType == UpdateSourceType.webDav;

  UpdateConfig copyWith({
    UpdateSourceType? sourceType,
    String? githubRepo,
    String? webDavUpdateDir,
    String? customManifestUrl,
  }) {
    return UpdateConfig(
      sourceType: sourceType ?? this.sourceType,
      githubRepo: githubRepo ?? this.githubRepo,
      webDavUpdateDir: webDavUpdateDir ?? this.webDavUpdateDir,
      customManifestUrl: customManifestUrl ?? this.customManifestUrl,
    );
  }

  Map<String, dynamic> toJson() => {
        'sourceType': sourceType.name,
        'githubRepo': githubRepo,
        'useWebDavSource': useWebDavSource,
        'webDavUpdateDir': webDavUpdateDir,
        'customManifestUrl': customManifestUrl,
      };

  factory UpdateConfig.fromJson(Map<String, dynamic> json) {
    UpdateSourceType parsedType = UpdateSourceType.github;
    final rawType = json['sourceType'] as String?;
    if (rawType != null) {
      parsedType = UpdateSourceType.values.firstWhere(
        (e) => e.name == rawType,
        orElse: () => UpdateSourceType.github,
      );
    } else if (json.containsKey('useWebDavSource')) {
      final legacyWebDav = json['useWebDavSource'] as bool? ?? false;
      final legacyCustom = (json['customManifestUrl'] as String? ?? '').trim();
      if (legacyWebDav) {
        parsedType = UpdateSourceType.webDav;
      } else if (legacyCustom.isNotEmpty) {
        parsedType = UpdateSourceType.customUrl;
      }
    }

    final repo = (json['githubRepo'] as String? ?? '').trim();
    return UpdateConfig(
      sourceType: parsedType,
      githubRepo: repo.isEmpty ? defaultGithubRepo : repo,
      webDavUpdateDir: json['webDavUpdateDir'] as String? ?? '/Updates',
      customManifestUrl: json['customManifestUrl'] as String? ?? '',
    );
  }
}

class AppVersionInfo {
  final String versionName;
  final int buildNumber;

  const AppVersionInfo({
    required this.versionName,
    required this.buildNumber,
  });

  String get display => 'v$versionName ($buildNumber)';
}

class AppReleaseInfo {
  final String version;
  final int buildNumber;
  final String apkUrl;
  final String notes;
  final bool needsAuthHeaders;

  const AppReleaseInfo({
    required this.version,
    required this.buildNumber,
    required this.apkUrl,
    required this.notes,
    this.needsAuthHeaders = false,
  });
}
