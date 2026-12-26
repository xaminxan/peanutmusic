import 'dart:convert';

class WebDavConfig {
  final String serverUrl;
  final String username;
  final String password;
  final String musicRootPath;
  final bool autoUploadDownloads;
  final bool autoWriteSidecarOnScrape;
  final bool allowBadCertificate;

  const WebDavConfig({
    this.serverUrl = '',
    this.username = '',
    this.password = '',
    this.musicRootPath = '/Music',
    this.autoUploadDownloads = true,
    this.autoWriteSidecarOnScrape = true,
    this.allowBadCertificate = true,
  });

  bool get isValid => serverUrl.trim().isNotEmpty;

  String get normalizedBaseUrl {
    var url = serverUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  String get normalizedRootPath {
    var p = musicRootPath.trim();
    if (p.isEmpty) return '/';
    if (!p.startsWith('/')) p = '/$p';
    while (p.length > 1 && p.endsWith('/')) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }

  Map<String, String> get authHeaders {
    if (username.isEmpty && password.isEmpty) return const {};
    final token = base64Encode(utf8.encode('$username:$password'));
    return {'Authorization': 'Basic $token'};
  }

  /// Build a properly percent-encoded full URL for a WebDAV path.
  String buildUrl(String remotePath, {bool trailingSlash = false}) {
    var clean = remotePath.trim();
    if (clean.startsWith('http://') || clean.startsWith('https://')) {
      return clean;
    }
    if (!clean.startsWith('/')) {
      clean = '/$clean';
    }
    final segments = clean.split('/').map((s) {
      if (s.isEmpty) return '';
      try {
        return Uri.encodeComponent(Uri.decodeComponent(s));
      } catch (_) {
        return Uri.encodeComponent(s);
      }
    });
    var full = '$normalizedBaseUrl${segments.join('/')}';
    if (trailingSlash && !full.endsWith('/')) {
      full = '$full/';
    }
    return full;
  }

  WebDavConfig copyWith({
    String? serverUrl,
    String? username,
    String? password,
    String? musicRootPath,
    bool? autoUploadDownloads,
    bool? autoWriteSidecarOnScrape,
    bool? allowBadCertificate,
  }) {
    return WebDavConfig(
      serverUrl: serverUrl ?? this.serverUrl,
      username: username ?? this.username,
      password: password ?? this.password,
      musicRootPath: musicRootPath ?? this.musicRootPath,
      autoUploadDownloads: autoUploadDownloads ?? this.autoUploadDownloads,
      autoWriteSidecarOnScrape:
          autoWriteSidecarOnScrape ?? this.autoWriteSidecarOnScrape,
      allowBadCertificate: allowBadCertificate ?? this.allowBadCertificate,
    );
  }

  Map<String, dynamic> toJson() => {
        'serverUrl': serverUrl,
        'username': username,
        'password': password,
        'musicRootPath': musicRootPath,
        'autoUploadDownloads': autoUploadDownloads,
        'autoWriteSidecarOnScrape': autoWriteSidecarOnScrape,
        'allowBadCertificate': allowBadCertificate,
      };

  factory WebDavConfig.fromJson(Map<String, dynamic> json) => WebDavConfig(
        serverUrl: json['serverUrl'] as String? ?? '',
        username: json['username'] as String? ?? '',
        password: json['password'] as String? ?? '',
        musicRootPath: json['musicRootPath'] as String? ?? '/Music',
        autoUploadDownloads: json['autoUploadDownloads'] as bool? ?? true,
        autoWriteSidecarOnScrape:
            json['autoWriteSidecarOnScrape'] as bool? ?? true,
        allowBadCertificate: json['allowBadCertificate'] as bool? ?? true,
      );
}
