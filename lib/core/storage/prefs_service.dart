import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/ai_config.dart';
import '../models/lyric_model.dart';
import '../models/online_source.dart';
import '../models/subsonic_config.dart';
import '../models/update_config.dart';
import '../models/webdav_config.dart';
import '../theme/app_theme.dart';

class PlaybackSnapshot {
  final List<String> trackIds;
  final int currentIndex;
  final int positionMs;

  const PlaybackSnapshot({
    required this.trackIds,
    required this.currentIndex,
    required this.positionMs,
  });

  Map<String, dynamic> toJson() => {
        'trackIds': trackIds,
        'currentIndex': currentIndex,
        'positionMs': positionMs,
      };

  factory PlaybackSnapshot.fromJson(Map<String, dynamic> json) =>
      PlaybackSnapshot(
        trackIds: (json['trackIds'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
        currentIndex: (json['currentIndex'] as num?)?.toInt() ?? 0,
        positionMs: (json['positionMs'] as num?)?.toInt() ?? 0,
      );
}

class PrefsService {
  static const _keyWebDav = 'fn_music_webdav_config';
  static const _keyLyricStyle = 'fn_music_lyric_style_v3';
  static const _keyOnlineSources = 'fn_music_online_sources';
  static const _keyAiConfig = 'fn_music_ai_config';
  static const _keyUpdateConfig = 'peanut_music_update_config';
  static const _keySubsonicConfig = 'peanut_music_subsonic_config';
  static const _keyThemeMode = 'peanut_music_theme_mode';
  static const _keyPlaybackSnapshot = 'peanut_music_playback_snapshot';

  // Encrypted keys stored in Android Keystore / iOS Keychain
  static const _secWebDavPassword = 'sec_webdav_password';
  static const _secAiApiKey = 'sec_ai_api_key';
  static const _secSubsonicPassword = 'sec_subsonic_password';

  static const FlutterSecureStorage _secure = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  /// Strip sensitive fields before writing non-secret JSON to SharedPreferences.
  static Map<String, dynamic> sanitizeWebDavJson(Map<String, dynamic> raw) {
    final copy = Map<String, dynamic>.from(raw);
    copy['password'] = '';
    return copy;
  }

  static Map<String, dynamic> sanitizeAiJson(Map<String, dynamic> raw) {
    final copy = Map<String, dynamic>.from(raw);
    copy['apiKey'] = '';
    return copy;
  }

  static Map<String, dynamic> sanitizeSubsonicJson(Map<String, dynamic> raw) {
    final copy = Map<String, dynamic>.from(raw);
    copy['password'] = '';
    return copy;
  }

  Future<String?> _readSecret(String key) async {
    try {
      return await _secure.read(key: key);
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeSecret(String key, String value) async {
    try {
      if (value.isEmpty) {
        await _secure.delete(key: key);
      } else {
        await _secure.write(key: key, value: value);
      }
    } catch (_) {}
  }

  Future<WebDavConfig> loadWebDavConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyWebDav);
    if (raw == null || raw.isEmpty) return const WebDavConfig();
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      var cfg = WebDavConfig.fromJson(map);
      final secPwd = await _readSecret(_secWebDavPassword);
      if (secPwd != null && secPwd.isNotEmpty) {
        cfg = cfg.copyWith(password: secPwd);
      } else if (cfg.password.isNotEmpty) {
        // Migrate legacy plaintext password to Keystore & wipe from prefs
        await _writeSecret(_secWebDavPassword, cfg.password);
        await prefs.setString(
          _keyWebDav,
          jsonEncode(sanitizeWebDavJson(cfg.toJson())),
        );
      }
      return cfg;
    } catch (_) {
      return const WebDavConfig();
    }
  }

  Future<void> saveWebDavConfig(WebDavConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await _writeSecret(_secWebDavPassword, config.password);
    await prefs.setString(
      _keyWebDav,
      jsonEncode(sanitizeWebDavJson(config.toJson())),
    );
  }

  Future<LyricStyleConfig> loadLyricStyle() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyLyricStyle);
    if (raw == null || raw.isEmpty) return const LyricStyleConfig();
    try {
      return LyricStyleConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const LyricStyleConfig();
    }
  }

  Future<void> saveLyricStyle(LyricStyleConfig style) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLyricStyle, jsonEncode(style.toJson()));
  }

  Future<AiConfig> loadAiConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyAiConfig);
    if (raw == null || raw.isEmpty) return const AiConfig();
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      var cfg = AiConfig.fromJson(map);
      final secKey = await _readSecret(_secAiApiKey);
      if (secKey != null && secKey.isNotEmpty) {
        cfg = cfg.copyWith(apiKey: secKey);
      } else if (cfg.apiKey.isNotEmpty) {
        // Migrate legacy plaintext API key to Keystore & wipe from prefs
        await _writeSecret(_secAiApiKey, cfg.apiKey);
        await prefs.setString(
          _keyAiConfig,
          jsonEncode(sanitizeAiJson(cfg.toJson())),
        );
      }
      return cfg;
    } catch (_) {
      return const AiConfig();
    }
  }

  Future<void> saveAiConfig(AiConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await _writeSecret(_secAiApiKey, config.apiKey);
    await prefs.setString(
      _keyAiConfig,
      jsonEncode(sanitizeAiJson(config.toJson())),
    );
  }

  Future<UpdateConfig> loadUpdateConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyUpdateConfig);
    if (raw == null || raw.isEmpty) return const UpdateConfig();
    try {
      return UpdateConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const UpdateConfig();
    }
  }

  Future<void> saveUpdateConfig(UpdateConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyUpdateConfig, jsonEncode(config.toJson()));
  }

  Future<SubsonicConfig> loadSubsonicConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keySubsonicConfig);
    if (raw == null || raw.isEmpty) return const SubsonicConfig();
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      var cfg = SubsonicConfig.fromJson(map);
      final secPwd = await _readSecret(_secSubsonicPassword);
      if (secPwd != null && secPwd.isNotEmpty) {
        cfg = cfg.copyWith(password: secPwd);
      }
      return cfg;
    } catch (_) {
      return const SubsonicConfig();
    }
  }

  Future<void> saveSubsonicConfig(SubsonicConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await _writeSecret(_secSubsonicPassword, config.password);
    await prefs.setString(
      _keySubsonicConfig,
      jsonEncode(sanitizeSubsonicJson(config.toJson())),
    );
  }

  Future<List<CustomMusicSource>> loadOnlineSources() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyOnlineSources);
    if (raw == null || raw.isEmpty) {
      return const [CustomMusicSource.itunesBuiltin];
    }
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final parsed = list
          .map((e) => CustomMusicSource.fromJson(e as Map<String, dynamic>))
          .toList();
      if (parsed.isEmpty) return const [CustomMusicSource.itunesBuiltin];
      return parsed;
    } catch (_) {
      return const [CustomMusicSource.itunesBuiltin];
    }
  }

  Future<void> saveOnlineSources(List<CustomMusicSource> sources) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyOnlineSources,
      jsonEncode(sources.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> savePlaybackSnapshot(PlaybackSnapshot snapshot) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyPlaybackSnapshot, jsonEncode(snapshot.toJson()));
  }

  Future<PlaybackSnapshot?> loadPlaybackSnapshot() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyPlaybackSnapshot);
    if (raw == null || raw.isEmpty) return null;
    try {
      return PlaybackSnapshot.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<AppThemeMode> loadThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyThemeMode);
    return AppThemeMode.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => AppThemeMode.jinShui,
    );
  }

  Future<void> saveThemeMode(AppThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyThemeMode, mode.name);
  }
}
