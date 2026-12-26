import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';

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

  AudioPlayer get rawPlayer => _player;

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  Stream<bool> get playingStream => _player.playingStream;

  Future<void> _ensureSession() async {
    if (_sessionReady) return;
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    _sessionReady = true;
  }

  Future<void> playTrack(Track track, WebDavConfig config) async {
    await _ensureSession();

    if (track.isDownloaded && await File(track.localAudioPath!).exists()) {
      await _player.setFilePath(track.localAudioPath!);
    } else {
      final url = config.buildUrl(track.remotePath);
      final source = AudioSource.uri(
        Uri.parse(url),
        headers: config.authHeaders,
      );
      await _player.setAudioSource(source);
    }
    await _player.play();
  }

  Future<void> togglePlayPause() async {
    if (_player.playing) {
      await _player.pause();
    } else {
      await _player.play();
    }
  }

  Future<void> seek(Duration position) async {
    await _player.seek(position);
  }

  Future<void> dispose() async {
    await _player.dispose();
  }
}
