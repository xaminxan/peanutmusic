import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import '../core/models/subsonic_config.dart';
import '../core/models/track.dart';
import '../core/models/webdav_config.dart';
import 'audio_cache_service.dart';
import 'subsonic_service.dart';

enum PlayRepeatMode {
  all,
  one,
  shuffle,
}

class AudioPlayerService {
  final AndroidEqualizer _equalizer = AndroidEqualizer();
  late final AudioPlayer _player = AudioPlayer(
    audioPipeline: AudioPipeline(
      androidAudioEffects: [_equalizer],
    ),
  );
  final AudioCacheService _cacheService;
  bool _sessionReady = false;
  ConcatenatingAudioSource? _playlist;

  AudioPlayerService(this._cacheService);

  AudioPlayer get rawPlayer => _player;
  AndroidEqualizer get equalizer => _equalizer;

  Future<void> setEqEnabled(bool enabled) async {
    if (!Platform.isAndroid) return;
    await _equalizer.setEnabled(enabled);
  }

  /// Apply normalized 5-band preset gains in dB (clamped to hardware min/max).
  Future<void> applyEqPreset(List<double> gainsDb) async {
    if (!Platform.isAndroid) return;
    await _equalizer.setEnabled(true);
    final params = await _equalizer.parameters;
    final bands = params.bands;
    for (var i = 0; i < bands.length && i < gainsDb.length; i++) {
      final clamped = gainsDb[i].clamp(params.minDecibels, params.maxDecibels);
      await bands[i].setGain(clamped);
    }
  }

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  Stream<bool> get playingStream => _player.playingStream;
  Stream<int?> get currentIndexStream => _player.currentIndexStream;

  Future<void> _ensureSession() async {
    if (_sessionReady) return;
    await _cacheService.warmUp();
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    _sessionReady = true;
  }

  MediaItem _buildMediaItem(Track track, WebDavConfig config) {
    Uri? artUri;
    if (track.localCoverPath != null && track.localCoverPath!.isNotEmpty) {
      artUri = Uri.file(track.localCoverPath!);
    } else {
      final cachedCover = _cacheService.getCachedCoverPathSync(track);
      if (cachedCover != null) {
        artUri = Uri.file(cachedCover);
      } else if (track.coverUrl != null && track.coverUrl!.startsWith('http')) {
        artUri = Uri.tryParse(track.coverUrl!);
      } else if (track.coverRemotePath != null && config.isValid) {
        _cacheService.cacheCoverInBackground(track, config);
      }
    }
    return MediaItem(
      id: track.id,
      title: track.title,
      artist: track.artist,
      album: track.album,
      artUri: artUri,
    );
  }

  AudioSource _buildAudioSource(
    Track track,
    WebDavConfig config, {
    SubsonicConfig subsonicConfig = const SubsonicConfig(),
  }) {
    final tag = _buildMediaItem(track, config);
    if (track.isDownloaded &&
        track.localAudioPath != null &&
        File(track.localAudioPath!).existsSync()) {
      return AudioSource.file(track.localAudioPath!, tag: tag);
    }
    if (SubsonicService.isSubsonicPath(track.remotePath) &&
        subsonicConfig.isValid) {
      final songId = SubsonicService.extractSongId(track.remotePath);
      final url = subsonicConfig.buildStreamUrl(songId);
      return AudioSource.uri(Uri.parse(url), tag: tag);
    }
    final cachedPath = _cacheService.getCachedPathSync(track);
    if (cachedPath != null) {
      return AudioSource.file(cachedPath, tag: tag);
    }
    final url = config.buildUrl(track.remotePath);
    return AudioSource.uri(
      Uri.parse(url),
      headers: config.authHeaders,
      tag: tag,
    );
  }

  Future<void> setQueue(
    List<Track> tracks,
    int initialIndex,
    WebDavConfig config, {
    SubsonicConfig subsonicConfig = const SubsonicConfig(),
    Duration? initialPosition,
    bool autoPlay = true,
  }) async {
    if (tracks.isEmpty) return;
    await _ensureSession();

    final sources = tracks
        .map((t) => _buildAudioSource(t, config, subsonicConfig: subsonicConfig))
        .toList();
    _playlist = ConcatenatingAudioSource(
      useLazyPreparation: true,
      children: sources,
    );
    final safeIdx = initialIndex.clamp(0, tracks.length - 1);
    await _player.setAudioSource(
      _playlist!,
      initialIndex: safeIdx,
      initialPosition: initialPosition ?? Duration.zero,
    );
    // Trigger background LRU caching for WebDAV tracks & covers
    if (!SubsonicService.isSubsonicPath(tracks[safeIdx].remotePath)) {
      _cacheService.cacheTrackInBackground(tracks[safeIdx], config);
      _cacheService.cacheCoverInBackground(tracks[safeIdx], config);
    }
    if (autoPlay) {
      await _player.play();
    }
  }

  void prefetchTrackToCache(Track track, WebDavConfig config) {
    if (!SubsonicService.isSubsonicPath(track.remotePath)) {
      _cacheService.cacheTrackInBackground(track, config);
      _cacheService.cacheCoverInBackground(track, config);
    }
  }

  Future<void> setSpeed(double speed) async {
    await _player.setSpeed(speed.clamp(0.5, 2.0));
  }

  Future<void> insertNext(
    int insertIndex,
    Track track,
    WebDavConfig config, {
    SubsonicConfig subsonicConfig = const SubsonicConfig(),
  }) async {
    final pl = _playlist;
    if (pl == null) return;
    final safeIdx = insertIndex.clamp(0, pl.length);
    await pl.insert(
      safeIdx,
      _buildAudioSource(track, config, subsonicConfig: subsonicConfig),
    );
  }

  Future<void> removeAt(int index) async {
    final pl = _playlist;
    if (pl == null || index < 0 || index >= pl.length) return;
    await pl.removeAt(index);
  }

  Future<void> move(int oldIndex, int newIndex) async {
    final pl = _playlist;
    if (pl == null ||
        oldIndex < 0 ||
        oldIndex >= pl.length ||
        newIndex < 0 ||
        newIndex >= pl.length) {
      return;
    }
    await pl.move(oldIndex, newIndex);
  }

  Future<void> seekToIndex(int index) async {
    await _player.seek(Duration.zero, index: index);
    if (!_player.playing) {
      await _player.play();
    }
  }

  Future<void> seekToNext() async {
    if (_player.hasNext) {
      await _player.seekToNext();
    }
  }

  Future<void> seekToPrevious() async {
    if (_player.hasPrevious) {
      await _player.seekToPrevious();
    }
  }

  Future<void> setRepeatMode(PlayRepeatMode mode) async {
    switch (mode) {
      case PlayRepeatMode.all:
        await _player.setShuffleModeEnabled(false);
        await _player.setLoopMode(LoopMode.all);
        break;
      case PlayRepeatMode.one:
        await _player.setShuffleModeEnabled(false);
        await _player.setLoopMode(LoopMode.one);
        break;
      case PlayRepeatMode.shuffle:
        await _player.setLoopMode(LoopMode.all);
        await _player.setShuffleModeEnabled(true);
        break;
    }
  }

  Future<void> togglePlayPause() async {
    if (_player.playing) {
      await _player.pause();
    } else {
      await _player.play();
    }
  }

  Future<void> pause() async {
    await _player.pause();
  }

  Future<void> seek(Duration position) async {
    await _player.seek(position);
  }

  Future<void> dispose() async {
    await _player.dispose();
  }
}
