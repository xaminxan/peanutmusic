import 'dart:convert';

import 'package:path/path.dart' as p;

import '../core/models/lyric_model.dart';
import '../core/models/playlist.dart';
import '../core/models/track.dart';
import '../core/models/webdav_config.dart';
import '../core/storage/db_helper.dart';
import '../core/storage/prefs_service.dart';
import 'webdav_service.dart';

class BackupResult {
  final bool ok;
  final String message;

  const BackupResult({required this.ok, required this.message});
}

/// 一键备份/恢复收藏、听歌习惯、歌单与歌词样式到 WebDAV（不含任何密码或 API Key）
class BackupService {
  static const String backupDir = '/PeanutBackup';
  static const String backupFileName = 'peanut_music_backup.json';

  final WebDavService _webDav;
  final PrefsService _prefs;

  BackupService(this._webDav, this._prefs);

  String get _remoteBackupPath => p.posix.join(backupDir, backupFileName);

  /// Build portable backup payload keyed by track remotePath (safe across reinstalls).
  static Map<String, dynamic> buildBackupPayload({
    required List<Track> tracks,
    required List<SmartPlaylist> playlists,
    required LyricStyleConfig lyricStyle,
  }) {
    final idToPath = {for (final t in tracks) t.id: t.remotePath};
    final trackStates = <Map<String, dynamic>>[];
    for (final t in tracks) {
      if (t.isFavorite || t.playCount > 0) {
        trackStates.add({
          'remotePath': t.remotePath,
          'isFavorite': t.isFavorite,
          'playCount': t.playCount,
          'lastPlayedAt': t.lastPlayedAt,
        });
      }
    }

    final exportedPlaylists = playlists.map((pl) {
      final paths = pl.trackIds
          .map((id) => idToPath[id])
          .whereType<String>()
          .toList();
      return {
        'id': pl.id,
        'name': pl.name,
        'description': pl.description,
        'moodTag': pl.moodTag,
        'trackPaths': paths,
        'isAiGenerated': pl.isAiGenerated,
        'updatedAt': pl.updatedAt,
      };
    }).toList();

    return {
      'schemaVersion': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'lyricStyle': lyricStyle.toJson(),
      'trackStates': trackStates,
      'playlists': exportedPlaylists,
    };
  }

  Future<BackupResult> backupToWebDav(WebDavConfig config) async {
    if (!config.isValid) {
      return const BackupResult(ok: false, message: '请先配置并连接 WebDAV 服务器');
    }
    try {
      final tracks = await DbHelper.instance.getAllTracks();
      final playlists = await DbHelper.instance.getAllPlaylists();
      final lyricStyle = await _prefs.loadLyricStyle();

      final payload = buildBackupPayload(
        tracks: tracks,
        playlists: playlists,
        lyricStyle: lyricStyle,
      );

      await _webDav.ensureDirectory(config, backupDir);
      final ok = await _webDav.uploadTextFile(
        config,
        _remoteBackupPath,
        const JsonEncoder.withIndent('  ').convert(payload),
      );
      if (!ok) {
        return const BackupResult(ok: false, message: '上传备份文件到 WebDAV 失败');
      }

      final stateCount = (payload['trackStates'] as List).length;
      return BackupResult(
        ok: true,
        message:
            '备份成功：$stateCount 条收藏/听歌习惯、${playlists.length} 个歌单已保存至 $_remoteBackupPath',
      );
    } catch (e) {
      return BackupResult(ok: false, message: '备份失败：$e');
    }
  }

  Future<BackupResult> restoreFromWebDav(WebDavConfig config) async {
    if (!config.isValid) {
      return const BackupResult(ok: false, message: '请先配置并连接 WebDAV 服务器');
    }
    try {
      final raw = await _webDav.readTextFile(config, _remoteBackupPath);
      if (raw == null || raw.trim().isEmpty) {
        return BackupResult(
          ok: false,
          message: '未在 WebDAV 找到备份文件 $_remoteBackupPath',
        );
      }
      final data = jsonDecode(raw) as Map<String, dynamic>;

      // 1. Restore lyric style
      if (data['lyricStyle'] is Map<String, dynamic>) {
        final style = LyricStyleConfig.fromJson(
          data['lyricStyle'] as Map<String, dynamic>,
        );
        await _prefs.saveLyricStyle(style);
      }

      // 2. Restore track favorites & play counts
      final tracks = await DbHelper.instance.getAllTracks();
      final pathToTrack = {for (final t in tracks) t.remotePath: t};
      var restoredTracks = 0;
      final updatedTracks = <Track>[];

      final rawStates = data['trackStates'] as List<dynamic>? ?? const [];
      for (final item in rawStates) {
        if (item is! Map<String, dynamic>) continue;
        final path = item['remotePath'] as String?;
        if (path == null) continue;
        final existing = pathToTrack[path];
        if (existing == null) continue;
        final isFav = item['isFavorite'] as bool? ?? existing.isFavorite;
        final playCount = (item['playCount'] as num?)?.toInt() ?? 0;
        final lastPlayed = (item['lastPlayedAt'] as num?)?.toInt() ?? 0;
        updatedTracks.add(
          existing.copyWith(
            isFavorite: isFav || existing.isFavorite,
            playCount:
                playCount > existing.playCount ? playCount : existing.playCount,
            lastPlayedAt: lastPlayed > existing.lastPlayedAt
                ? lastPlayed
                : existing.lastPlayedAt,
          ),
        );
        restoredTracks++;
      }
      if (updatedTracks.isNotEmpty) {
        await DbHelper.instance.upsertTracks(updatedTracks);
      }

      // 3. Restore playlists
      var restoredPlaylists = 0;
      final rawPlaylists = data['playlists'] as List<dynamic>? ?? const [];
      for (final item in rawPlaylists) {
        if (item is! Map<String, dynamic>) continue;
        final paths = (item['trackPaths'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList();
        final ids = paths
            .map((rp) => pathToTrack[rp]?.id)
            .whereType<String>()
            .toList();
        if (ids.isEmpty) continue;
        final pl = SmartPlaylist(
          id: (item['id'] ?? '').toString(),
          name: (item['name'] ?? '恢复歌单').toString(),
          description: (item['description'] ?? '').toString(),
          moodTag: (item['moodTag'] ?? '雅集').toString(),
          trackIds: ids,
          isAiGenerated: item['isAiGenerated'] as bool? ?? true,
          updatedAt: (item['updatedAt'] as num?)?.toInt() ??
              DateTime.now().millisecondsSinceEpoch,
        );
        await DbHelper.instance.upsertPlaylist(pl);
        restoredPlaylists++;
      }

      return BackupResult(
        ok: true,
        message: '恢复成功：同步了 $restoredTracks 条收藏/听歌记录与 $restoredPlaylists 个歌单',
      );
    } catch (e) {
      return BackupResult(ok: false, message: '恢复失败：$e');
    }
  }
}
