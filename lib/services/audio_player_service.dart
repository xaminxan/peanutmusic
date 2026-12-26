import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import '../core/models/track.dart';
import '../core/models/webdav_config.dart';

enum PlayRepeatMode {
  all,
  one,
  shuffle,
}

class AudioPlayerService {
  final AudioPlayer _player = AudioPlayer();
  bool _sessionReady = false;
  ConcatenatingAudioSource? _playlist;

  AudioPlayer get rawPlayer => _player;

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  Stream<bool> get playingStream => _player.playingStream;
  Stream<int?> get currentIndexStream => _player.currentIndexStream;

  Future<void> _ensureSession() async {
    if (_sessionReady) return;
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    _sessionReady = true;
  }

  MediaItem _buildMediaItem(Track track, WebDavConfig config) {
    Uri? artUri;
    if (track.localCoverPath != null && track.localCoverPath!.isNotEmpty) {
      artUri = Uri.file(track.localCoverPath!);
    } else if (track.coverUrl != null && track.coverUrl!.startsWith('http')) {
      artUri = Uri.tryParse(track.coverUrl!);
    }
    return MediaItem(
      id: track.id,
      title: track.title,
      artist: track.artist,
      album: track.album,
      artUri: artUri,
    );
  }

  AudioSource _buildAudioSource(Track track, WebDavConfig config) {
    final tag = _buildMediaItem(track, config);
    if (track.isDownloaded &&
        track.localAudioPath != null &&
        File(track.localAudioPath!).existsSync()) {
      return AudioSource.file(track.localAudioPath!, tag: tag);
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
    Duration? initialPosition,
    bool autoPlay = true,
  }) async {
    if (tracks.isEmpty) return;
    await _ensureSession();

    final sources = tracks.map((t) => _buildAudioSource(t, config)).toList();
    _playlist = ConcatenatingAudioSource(
      useLazyPreparation: true,
      children: sources,
    );
    await _player.setAudioSource(
      _playlist!,
      initialIndex: initialIndex.clamp(0, tracks.length - 1),
      initialPosition: initialPosition ?? Duration.zero,
    );
    if (autoPlay) {
      await _player.play();
    }
  }

  Future<void> insertNext(
    int insertIndex,
    Track track,
    WebDavConfig config,
  ) async {
    final pl = _playlist;
    if (pl == null) return;
    final safeIdx = insertIndex.clamp(0, pl.length);
    await pl.insert(safeIdx, _buildAudioSource(track, config));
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
