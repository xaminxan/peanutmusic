import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

class SubsonicConfig {
  final bool enabled;
  final String serverUrl;
  final String username;
  final String password;

  /// 'raw' (原音直出), 'mp3_320', 'mp3_192', 'mp3_128'
  final String transcodePreset;
  final bool allowBadCertificate;

  const SubsonicConfig({
    this.enabled = false,
    this.serverUrl = '',
    this.username = '',
    this.password = '',
    this.transcodePreset = 'raw',
    this.allowBadCertificate = true,
  });

  bool get isValid =>
      enabled &&
      serverUrl.trim().isNotEmpty &&
      username.trim().isNotEmpty &&
      password.isNotEmpty;

  String get normalizedBaseUrl {
    var url = serverUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  /// Generate Subsonic API 1.16.1 salted MD5 auth query parameters.
  Map<String, String> buildAuthQuery({String? fixedSalt}) {
    final salt = fixedSalt ?? _generateSalt();
    final token = md5.convert(utf8.encode('$password$salt')).toString();
    return {
      'u': username.trim(),
      't': token,
      's': salt,
      'v': '1.16.1',
      'c': 'PeanutMusic',
      'f': 'json',
    };
  }

  String buildEndpointUrl(
    String endpoint, {
    Map<String, String> extraParams = const {},
    String? fixedSalt,
  }) {
    final params = <String, String>{
      ...buildAuthQuery(fixedSalt: fixedSalt),
      ...extraParams,
    };
    final base = Uri.parse('$normalizedBaseUrl/rest/$endpoint');
    return base.replace(queryParameters: params).toString();
  }

  String buildStreamUrl(String songId) {
    final extra = <String, String>{'id': songId};
    switch (transcodePreset) {
      case 'mp3_320':
        extra['format'] = 'mp3';
        extra['maxBitRate'] = '320';
        break;
      case 'mp3_192':
        extra['format'] = 'mp3';
        extra['maxBitRate'] = '192';
        break;
      case 'mp3_128':
        extra['format'] = 'mp3';
        extra['maxBitRate'] = '128';
        break;
      default:
        extra['format'] = 'raw';
    }
    return buildEndpointUrl('stream', extraParams: extra);
  }

  String buildCoverArtUrl(String coverArtId, {int size = 500}) {
    return buildEndpointUrl(
      'getCoverArt',
      extraParams: {'id': coverArtId, 'size': '$size'},
    );
  }

  static String _generateSalt() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final rng = Random.secure();
    return List.generate(8, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  SubsonicConfig copyWith({
    bool? enabled,
    String? serverUrl,
    String? username,
    String? password,
    String? transcodePreset,
    bool? allowBadCertificate,
  }) {
    return SubsonicConfig(
      enabled: enabled ?? this.enabled,
      serverUrl: serverUrl ?? this.serverUrl,
      username: username ?? this.username,
      password: password ?? this.password,
      transcodePreset: transcodePreset ?? this.transcodePreset,
      allowBadCertificate: allowBadCertificate ?? this.allowBadCertificate,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'serverUrl': serverUrl,
        'username': username,
        'password': password,
        'transcodePreset': transcodePreset,
        'allowBadCertificate': allowBadCertificate,
      };

  factory SubsonicConfig.fromJson(Map<String, dynamic> json) => SubsonicConfig(
        enabled: json['enabled'] as bool? ?? false,
        serverUrl: json['serverUrl'] as String? ?? '',
        username: json['username'] as String? ?? '',
        password: json['password'] as String? ?? '',
        transcodePreset: json['transcodePreset'] as String? ?? 'raw',
        allowBadCertificate: json['allowBadCertificate'] as bool? ?? true,
      );
}
