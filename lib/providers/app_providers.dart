import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../core/models/ai_config.dart';
import '../core/models/lyric_model.dart';
import '../core/models/online_source.dart';
import '../core/models/playlist.dart';
import '../core/models/subsonic_config.dart';
import '../core/models/track.dart';
import '../core/models/update_config.dart';
import '../core/models/webdav_config.dart';
import '../core/storage/db_helper.dart';
import '../core/storage/prefs_service.dart';
import '../core/theme/app_theme.dart';
import '../services/ai_skill_service.dart';
import '../services/audio_cache_service.dart';
import '../services/audio_player_service.dart';
import '../services/backup_service.dart';
import '../services/download_service.dart';
import '../services/lyric_service.dart';
import '../services/scraper_service.dart';
import '../services/subsonic_service.dart';
import '../services/update_service.dart';
import '../services/webdav_service.dart';

// ── Services ─────────────────────────────────────────────────────────────────

final prefsServiceProvider = Provider((ref) => PrefsService());
final webDavServiceProvider = Provider((ref) => WebDavService());
final aiSkillServiceProvider = Provider((ref) => AiSkillService());
final updateServiceProvider = Provider((ref) => UpdateService());
final subsonicServiceProvider = Provider((ref) => SubsonicService());
final audioCacheServiceProvider = Provider((ref) => AudioCacheService());
final backupServiceProvider = Provider(
  (ref) => BackupService(
    ref.read(webDavServiceProvider),
    ref.read(prefsServiceProvider),
  ),
);
final lyricServiceProvider =
    Provider((ref) => LyricService(ref.read(webDavServiceProvider)));
final scraperServiceProvider = Provider(
  (ref) => ScraperService(
    ref.read(webDavServiceProvider),
    ref.read(lyricServiceProvider),
    ref.read(aiSkillServiceProvider),
  ),
);
final downloadServiceProvider = Provider(
  (ref) => DownloadService(
    ref.read(webDavServiceProvider),
    ref.read(lyricServiceProvider),
  ),
);
final audioPlayerServiceProvider = Provider((ref) {
  final service = AudioPlayerService(ref.read(audioCacheServiceProvider));
  ref.onDispose(service.dispose);
  return service;
});

// ── Preloaded Initial Config Providers (overridden in main.dart) ─────────────

final initialWebDavConfigProvider = Provider<WebDavConfig>(
  (_) => const WebDavConfig(),
);
final initialAiConfigProvider = Provider<AiConfig>(
  (_) => const AiConfig(),
);
final initialLyricStyleProvider = Provider<LyricStyleConfig>(
  (_) => const LyricStyleConfig(),
);
final initialOnlineSourcesProvider = Provider<List<CustomMusicSource>>(
  (_) => const [CustomMusicSource.itunesBuiltin],
);
final initialUpdateConfigProvider = Provider<UpdateConfig>(
  (_) => const UpdateConfig(),
);
final initialSubsonicConfigProvider = Provider<SubsonicConfig>(
  (_) => const SubsonicConfig(),
);
final initialThemeModeProvider = Provider<AppThemeMode>(
  (_) => AppThemeMode.jinShui,
);

class UpdateConfigNotifier extends StateNotifier<UpdateConfig> {
  final PrefsService _prefs;
  UpdateConfigNotifier(this._prefs, super.initial);

  Future<void> save(UpdateConfig config) async {
    state = config;
    await _prefs.saveUpdateConfig(config);
  }
}

final updateConfigProvider =
    StateNotifierProvider<UpdateConfigNotifier, UpdateConfig>(
  (ref) => UpdateConfigNotifier(
    ref.read(prefsServiceProvider),
    ref.read(initialUpdateConfigProvider),
  ),
);

class SubsonicConfigNotifier extends StateNotifier<SubsonicConfig> {
  final PrefsService _prefs;
  SubsonicConfigNotifier(this._prefs, super.initial);

  Future<void> save(SubsonicConfig config) async {
    state = config;
    await _prefs.saveSubsonicConfig(config);
  }
}

final subsonicConfigProvider =
    StateNotifierProvider<SubsonicConfigNotifier, SubsonicConfig>(
  (ref) => SubsonicConfigNotifier(
    ref.read(prefsServiceProvider),
    ref.read(initialSubsonicConfigProvider),
  ),
);

class ThemeModeNotifier extends StateNotifier<AppThemeMode> {
  final PrefsService _prefs;
  ThemeModeNotifier(this._prefs, super.initial);

  Future<void> setMode(AppThemeMode mode) async {
    AppTheme.applySystemUi(mode);
    state = mode;
    await _prefs.saveThemeMode(mode);
  }
}

final themeModeProvider =
    StateNotifierProvider<ThemeModeNotifier, AppThemeMode>(
  (ref) => ThemeModeNotifier(
    ref.read(prefsServiceProvider),
    ref.read(initialThemeModeProvider),
  ),
);

// ── WebDAV Config ────────────────────────────────────────────────────────────

class WebDavConfigNotifier extends StateNotifier<WebDavConfig> {
  final PrefsService _prefs;
  WebDavConfigNotifier(this._prefs, super.initial);

  Future<void> save(WebDavConfig config) async {
    state = config;
    await _prefs.saveWebDavConfig(config);
  }
}

final webDavConfigProvider =
    StateNotifierProvider<WebDavConfigNotifier, WebDavConfig>(
  (ref) => WebDavConfigNotifier(
    ref.read(prefsServiceProvider),
    ref.read(initialWebDavConfigProvider),
  ),
);

// ── AI Config ────────────────────────────────────────────────────────────────

class AiConfigNotifier extends StateNotifier<AiConfig> {
  final PrefsService _prefs;
  AiConfigNotifier(this._prefs, super.initial);

  Future<void> save(AiConfig config) async {
    state = config;
    await _prefs.saveAiConfig(config);
  }
}

final aiConfigProvider = StateNotifierProvider<AiConfigNotifier, AiConfig>(
  (ref) => AiConfigNotifier(
    ref.read(prefsServiceProvider),
    ref.read(initialAiConfigProvider),
  ),
);

// ── Lyric Style Config ───────────────────────────────────────────────────────

class LyricStyleNotifier extends StateNotifier<LyricStyleConfig> {
  final PrefsService _prefs;
  LyricStyleNotifier(this._prefs, super.initial);

  Future<void> update(LyricStyleConfig style) async {
    state = style;
    await _prefs.saveLyricStyle(style);
  }

  Future<void> reset() async {
    const defaults = LyricStyleConfig();
    state = defaults;
    await _prefs.saveLyricStyle(defaults);
  }
}

final lyricStyleProvider =
    StateNotifierProvider<LyricStyleNotifier, LyricStyleConfig>(
  (ref) => LyricStyleNotifier(
    ref.read(prefsServiceProvider),
    ref.read(initialLyricStyleProvider),
  ),
);

// ── Custom Online Sources ────────────────────────────────────────────────────

class OnlineSourcesNotifier extends StateNotifier<List<CustomMusicSource>> {
  final PrefsService _prefs;
  OnlineSourcesNotifier(this._prefs, super.initial);

  Future<void> addSource(CustomMusicSource source) async {
    final next = [...state, source];
    state = next;
    await _prefs.saveOnlineSources(next);
  }

  Future<void> toggleSource(String id) async {
    final next = [
      for (final s in state)
        if (s.id == id)
          CustomMusicSource(
            id: s.id,
            name: s.name,
            searchUrlTemplate: s.searchUrlTemplate,
            resultsField: s.resultsField,
            titleField: s.titleField,
            artistField: s.artistField,
            albumField: s.albumField,
            urlField: s.urlField,
            coverField: s.coverField,
            enabled: !s.enabled,
          )
        else
          s,
    ];
    state = next;
    await _prefs.saveOnlineSources(next);
  }
}

final onlineSourcesProvider =
    StateNotifierProvider<OnlineSourcesNotifier, List<CustomMusicSource>>(
  (ref) => OnlineSourcesNotifier(
    ref.read(prefsServiceProvider),
    ref.read(initialOnlineSourcesProvider),
  ),
);

// ── Library State ────────────────────────────────────────────────────────────

class LibraryState {
  final List<Track> tracks;
  final bool isScanning;
  final String scanStatus;
  final String? errorMessage;

  const LibraryState({
    this.tracks = const [],
    this.isScanning = false,
    this.scanStatus = '',
    this.errorMessage,
  });

  LibraryState copyWith({
    List<Track>? tracks,
    bool? isScanning,
    String? scanStatus,
    String? errorMessage,
  }) {
    return LibraryState(
      tracks: tracks ?? this.tracks,
      isScanning: isScanning ?? this.isScanning,
      scanStatus: scanStatus ?? this.scanStatus,
      errorMessage: errorMessage,
    );
  }
}

class LibraryNotifier extends StateNotifier<LibraryState> {
  final Ref _ref;
  LibraryNotifier(this._ref) : super(const LibraryState()) {
    loadLocalTracks();
  }

  Future<void> loadLocalTracks() async {
    final list = await DbHelper.instance.getAllTracks();
    state = state.copyWith(tracks: list);
  }

  Future<void> syncFromWebDav() async {
    final config = _ref.read(webDavConfigProvider);
    if (!config.isValid) {
      state = state.copyWith(errorMessage: '请先在「设置」中配置 WebDAV 服务器连接');
      return;
    }
    state = state.copyWith(
      isScanning: true,
      scanStatus: '正在连接 WebDAV 服务器...',
      errorMessage: null,
    );
    try {
      final existing = {for (final t in state.tracks) t.id: t};
      final seenIds = <String>{};
      var addedCount = 0;

      List<Track> mergeBatch(List<Track> batch) {
        return batch.map((t) {
          seenIds.add(t.id);
          final old = existing[t.id];
          if (old == null) {
            addedCount++;
            return t;
          }
          return t.copyWith(
            isFavorite: old.isFavorite,
            localAudioPath: old.localAudioPath,
            localCoverPath: old.localCoverPath,
            coverUrl: t.coverUrl ?? old.coverUrl,
            title: old.isScraped && !t.isScraped ? old.title : t.title,
            artist: old.isScraped && !t.isScraped ? old.artist : t.artist,
            album: old.isScraped && !t.isScraped ? old.album : t.album,
            isScraped: t.isScraped || old.isScraped,
            playCount: old.playCount,
            lastPlayedAt: old.lastPlayedAt,
          );
        }).toList();
      }

      await _ref.read(webDavServiceProvider).scanMusicLibrary(
        config,
        onProgress: (dir, count) {
          state = state.copyWith(
            scanStatus: '正在寻音 $dir（已录 $count 曲）',
          );
        },
        onBatchFound: (batch) async {
          final mergedBatch = mergeBatch(batch);
          await DbHelper.instance.upsertTracks(mergedBatch);
          final liveList = await DbHelper.instance.getAllTracks();
          state = state.copyWith(tracks: liveList);
        },
      );

      // Incremental cleanup: remove remote-only tracks deleted from WebDAV
      var removedCount = 0;
      if (seenIds.isNotEmpty) {
        final staleIds = existing.values
            .where((t) => !t.isDownloaded && !seenIds.contains(t.id))
            .map((t) => t.id)
            .toList();
        if (staleIds.isNotEmpty) {
          await DbHelper.instance.deleteTracksByIds(staleIds);
          removedCount = staleIds.length;
        }
      }

      final fresh = await DbHelper.instance.getAllTracks();
      final delta = (addedCount > 0 || removedCount > 0)
          ? '（+$addedCount / -$removedCount）'
          : '';
      state = state.copyWith(
        tracks: fresh,
        isScanning: false,
        scanStatus: '藏曲同步完毕，共收录 ${fresh.length} 曲$delta',
      );
    } catch (e) {
      state = state.copyWith(
        isScanning: false,
        scanStatus: '',
        errorMessage: '扫描失败: $e',
      );
    }
  }

  Future<void> syncFromSubsonic() async {
    final cfg = _ref.read(subsonicConfigProvider);
    if (!cfg.isValid) {
      state = state.copyWith(errorMessage: '请先在设置页开启并填写 Subsonic / Navidrome 信息');
      return;
    }
    state = state.copyWith(
      isScanning: true,
      scanStatus: '正在连接 Subsonic / Navidrome...',
      errorMessage: null,
    );
    try {
      final existing = {for (final t in state.tracks) t.id: t};
      final fetched = await _ref.read(subsonicServiceProvider).syncTracks(
        cfg,
        onProgress: (msg) => state = state.copyWith(scanStatus: msg),
      );
      final merged = fetched.map((t) {
        final old = existing[t.id];
        if (old == null) return t;
        return t.copyWith(
          isFavorite: old.isFavorite,
          playCount: old.playCount,
          lastPlayedAt: old.lastPlayedAt,
          localAudioPath: old.localAudioPath,
        );
      }).toList();
      await DbHelper.instance.upsertTracks(merged);
      final fresh = await DbHelper.instance.getAllTracks();
      state = state.copyWith(
        tracks: fresh,
        isScanning: false,
        scanStatus: 'Navidrome/Subsonic 同步完成，共获取 ${merged.length} 曲',
      );
    } catch (e) {
      state = state.copyWith(
        isScanning: false,
        scanStatus: '',
        errorMessage: 'Subsonic 同步失败: $e',
      );
    }
  }

  Future<void> upsertTrack(Track track) async {
    await DbHelper.instance.upsertTrack(track);
    await loadLocalTracks();
  }

  Future<void> toggleFavorite(Track track) async {
    final nextVal = !track.isFavorite;
    await DbHelper.instance.toggleFavorite(track.id, nextVal);
    state = state.copyWith(
      tracks: [
        for (final t in state.tracks)
          if (t.id == track.id) t.copyWith(isFavorite: nextVal) else t,
      ],
    );
  }

  Future<void> recordPlay(String trackId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await DbHelper.instance.recordTrackPlay(trackId, now);
    state = state.copyWith(
      tracks: [
        for (final t in state.tracks)
          if (t.id == trackId)
            t.copyWith(playCount: t.playCount + 1, lastPlayedAt: now)
          else
            t,
      ],
    );
  }

  Future<ScrapeResult> scrapeSingleTrack(Track track) async {
    final config = _ref.read(webDavConfigProvider);
    final aiConfig = _ref.read(aiConfigProvider);
    final result = await _ref.read(scraperServiceProvider).scrapeTrack(
          track,
          config,
          aiConfig: aiConfig,
        );
    await DbHelper.instance.upsertTrack(result.updatedTrack);
    await loadLocalTracks();
    _ref
        .read(playerProvider.notifier)
        .updateCurrentTrackMetadata(result.updatedTrack);
    return result;
  }

  Future<void> downloadTrackOffline(Track track) async {
    final config = _ref.read(webDavConfigProvider);
    final savePath = await _ref
        .read(downloadServiceProvider)
        .downloadWebDavTrackOffline(track, config);
    await DbHelper.instance.updateLocalAudioPath(track.id, savePath);
    await loadLocalTracks();
  }
}

final libraryProvider = StateNotifierProvider<LibraryNotifier, LibraryState>(
  (ref) => LibraryNotifier(ref),
);

// ── Player & Dynamic Lyrics State ────────────────────────────────────────────

class PlayerControllerState {
  final List<Track> queue;
  final int currentIndex;
  final PlayRepeatMode repeatMode;
  final bool isPlaying;
  final bool isBuffering;
  final Duration position;
  final Duration duration;
  final LyricDocument lyrics;
  final bool isLoadingLyrics;
  final Color coverAccentColor;
  final double playbackSpeed;
  final Duration? sleepTimerRemaining;
  final bool stopAfterCurrentTrack;
  final String? errorMessage;

  const PlayerControllerState({
    this.queue = const [],
    this.currentIndex = -1,
    this.repeatMode = PlayRepeatMode.all,
    this.isPlaying = false,
    this.isBuffering = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.lyrics = const LyricDocument(),
    this.isLoadingLyrics = false,
    this.coverAccentColor = AppTheme.celestialBlue,
    this.playbackSpeed = 1.0,
    this.sleepTimerRemaining,
    this.stopAfterCurrentTrack = false,
    this.errorMessage,
  });

  Track? get currentTrack =>
      (currentIndex >= 0 && currentIndex < queue.length)
          ? queue[currentIndex]
          : null;

  PlayerControllerState copyWith({
    List<Track>? queue,
    int? currentIndex,
    PlayRepeatMode? repeatMode,
    bool? isPlaying,
    bool? isBuffering,
    Duration? position,
    Duration? duration,
    LyricDocument? lyrics,
    bool? isLoadingLyrics,
    Color? coverAccentColor,
    double? playbackSpeed,
    Duration? sleepTimerRemaining,
    bool clearSleepTimer = false,
    bool? stopAfterCurrentTrack,
    String? errorMessage,
  }) {
    return PlayerControllerState(
      queue: queue ?? this.queue,
      currentIndex: currentIndex ?? this.currentIndex,
      repeatMode: repeatMode ?? this.repeatMode,
      isPlaying: isPlaying ?? this.isPlaying,
      isBuffering: isBuffering ?? this.isBuffering,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      lyrics: lyrics ?? this.lyrics,
      isLoadingLyrics: isLoadingLyrics ?? this.isLoadingLyrics,
      coverAccentColor: coverAccentColor ?? this.coverAccentColor,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      sleepTimerRemaining: clearSleepTimer
          ? null
          : (sleepTimerRemaining ?? this.sleepTimerRemaining),
      stopAfterCurrentTrack:
          stopAfterCurrentTrack ?? this.stopAfterCurrentTrack,
      errorMessage: errorMessage,
    );
  }
}

class PlayerController extends StateNotifier<PlayerControllerState> {
  static const MethodChannel _nativeChannel =
      MethodChannel('com.fnmusic.app/updater');

  final Ref _ref;
  final List<StreamSubscription<dynamic>> _subs = [];
  Timer? _sleepTimer;
  int _lastSavedPosSec = -1;
  bool _restoring = false;
  bool _hasLoadedNativeQueue = false;
  final Set<String> _autoHealedTrackIds = {};

  PlayerController(this._ref) : super(const PlayerControllerState()) {
    final audio = _ref.read(audioPlayerServiceProvider);
    _subs.add(
      audio.positionStream.listen((pos) {
        state = state.copyWith(position: pos);
        final sec = pos.inSeconds;
        if ((sec - _lastSavedPosSec).abs() >= 5 && state.queue.isNotEmpty) {
          _lastSavedPosSec = sec;
          unawaited(_persistPlaybackSnapshot());
        }
      }),
    );
    _subs.add(
      audio.durationStream.listen((dur) {
        if (dur != null) {
          state = state.copyWith(duration: dur);
          if (dur.inSeconds >= 15) {
            unawaited(_autoCheckAndHealCurrentTrack(dur));
          }
        }
      }),
    );
    _subs.add(
      audio.currentIndexStream.listen((idx) {
        if (idx == null || _restoring) return;
        if (idx >= 0 && idx < state.queue.length && idx != state.currentIndex) {
          if (state.stopAfterCurrentTrack) {
            state = state.copyWith(
              stopAfterCurrentTrack: false,
              clearSleepTimer: true,
            );
            unawaited(audio.pause());
          }
          state = state.copyWith(currentIndex: idx, position: Duration.zero);
          final track = state.currentTrack;
          if (track != null) {
            final config = _ref.read(webDavConfigProvider);
            audio.prefetchTrackToCache(track, config);
            unawaited(_loadLyrics(track, config));
            unawaited(_extractCoverAccent(track, config));
            unawaited(_ref.read(libraryProvider.notifier).recordPlay(track.id));
            unawaited(_persistPlaybackSnapshot());
            unawaited(_syncNativeWidget());
          }
        }
      }),
    );
    _subs.add(
      audio.playerStateStream.listen((ps) {
        final buffering = ps.processingState == ProcessingState.loading ||
            ps.processingState == ProcessingState.buffering;
        final wasPlaying = state.isPlaying;
        state = state.copyWith(
          isPlaying: ps.playing,
          isBuffering: buffering,
        );
        if (wasPlaying && !ps.playing && state.queue.isNotEmpty) {
          unawaited(_persistPlaybackSnapshot());
        }
        if (wasPlaying != ps.playing) {
          unawaited(_syncNativeWidget());
        }
        if (ps.processingState == ProcessingState.completed) {
          _handleTrackCompleted();
        }
      }),
    );

    unawaited(_restoreLastPlayback());
  }

  Future<void> _restoreLastPlayback() async {
    try {
      final snap = await _ref.read(prefsServiceProvider).loadPlaybackSnapshot();
      if (snap == null || snap.trackIds.isEmpty) return;
      final allTracks = await DbHelper.instance.getAllTracks();
      if (allTracks.isEmpty) return;
      final byId = {for (final t in allTracks) t.id: t};
      final restoredQueue =
          snap.trackIds.map((id) => byId[id]).whereType<Track>().toList();
      if (restoredQueue.isEmpty) return;
      final safeIdx = snap.currentIndex.clamp(0, restoredQueue.length - 1);
      final safePos = Duration(milliseconds: snap.positionMs.clamp(0, 86400000));

      _restoring = true;
      state = state.copyWith(
        queue: restoredQueue,
        currentIndex: safeIdx,
        position: safePos,
      );
      final config = _ref.read(webDavConfigProvider);
      final track = restoredQueue[safeIdx];
      unawaited(_loadLyrics(track, config));
      unawaited(_extractCoverAccent(track, config));

      final subCfg = _ref.read(subsonicConfigProvider);
      if (config.isValid || subCfg.isValid || track.isDownloaded) {
        await _ref.read(audioPlayerServiceProvider).setQueue(
              restoredQueue,
              safeIdx,
              config,
              subsonicConfig: subCfg,
              initialPosition: safePos,
              autoPlay: false,
            );
        _hasLoadedNativeQueue = true;
      }
    } catch (_) {
    } finally {
      _restoring = false;
    }
  }

  Future<void> _persistPlaybackSnapshot() async {
    if (state.queue.isEmpty || state.currentIndex < 0) return;
    try {
      final ids = state.queue.take(200).map((t) => t.id).toList();
      final idx = state.currentIndex.clamp(0, ids.length - 1);
      await _ref.read(prefsServiceProvider).savePlaybackSnapshot(
            PlaybackSnapshot(
              trackIds: ids,
              currentIndex: idx,
              positionMs: state.position.inMilliseconds,
            ),
          );
    } catch (_) {}
  }

  Future<void> playQueue(List<Track> tracks, int index) async {
    if (tracks.isEmpty || index < 0 || index >= tracks.length) return;
    final config = _ref.read(webDavConfigProvider);
    final track = tracks[index];

    _restoring = true;
    state = state.copyWith(
      queue: tracks,
      currentIndex: index,
      errorMessage: null,
      position: Duration.zero,
    );
    unawaited(_loadLyrics(track, config));
    unawaited(_extractCoverAccent(track, config));

    try {
      final audio = _ref.read(audioPlayerServiceProvider);
      final subCfg = _ref.read(subsonicConfigProvider);
      await audio.setQueue(
        tracks,
        index,
        config,
        subsonicConfig: subCfg,
        autoPlay: true,
      );
      await audio.setRepeatMode(state.repeatMode);
      await audio.setSpeed(state.playbackSpeed);
      _hasLoadedNativeQueue = true;
      unawaited(_ref.read(libraryProvider.notifier).recordPlay(track.id));
      unawaited(_persistPlaybackSnapshot());
      unawaited(_syncNativeWidget());
    } catch (e) {
      state = state.copyWith(errorMessage: '播放失败: $e');
    } finally {
      _restoring = false;
    }
  }

  /// Insert a track to play immediately after the current track.
  Future<void> insertNext(Track track) async {
    if (state.queue.isEmpty || state.currentIndex < 0) {
      await playQueue([track], 0);
      return;
    }
    final insertIdx = (state.currentIndex + 1).clamp(0, state.queue.length);
    final nextQueue = List<Track>.from(state.queue)..insert(insertIdx, track);
    state = state.copyWith(queue: nextQueue);
    final config = _ref.read(webDavConfigProvider);
    if (_hasLoadedNativeQueue) {
      await _ref.read(audioPlayerServiceProvider).insertNext(
            insertIdx,
            track,
            config,
            subsonicConfig: _ref.read(subsonicConfigProvider),
          );
    }
    unawaited(_persistPlaybackSnapshot());
  }

  /// Remove a track from the live queue.
  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= state.queue.length) return;
    final nextQueue = List<Track>.from(state.queue)..removeAt(index);
    var nextIdx = state.currentIndex;
    if (nextQueue.isEmpty) {
      nextIdx = -1;
    } else if (index < nextIdx) {
      nextIdx -= 1;
    } else if (nextIdx >= nextQueue.length) {
      nextIdx = nextQueue.length - 1;
    }
    state = state.copyWith(queue: nextQueue, currentIndex: nextIdx);
    if (_hasLoadedNativeQueue) {
      await _ref.read(audioPlayerServiceProvider).removeAt(index);
    }
    unawaited(_persistPlaybackSnapshot());
  }

  /// Reorder tracks inside the live queue (newIndex already adjusted by onReorderItem).
  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    if (oldIndex < 0 || oldIndex >= state.queue.length) return;
    final target = newIndex.clamp(0, state.queue.length - 1);
    if (oldIndex == target) return;

    final nextQueue = List<Track>.from(state.queue);
    final moved = nextQueue.removeAt(oldIndex);
    nextQueue.insert(target, moved);

    var nextIdx = state.currentIndex;
    if (nextIdx == oldIndex) {
      nextIdx = target;
    } else if (oldIndex < nextIdx && target >= nextIdx) {
      nextIdx -= 1;
    } else if (oldIndex > nextIdx && target <= nextIdx) {
      nextIdx += 1;
    }
    state = state.copyWith(queue: nextQueue, currentIndex: nextIdx);
    if (_hasLoadedNativeQueue) {
      await _ref.read(audioPlayerServiceProvider).move(oldIndex, target);
    }
    unawaited(_persistPlaybackSnapshot());
  }

  Future<void> setPlaybackSpeed(double speed) async {
    final clamped = speed.clamp(0.5, 2.0);
    state = state.copyWith(playbackSpeed: clamped);
    await _ref.read(audioPlayerServiceProvider).setSpeed(clamped);
  }

  Future<bool> openSystemEqualizer() async {
    try {
      final ok = await _nativeChannel.invokeMethod<bool>('openEqualizer');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _syncNativeWidget() async {
    final track = state.currentTrack;
    try {
      await _nativeChannel.invokeMethod<bool>('updateWidget', {
        'title': track?.title ?? '花生音乐',
        'subtitle': track != null ? '${track.artist} · ${track.album}' : '轻触开启私有无损曲库',
        'isPlaying': state.isPlaying,
      });
    } catch (_) {}
  }

  /// Set a countdown sleep timer or stop after the current track finishes.
  void setSleepTimer(Duration? duration, {bool afterCurrentTrack = false}) {
    _sleepTimer?.cancel();
    _sleepTimer = null;

    if (afterCurrentTrack) {
      state = state.copyWith(
        stopAfterCurrentTrack: true,
        clearSleepTimer: true,
      );
      return;
    }

    if (duration == null || duration.inSeconds <= 0) {
      state = state.copyWith(
        stopAfterCurrentTrack: false,
        clearSleepTimer: true,
      );
      return;
    }

    state = state.copyWith(
      stopAfterCurrentTrack: false,
      sleepTimerRemaining: duration,
    );
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final current = state.sleepTimerRemaining;
      if (current == null || current.inSeconds <= 1) {
        timer.cancel();
        _sleepTimer = null;
        state = state.copyWith(clearSleepTimer: true);
        unawaited(_ref.read(audioPlayerServiceProvider).pause());
      } else {
        state = state.copyWith(
          sleepTimerRemaining: Duration(seconds: current.inSeconds - 1),
        );
      }
    });
  }

  Future<void> _loadLyrics(Track track, WebDavConfig config) async {
    state = state.copyWith(
      isLoadingLyrics: true,
      lyrics: const LyricDocument(),
    );
    final doc = await _ref
        .read(lyricServiceProvider)
        .loadLyricsForTrack(track, config);
    if (state.currentTrack?.id == track.id) {
      state = state.copyWith(lyrics: doc, isLoadingLyrics: false);
    }
  }

  Future<void> reloadCurrentLyrics({bool forceOnline = false}) async {
    final track = state.currentTrack;
    if (track == null) return;
    final config = _ref.read(webDavConfigProvider);
    state = state.copyWith(isLoadingLyrics: true);

    if (forceOnline) {
      final durSec = state.duration.inSeconds > 10
          ? state.duration.inSeconds
          : (track.durationMs > 0 ? (track.durationMs / 1000).round() : null);
      final raw = await _ref.read(lyricServiceProvider).fetchOnlineLyrics(
            title: track.title,
            artist: track.artist,
            album: track.album,
            durationSec: durSec,
          );
      if (raw != null && raw.trim().isNotEmpty) {
        await _ref
            .read(lyricServiceProvider)
            .saveLyricsForTrack(track, raw, config);
        final doc =
            LyricService.parseLrc(raw, source: LyricSource.onlineScraped);
        state = state.copyWith(lyrics: doc, isLoadingLyrics: false);
        return;
      }
    }

    final doc = await _ref
        .read(lyricServiceProvider)
        .loadLyricsForTrack(track, config);
    state = state.copyWith(lyrics: doc, isLoadingLyrics: false);
  }

  /// Auto-check loaded lyrics against real audio duration; if missing or mismatched,
  /// automatically fetch duration-matched lyrics (using AI name-cleaning if enabled)
  /// and fill missing cover art in the background.
  Future<void> _autoCheckAndHealCurrentTrack(Duration audioDuration) async {
    final track = state.currentTrack;
    if (track == null) return;
    if (_autoHealedTrackIds.contains(track.id)) return;
    _autoHealedTrackIds.add(track.id);

    // Wait briefly if initial lyric load is still in flight
    for (var i = 0; i < 10 && state.isLoadingLyrics; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    if (state.currentTrack?.id != track.id) return;

    final config = _ref.read(webDavConfigProvider);
    final aiConfig = _ref.read(aiConfigProvider);
    final lyricSuspicious = LyricService.isLyricSuspicious(
      state.lyrics,
      audioDurationMs: audioDuration.inMilliseconds,
    );

    if (lyricSuspicious) {
      var qTitle = track.title;
      var qArtist = track.artist;

      // Fast local parse for unspaced "Artist-Title"
      if (qArtist == '未知歌手') {
        final parsed = Track.parseFileName(qTitle);
        if (parsed.artist != '未知歌手') {
          qTitle = parsed.title;
          qArtist = parsed.artist;
        }
      }

      // If AI is enabled and metadata still looks uncleaned, ask AI Skill to clean it
      if (aiConfig.isReady &&
          aiConfig.useAiForScraping &&
          (!track.isScraped || qArtist == '未知歌手')) {
        final cleaned = await _ref
            .read(aiSkillServiceProvider)
            .cleanMetadataSkill(aiConfig, track);
        if (cleaned != null) {
          qTitle = cleaned.title;
          qArtist = cleaned.artist;
        }
      }

      final betterRaw = await _ref.read(lyricServiceProvider).fetchOnlineLyrics(
            title: qTitle,
            artist: qArtist,
            album: track.album,
            durationSec: audioDuration.inSeconds,
          );
      if (betterRaw != null &&
          betterRaw.trim().isNotEmpty &&
          state.currentTrack?.id == track.id) {
        final betterDoc = LyricService.parseLrc(
          betterRaw,
          source: LyricSource.onlineScraped,
        );
        if (betterDoc.isSynced && betterDoc.lines.length >= 4) {
          await _ref
              .read(lyricServiceProvider)
              .saveLyricsForTrack(track, betterRaw, config);
          state = state.copyWith(lyrics: betterDoc);
        }
      }
    }

    // If cover art is also missing, quietly scrape cover/metadata in background
    if (track.coverRemotePath == null &&
        track.coverUrl == null &&
        !track.isScraped) {
      try {
        final res = await _ref
            .read(libraryProvider.notifier)
            .scrapeSingleTrack(
              track.copyWith(durationMs: audioDuration.inMilliseconds),
            );
        if (state.currentTrack?.id == track.id) {
          updateCurrentTrackMetadata(res.updatedTrack);
          unawaited(_extractCoverAccent(res.updatedTrack, config));
        }
      } catch (_) {}
    }
  }

  Future<void> applyLyricCandidate(LyricCandidate candidate) async {
    final track = state.currentTrack;
    if (track == null || candidate.bestLyrics.trim().isEmpty) return;
    final config = _ref.read(webDavConfigProvider);
    await _ref
        .read(lyricServiceProvider)
        .saveLyricsForTrack(track, candidate.bestLyrics, config);
    final doc = LyricService.parseLrc(
      candidate.bestLyrics,
      source: LyricSource.onlineScraped,
    );
    state = state.copyWith(lyrics: doc);
  }

  Future<String> aiTranslateCurrentLyrics() async {
    final raw = state.lyrics.rawLrc;
    if (raw == null || raw.trim().isEmpty) {
      throw Exception('当前暂无可翻译的 LRC 歌词');
    }
    final aiConfig = _ref.read(aiConfigProvider);
    final translated = await _ref
        .read(aiSkillServiceProvider)
        .translateLyricsSkill(aiConfig, raw);
    final doc = LyricService.parseLrc(
      translated,
      source: LyricSource.aiEnhanced,
    );
    state = state.copyWith(lyrics: doc);
    return '灵枢 AI 双语译注已完成';
  }

  Future<void> _extractCoverAccent(Track track, WebDavConfig config) async {
    try {
      ImageProvider? provider;
      if (track.localCoverPath != null &&
          await File(track.localCoverPath!).exists()) {
        provider = FileImage(File(track.localCoverPath!));
      } else if (track.coverRemotePath != null && config.isValid) {
        provider = CachedNetworkImageProvider(
          config.buildUrl(track.coverRemotePath!),
          headers: config.authHeaders,
        );
      } else if (track.coverUrl != null && track.coverUrl!.isNotEmpty) {
        provider = CachedNetworkImageProvider(track.coverUrl!);
      }
      if (provider == null) {
        state = state.copyWith(coverAccentColor: AppTheme.cinnabarRed);
        return;
      }
      final scheme = await ColorScheme.fromImageProvider(
        provider: provider,
        brightness: Brightness.dark,
      );
      if (state.currentTrack?.id == track.id) {
        state = state.copyWith(coverAccentColor: scheme.primary);
      }
    } catch (_) {
      state = state.copyWith(coverAccentColor: AppTheme.cinnabarRed);
    }
  }

  Future<void> togglePlayPause() async {
    if (!_hasLoadedNativeQueue && state.queue.isNotEmpty) {
      await playQueue(state.queue, state.currentIndex.clamp(0, state.queue.length - 1));
      return;
    }
    await _ref.read(audioPlayerServiceProvider).togglePlayPause();
  }

  Future<void> seek(Duration pos) async {
    await _ref.read(audioPlayerServiceProvider).seek(pos);
  }

  Future<void> next() async {
    if (state.queue.isEmpty) return;
    if (_hasLoadedNativeQueue) {
      await _ref.read(audioPlayerServiceProvider).seekToNext();
      return;
    }
    final nextIdx = (state.currentIndex + 1) % state.queue.length;
    await playQueue(state.queue, nextIdx);
  }

  Future<void> previous() async {
    if (state.queue.isEmpty) return;
    if (state.position.inSeconds > 3) {
      await seek(Duration.zero);
      return;
    }
    if (_hasLoadedNativeQueue) {
      await _ref.read(audioPlayerServiceProvider).seekToPrevious();
      return;
    }
    final prevIdx =
        (state.currentIndex - 1 + state.queue.length) % state.queue.length;
    await playQueue(state.queue, prevIdx);
  }

  void cycleRepeatMode() {
    final values = PlayRepeatMode.values;
    final next = values[(state.repeatMode.index + 1) % values.length];
    state = state.copyWith(repeatMode: next);
    unawaited(_ref.read(audioPlayerServiceProvider).setRepeatMode(next));
  }

  void updateCurrentTrackMetadata(Track updated) {
    final nextQueue = [
      for (final t in state.queue)
        if (t.id == updated.id) updated else t,
    ];
    state = state.copyWith(queue: nextQueue);
  }

  Future<void> _handleTrackCompleted() async {
    if (state.stopAfterCurrentTrack) {
      state = state.copyWith(stopAfterCurrentTrack: false);
      await _ref.read(audioPlayerServiceProvider).pause();
    }
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}

final playerProvider =
    StateNotifierProvider<PlayerController, PlayerControllerState>(
  (ref) => PlayerController(ref),
);

// ── Download Queue State ─────────────────────────────────────────────────────

class DownloadQueueNotifier extends StateNotifier<List<DownloadTaskItem>> {
  final Ref _ref;
  DownloadQueueNotifier(this._ref) : super(const []);

  Future<void> enqueueOnlineDownload(OnlineTrack online) async {
    final task = DownloadTaskItem(
      id: online.id,
      title: online.title,
      artist: online.artist,
      status: DownloadStatus.queued,
    );
    state = [task, ...state.where((e) => e.id != online.id)];

    try {
      final config = _ref.read(webDavConfigProvider);
      final downloadedTrack =
          await _ref.read(downloadServiceProvider).downloadOnlineTrack(
        online,
        config,
        onProgress: (progress, status) {
          _updateTask(
            online.id,
            progress: progress,
            status: status,
          );
        },
      );
      await _ref.read(libraryProvider.notifier).upsertTrack(downloadedTrack);
      _updateTask(
        online.id,
        progress: 1.0,
        status: DownloadStatus.completed,
        message: config.isValid && config.autoUploadDownloads
            ? '已下载并同步回 WebDAV'
            : '已下载到本地曲库',
      );
    } catch (e) {
      _updateTask(
        online.id,
        status: DownloadStatus.failed,
        message: e.toString(),
      );
    }
  }

  void _updateTask(
    String id, {
    double? progress,
    DownloadStatus? status,
    String? message,
  }) {
    state = [
      for (final item in state)
        if (item.id == id)
          item.copyWith(progress: progress, status: status, message: message)
        else
          item,
    ];
  }
}

final downloadQueueProvider =
    StateNotifierProvider<DownloadQueueNotifier, List<DownloadTaskItem>>(
  (ref) => DownloadQueueNotifier(ref),
);

// ── AI Smart Playlists State ─────────────────────────────────────────────────

class PlaylistsState {
  final List<SmartPlaylist> playlists;
  final bool isGenerating;
  final String progressText;
  final String? errorMessage;

  const PlaylistsState({
    this.playlists = const [],
    this.isGenerating = false,
    this.progressText = '',
    this.errorMessage,
  });

  PlaylistsState copyWith({
    List<SmartPlaylist>? playlists,
    bool? isGenerating,
    String? progressText,
    String? errorMessage,
  }) {
    return PlaylistsState(
      playlists: playlists ?? this.playlists,
      isGenerating: isGenerating ?? this.isGenerating,
      progressText: progressText ?? this.progressText,
      errorMessage: errorMessage,
    );
  }
}

class PlaylistsNotifier extends StateNotifier<PlaylistsState> {
  final Ref _ref;
  PlaylistsNotifier(this._ref) : super(const PlaylistsState()) {
    loadPlaylists();
  }

  Future<void> loadPlaylists() async {
    final list = await DbHelper.instance.getAllPlaylists();
    state = state.copyWith(playlists: list);
  }

  Future<void> generateWithAi({String customHint = ''}) async {
    final tracks = _ref.read(libraryProvider).tracks;
    final aiConfig = _ref.read(aiConfigProvider);
    if (tracks.isEmpty) {
      state = state.copyWith(errorMessage: '请先扫描同步曲库，再生成 AI 歌单');
      return;
    }
    if (!aiConfig.isReady) {
      state = state.copyWith(errorMessage: '请先在「设置 → 灵枢 AI」中开启并填写 API Key');
      return;
    }

    state = state.copyWith(
      isGenerating: true,
      progressText: '正在唤醒灵枢 AI 研读曲库...',
      errorMessage: null,
    );
    try {
      final generated = await _ref
          .read(aiSkillServiceProvider)
          .generateSmartPlaylistsSkill(
            aiConfig,
            tracks,
            customCategoriesHint: customHint,
            onProgress: (msg) {
              state = state.copyWith(progressText: msg);
            },
          );
      await DbHelper.instance.replaceAiPlaylists(generated);
      final saved = await DbHelper.instance.getAllPlaylists();
      state = state.copyWith(
        playlists: saved,
        isGenerating: false,
        progressText: '已自动生成 ${saved.length} 个雅集歌单',
      );
    } catch (e) {
      state = state.copyWith(
        isGenerating: false,
        progressText: '',
        errorMessage: 'AI 建单失败：$e',
      );
    }
  }

  Future<void> generateHabitPlaylistWithAi({int maxTracks = 80}) async {
    final tracks = _ref.read(libraryProvider).tracks;
    final aiConfig = _ref.read(aiConfigProvider);
    if (tracks.isEmpty) {
      state = state.copyWith(errorMessage: '请先扫描同步曲库，再生成偏好歌单');
      return;
    }
    if (!aiConfig.isReady) {
      state = state.copyWith(errorMessage: '请先在「设置 → 灵枢 AI」中开启并填写 API Key');
      return;
    }

    state = state.copyWith(
      isGenerating: true,
      progressText: '正在分析你的常听习惯与收藏画像...',
      errorMessage: null,
    );
    try {
      final playlist = await _ref
          .read(aiSkillServiceProvider)
          .generateHabitTastePlaylistSkill(
            aiConfig,
            tracks,
            maxTracks: maxTracks,
            onProgress: (msg) {
              state = state.copyWith(progressText: msg);
            },
          );
      await DbHelper.instance.upsertPlaylist(playlist);
      final saved = await DbHelper.instance.getAllPlaylists();
      state = state.copyWith(
        playlists: saved,
        isGenerating: false,
        progressText: '已生成个人常听同类歌单「${playlist.name}」（${playlist.trackIds.length} 首）',
      );
    } catch (e) {
      state = state.copyWith(
        isGenerating: false,
        progressText: '',
        errorMessage: '偏好歌单生成失败：$e',
      );
    }
  }

  Future<SmartPlaylist> createManualPlaylist(
    String name, {
    String description = '',
    List<String> initialTrackIds = const [],
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final pl = SmartPlaylist(
      id: 'manual_$now',
      name: name.trim(),
      description: description.trim().isEmpty ? '自建个人歌单' : description.trim(),
      moodTag: '自建',
      trackIds: initialTrackIds,
      isAiGenerated: false,
      updatedAt: now,
    );
    await DbHelper.instance.upsertPlaylist(pl);
    await loadPlaylists();
    return pl;
  }

  Future<void> addTrackToPlaylist(String playlistId, String trackId) async {
    final target = state.playlists.where((p) => p.id == playlistId).firstOrNull;
    if (target == null) return;
    if (target.trackIds.contains(trackId)) return;
    final updated = SmartPlaylist(
      id: target.id,
      name: target.name,
      description: target.description,
      moodTag: target.moodTag,
      trackIds: [...target.trackIds, trackId],
      isAiGenerated: target.isAiGenerated,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await DbHelper.instance.upsertPlaylist(updated);
    await loadPlaylists();
  }

  Future<void> deletePlaylist(String id) async {
    await DbHelper.instance.deletePlaylist(id);
    await loadPlaylists();
  }
}

final playlistsProvider =
    StateNotifierProvider<PlaylistsNotifier, PlaylistsState>(
  (ref) => PlaylistsNotifier(ref),
);

// ── Home Navigation & Library Category Deep-Link ─────────────────────────────

enum LibraryTabFilter {
  all,
  artists,
  albums,
  folders,
  playlists,
  favorites,
  offline,
}

final homeTabIndexProvider = StateProvider<int>((ref) => 0);

final libraryFilterProvider = StateProvider<LibraryTabFilter>(
  (ref) => LibraryTabFilter.all,
);

enum LibrarySortMode {
  title('按歌名'),
  playCount('按常听'),
  recentPlayed('按最近'),
  artist('按歌手');

  final String label;
  const LibrarySortMode(this.label);
}

final librarySortProvider = StateProvider<LibrarySortMode>(
  (ref) => LibrarySortMode.title,
);

// ── Global Background Batch Scraper (survives tab switches) ──────────────────

class BatchScrapeState {
  final bool isRunning;
  final String progressText;
  final int processed;
  final int total;
  final int succeeded;

  const BatchScrapeState({
    this.isRunning = false,
    this.progressText = '',
    this.processed = 0,
    this.total = 0,
    this.succeeded = 0,
  });

  BatchScrapeState copyWith({
    bool? isRunning,
    String? progressText,
    int? processed,
    int? total,
    int? succeeded,
  }) {
    return BatchScrapeState(
      isRunning: isRunning ?? this.isRunning,
      progressText: progressText ?? this.progressText,
      processed: processed ?? this.processed,
      total: total ?? this.total,
      succeeded: succeeded ?? this.succeeded,
    );
  }
}

class BatchScrapeNotifier extends StateNotifier<BatchScrapeState> {
  final Ref _ref;
  bool _cancelRequested = false;

  BatchScrapeNotifier(this._ref) : super(const BatchScrapeState());

  void stop() {
    if (!state.isRunning) return;
    _cancelRequested = true;
    state = state.copyWith(progressText: '正在暂停批量刮削...');
  }

  Future<void> start(List<Track> tracks) async {
    if (state.isRunning || tracks.isEmpty) return;
    _cancelRequested = false;
    state = BatchScrapeState(
      isRunning: true,
      progressText: '准备后台刮削 ${tracks.length} 首曲目...',
      processed: 0,
      total: tracks.length,
      succeeded: 0,
    );

    var successCount = 0;
    final aiEnabled = _ref.read(aiConfigProvider).isReady;

    for (var i = 0; i < tracks.length; i++) {
      if (_cancelRequested) {
        state = state.copyWith(
          isRunning: false,
          progressText: '已暂停（已完成 $i/${tracks.length}，成功补全 $successCount 首）',
        );
        return;
      }
      final t = tracks[i];
      state = state.copyWith(
        processed: i + 1,
        progressText: '(${i + 1}/${tracks.length}) 正在刮削: ${t.title}',
      );
      try {
        final res =
            await _ref.read(libraryProvider.notifier).scrapeSingleTrack(t);
        if (res.metadataMatched || res.lyricMatched) {
          successCount++;
          state = state.copyWith(succeeded: successCount);
        }
      } catch (_) {}
      if (aiEnabled && i + 1 < tracks.length && !_cancelRequested) {
        await Future<void>.delayed(const Duration(milliseconds: 800));
      }
    }

    state = state.copyWith(
      isRunning: false,
      progressText: '批量刮削完成：成功补全 $successCount / ${tracks.length} 首',
    );
  }
}

final batchScrapeProvider =
    StateNotifierProvider<BatchScrapeNotifier, BatchScrapeState>(
  (ref) => BatchScrapeNotifier(ref),
);
