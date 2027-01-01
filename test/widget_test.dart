import 'package:flutter_test/flutter_test.dart';
import 'package:fn_music/core/models/lyric_model.dart';
import 'package:fn_music/core/models/playlist.dart';
import 'package:fn_music/core/models/subsonic_config.dart';
import 'package:fn_music/core/models/track.dart';
import 'package:fn_music/core/models/update_config.dart';
import 'package:fn_music/core/storage/prefs_service.dart';
import 'package:fn_music/services/ai_skill_service.dart';
import 'package:fn_music/services/backup_service.dart';
import 'package:fn_music/services/lyric_service.dart';
import 'package:fn_music/services/subsonic_service.dart';
import 'package:fn_music/services/update_service.dart';

void main() {
  test('Track.parseFileName parses artist and title cleanly', () {
    final res = Track.parseFileName('01. 周杰伦 - 七里香.flac');
    expect(res.artist, '周杰伦');
    expect(res.title, '七里香');
  });

  test('LyricService.parseLrc merges bilingual lines and respects offset', () {
    const raw = '''
[ti:Test]
[offset:500]
[00:10.00]Hello world
[00:10.00]你好世界
[00:20.50]Second line
''';
    final doc = LyricService.parseLrc(raw);
    expect(doc.isSynced, isTrue);
    expect(doc.offsetMs, 500);
    expect(doc.lines.length, 2);
    expect(doc.lines.first.text, 'Hello world');
    expect(doc.lines.first.translation, '你好世界');
    expect(
      LyricService.findActiveIndex(doc, const Duration(seconds: 21), 0),
      1,
    );
  });

  test('UpdateService.isNewerVersion compares semver correctly', () {
    expect(UpdateService.isNewerVersion('v1.0.2', '1.0.1'), isTrue);
    expect(UpdateService.isNewerVersion('1.1.0', '1.0.9'), isTrue);
    expect(UpdateService.isNewerVersion('v1.0.1', '1.0.1'), isFalse);
    expect(UpdateService.isNewerVersion('1.0.0', '1.0.1'), isFalse);
  });

  test('UpdateConfig defaults to GitHub repo and migrates legacy json', () {
    const cfg = UpdateConfig();
    expect(cfg.sourceType, UpdateSourceType.github);
    expect(cfg.githubRepo, 'xaminxan/peanutmusic');

    final migrated = UpdateConfig.fromJson(const {
      'useWebDavSource': true,
      'webDavUpdateDir': '/MyUpdates',
    });
    expect(migrated.sourceType, UpdateSourceType.webDav);
    expect(migrated.webDavUpdateDir, '/MyUpdates');
  });

  test('AiSkillService parses Retry-After and formats HTTP errors', () {
    expect(AiSkillService.parseRetryAfterSeconds('5'), 5);
    expect(AiSkillService.parseRetryAfterSeconds('120'), 30);
    expect(AiSkillService.parseRetryAfterSeconds(null), isNull);

    expect(
      AiSkillService.formatHttpError(429, 'rate limit exceeded'),
      contains('每分钟限流'),
    );
    expect(
      AiSkillService.formatHttpError(402, null),
      contains('余额不足'),
    );
    expect(
      AiSkillService.formatHttpError(401, null),
      contains('API Key 无效'),
    );

    final curated = AiSkillService.parseCuratedJson(
      '```json\n{"title":"雨夜清听","intro":"细雨听琴","indices":[0,2,5]}\n```',
    );
    expect(curated['title'], '雨夜清听');
    expect(curated['indices'], [0, 2, 5]);
  });

  test('Track persists playCount and lastPlayedAt for listening habits', () {
    const t = Track(
      id: 't1',
      title: '七里香',
      artist: '周杰伦',
      album: '七里香',
      remotePath: '/Music/七里香.flac',
      folderPath: '/Music',
      playCount: 7,
      lastPlayedAt: 1700000000000,
    );
    final restored = Track.fromDbMap(t.toDbMap());
    expect(restored.playCount, 7);
    expect(restored.lastPlayedAt, 1700000000000);
  });

  test('PrefsService sanitizes secrets and serializes PlaybackSnapshot', () {
    final safeWebDav = PrefsService.sanitizeWebDavJson({
      'serverUrl': 'https://nas.local',
      'username': 'admin',
      'password': 'super-secret-password',
    });
    expect(safeWebDav['password'], isEmpty);
    expect(safeWebDav['username'], 'admin');

    final safeAi = PrefsService.sanitizeAiJson({
      'baseUrl': 'https://api.deepseek.com/v1',
      'apiKey': 'sk-secret-key',
    });
    expect(safeAi['apiKey'], isEmpty);

    const snap = PlaybackSnapshot(
      trackIds: ['a', 'b', 'c'],
      currentIndex: 1,
      positionMs: 42000,
    );
    final decoded = PlaybackSnapshot.fromJson(snap.toJson());
    expect(decoded.trackIds, ['a', 'b', 'c']);
    expect(decoded.currentIndex, 1);
    expect(decoded.positionMs, 42000);
  });

  test('BackupService builds portable payload without credentials', () {
    const t = Track(
      id: 'id1',
      title: '晴天',
      artist: '周杰伦',
      album: '叶惠美',
      remotePath: '/Music/周杰伦/晴天.flac',
      folderPath: '/Music/周杰伦',
      isFavorite: true,
      playCount: 5,
    );
    const pl = SmartPlaylist(
      id: 'manual_1',
      name: '通勤必听',
      description: '自建歌单',
      moodTag: '自建',
      trackIds: ['id1'],
      isAiGenerated: false,
    );
    final payload = BackupService.buildBackupPayload(
      tracks: const [t],
      playlists: const [pl],
      lyricStyle: const LyricStyleConfig(),
    );
    expect(payload['schemaVersion'], 1);
    expect((payload['trackStates'] as List).length, 1);
    final exportedPl = (payload['playlists'] as List).first as Map;
    expect(exportedPl['trackPaths'], ['/Music/周杰伦/晴天.flac']);
    expect(payload.containsKey('password'), isFalse);
    expect(payload.containsKey('apiKey'), isFalse);
  });

  test('SubsonicConfig generates auth URLs and parses songs cleanly', () {
    const cfg = SubsonicConfig(
      enabled: true,
      serverUrl: 'http://192.168.1.10:4533/',
      username: 'peanut',
      password: 'secret',
      transcodePreset: 'mp3_320',
    );
    final streamUrl = cfg.buildStreamUrl('song-42');
    expect(streamUrl, contains('/rest/stream'));
    expect(streamUrl, contains('id=song-42'));
    expect(streamUrl, contains('format=mp3'));
    expect(streamUrl, contains('maxBitRate=320'));

    final track = SubsonicService.parseSongToTrack(
      const {
        'id': 'song-42',
        'title': '稻香',
        'artist': '周杰伦',
        'album': '魔杰座',
        'suffix': 'flac',
        'duration': 223,
        'coverArt': 'al-9',
      },
      cfg,
    );
    expect(SubsonicService.isSubsonicPath(track.remotePath), isTrue);
    expect(SubsonicService.extractSongId(track.remotePath), 'song-42');
    expect(track.format, 'FLAC');
    expect(track.coverUrl, contains('/rest/getCoverArt'));
  });

  test('Track.parseFileName handles unspaced dash and LyricService scores duration', () {
    final res = Track.parseFileName('蔡子伊-七百年后.mp3');
    expect(res.artist, '蔡子伊');
    expect(res.title, '七百年后');

    final exactScore = LyricService.scoreCandidate(
      candidateTitle: '七百年后',
      candidateArtist: '蔡子伊',
      candidateDurationSec: 267,
      hasSynced: true,
      queryTitle: '七百年后',
      queryArtist: '蔡子伊',
      targetDurationSec: 266,
    );
    final wrongLiveScore = LyricService.scoreCandidate(
      candidateTitle: '七百年后',
      candidateArtist: '蔡子伊',
      candidateDurationSec: 320,
      hasSynced: true,
      queryTitle: '七百年后',
      queryArtist: '蔡子伊',
      targetDurationSec: 266,
    );
    expect(exactScore, greaterThan(wrongLiveScore));

    final shortDoc = LyricService.parseLrc('[00:05.00]纯音乐，请欣赏');
    expect(
      LyricService.isLyricSuspicious(shortDoc, audioDurationMs: 240000),
      isTrue,
    );

    // Base64 of UTF-8 BOM + "[00:01.00]测试歌词"
    final decoded = LyricService.decodeKugouBase64Lrc(
      '77u/WzAwOjAxLjAwXea1i+ivleatjOivjQ==',
    );
    expect(decoded, '[00:01.00]测试歌词');
  });
}
