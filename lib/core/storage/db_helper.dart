import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/playlist.dart';
import '../models/track.dart';

class DbHelper {
  DbHelper._();
  static final DbHelper instance = DbHelper._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, 'fn_music_library.db');
    _db = await openDatabase(
      fullPath,
      version: 3,
      onCreate: (db, version) async {
        await _createTracksTable(db);
        await _createPlaylistsTable(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createPlaylistsTable(db);
        }
        if (oldVersion < 3) {
          await db.execute(
            'ALTER TABLE tracks ADD COLUMN play_count INTEGER DEFAULT 0',
          );
          await db.execute(
            'ALTER TABLE tracks ADD COLUMN last_played_at INTEGER DEFAULT 0',
          );
        }
      },
    );
    return _db!;
  }

  Future<void> _createTracksTable(Database db) async {
    await db.execute('''
      CREATE TABLE tracks (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        artist TEXT NOT NULL,
        album TEXT NOT NULL,
        remote_path TEXT NOT NULL UNIQUE,
        folder_path TEXT NOT NULL,
        file_size INTEGER DEFAULT 0,
        format TEXT DEFAULT 'MP3',
        duration_ms INTEGER DEFAULT 0,
        cover_remote_path TEXT,
        cover_url TEXT,
        lyric_remote_path TEXT,
        local_audio_path TEXT,
        local_cover_path TEXT,
        is_favorite INTEGER DEFAULT 0,
        is_scraped INTEGER DEFAULT 0,
        play_count INTEGER DEFAULT 0,
        last_played_at INTEGER DEFAULT 0,
        updated_at INTEGER DEFAULT 0
      )
    ''');
    await db.execute('CREATE INDEX idx_tracks_artist ON tracks(artist)');
    await db.execute('CREATE INDEX idx_tracks_album ON tracks(album)');
    await db.execute('CREATE INDEX idx_tracks_folder ON tracks(folder_path)');
  }

  Future<void> _createPlaylistsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS playlists (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        description TEXT DEFAULT '',
        mood_tag TEXT DEFAULT '雅集',
        track_ids_json TEXT NOT NULL,
        is_ai_generated INTEGER DEFAULT 1,
        updated_at INTEGER DEFAULT 0
      )
    ''');
  }

  Future<List<Track>> getAllTracks() async {
    final db = await database;
    final rows = await db.query('tracks', orderBy: 'title COLLATE NOCASE ASC');
    return rows.map(Track.fromDbMap).toList();
  }

  Future<void> upsertTracks(List<Track> tracks) async {
    if (tracks.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final track in tracks) {
      batch.insert(
        'tracks',
        track.toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> upsertTrack(Track track) async {
    final db = await database;
    await db.insert(
      'tracks',
      track.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> toggleFavorite(String trackId, bool isFavorite) async {
    final db = await database;
    await db.update(
      'tracks',
      {'is_favorite': isFavorite ? 1 : 0},
      where: 'id = ?',
      whereArgs: [trackId],
    );
  }

  Future<void> recordTrackPlay(String trackId, int timestampMs) async {
    final db = await database;
    await db.rawUpdate(
      'UPDATE tracks SET play_count = COALESCE(play_count, 0) + 1, last_played_at = ? WHERE id = ?',
      [timestampMs, trackId],
    );
  }

  Future<void> updateLocalAudioPath(String trackId, String? localPath) async {
    final db = await database;
    await db.update(
      'tracks',
      {'local_audio_path': localPath},
      where: 'id = ?',
      whereArgs: [trackId],
    );
  }

  Future<void> clearAllTracks() async {
    final db = await database;
    await db.delete('tracks');
  }

  Future<void> deleteTracksByIds(List<String> ids) async {
    if (ids.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final id in ids) {
      batch.delete('tracks', where: 'id = ?', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
  }

  // ── Smart Playlists ────────────────────────────────────────────────────────

  Future<List<SmartPlaylist>> getAllPlaylists() async {
    final db = await database;
    final rows = await db.query('playlists', orderBy: 'updated_at DESC');
    return rows.map(SmartPlaylist.fromDbMap).toList();
  }

  Future<void> replaceAiPlaylists(List<SmartPlaylist> playlists) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('playlists', where: 'is_ai_generated = ?', whereArgs: [1]);
      for (final pl in playlists) {
        await txn.insert(
          'playlists',
          pl.toDbMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> upsertPlaylist(SmartPlaylist playlist) async {
    final db = await database;
    await db.insert(
      'playlists',
      playlist.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deletePlaylist(String id) async {
    final db = await database;
    await db.delete('playlists', where: 'id = ?', whereArgs: [id]);
  }
}
