import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/ai_config.dart';
import '../models/lyric_model.dart';
import '../models/online_source.dart';
import '../models/update_config.dart';
import '../models/webdav_config.dart';

class PrefsService {
  static const _keyWebDav = 'fn_music_webdav_config';
  static const _keyLyricStyle = 'fn_music_lyric_style_v2';
  static const _keyOnlineSources = 'fn_music_online_sources';
  static const _keyAiConfig = 'fn_music_ai_config';
  static const _keyUpdateConfig = 'peanut_music_update_config';

  Future<WebDavConfig> loadWebDavConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyWebDav);
    if (raw == null || raw.isEmpty) return const WebDavConfig();
    try {
      return WebDavConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const WebDavConfig();
    }
  }

  Future<void> saveWebDavConfig(WebDavConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyWebDav, jsonEncode(config.toJson()));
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
      return AiConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const AiConfig();
    }
  }

  Future<void> saveAiConfig(AiConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAiConfig, jsonEncode(config.toJson()));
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
}
