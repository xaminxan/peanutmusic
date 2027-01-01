class Track {
  final String id;
  final String title;
  final String artist;
  final String album;
  final String remotePath;
  final String folderPath;
  final int fileSize;
  final String format;
  final int durationMs;
  final String? coverRemotePath;
  final String? coverUrl;
  final String? lyricRemotePath;
  final String? localAudioPath;
  final String? localCoverPath;
  final bool isFavorite;
  final bool isScraped;
  final int playCount;
  final int lastPlayedAt;
  final int updatedAt;

  const Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.remotePath,
    required this.folderPath,
    this.fileSize = 0,
    this.format = 'MP3',
    this.durationMs = 0,
    this.coverRemotePath,
    this.coverUrl,
    this.lyricRemotePath,
    this.localAudioPath,
    this.localCoverPath,
    this.isFavorite = false,
    this.isScraped = false,
    this.playCount = 0,
    this.lastPlayedAt = 0,
    this.updatedAt = 0,
  });

  bool get isDownloaded =>
      localAudioPath != null && localAudioPath!.trim().isNotEmpty;

  bool get isLossless {
    final f = format.toUpperCase();
    return f == 'FLAC' || f == 'WAV' || f == 'ALAC' || f == 'APE' || f == 'DSF';
  }

  String get formattedSize {
    if (fileSize <= 0) return '';
    if (fileSize < 1024 * 1024) {
      return '${(fileSize / 1024).toStringAsFixed(0)} KB';
    }
    return '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// Parse "Artist - Title.flac", "Artist-Title.mp3", "Artist_Title.mp3" or "01. Title.mp3".
  static ({String title, String artist}) parseFileName(String fileName) {
    final dotIdx = fileName.lastIndexOf('.');
    var base = dotIdx > 0 ? fileName.substring(0, dotIdx) : fileName;
    base = base.trim();

    // Strip leading track numbers like "01 - ", "01. ", "1、"
    base = base.replaceFirst(RegExp(r'^\d{1,3}[\.\s、_-]+'), '').trim();

    // 1. Spaced hyphen: "周杰伦 - 七里香"
    if (base.contains(' - ')) {
      final parts = base.split(' - ');
      if (parts.length >= 2) {
        final artist = parts.first.trim();
        final title = parts.sublist(1).join(' - ').trim();
        if (artist.isNotEmpty && title.isNotEmpty) {
          return (title: title, artist: artist);
        }
      }
    }

    // 2. Unspaced hyphen or full-width dash: "蔡子伊-七百年后"
    final dashMatch = RegExp(r'^([^-—–]{1,32})[-—–](.+)$').firstMatch(base);
    if (dashMatch != null) {
      final left = dashMatch.group(1)!.trim();
      final right = dashMatch.group(2)!.trim();
      if (left.isNotEmpty &&
          right.isNotEmpty &&
          !RegExp(r'^\d+$').hasMatch(left)) {
        return (title: right, artist: left);
      }
    }

    // 3. Underscore separator: "周杰伦_七里香"
    if (base.contains('_')) {
      final parts = base.split('_');
      if (parts.length == 2) {
        final left = parts[0].trim();
        final right = parts[1].trim();
        if (left.isNotEmpty &&
            right.isNotEmpty &&
            !RegExp(r'^\d+$').hasMatch(left)) {
          return (title: right, artist: left);
        }
      }
    }

    return (title: base.isEmpty ? fileName : base, artist: '未知歌手');
  }

  Track copyWith({
    String? id,
    String? title,
    String? artist,
    String? album,
    String? remotePath,
    String? folderPath,
    int? fileSize,
    String? format,
    int? durationMs,
    String? coverRemotePath,
    String? coverUrl,
    String? lyricRemotePath,
    String? localAudioPath,
    String? localCoverPath,
    bool? isFavorite,
    bool? isScraped,
    int? playCount,
    int? lastPlayedAt,
    int? updatedAt,
  }) {
    return Track(
      id: id ?? this.id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      remotePath: remotePath ?? this.remotePath,
      folderPath: folderPath ?? this.folderPath,
      fileSize: fileSize ?? this.fileSize,
      format: format ?? this.format,
      durationMs: durationMs ?? this.durationMs,
      coverRemotePath: coverRemotePath ?? this.coverRemotePath,
      coverUrl: coverUrl ?? this.coverUrl,
      lyricRemotePath: lyricRemotePath ?? this.lyricRemotePath,
      localAudioPath: localAudioPath ?? this.localAudioPath,
      localCoverPath: localCoverPath ?? this.localCoverPath,
      isFavorite: isFavorite ?? this.isFavorite,
      isScraped: isScraped ?? this.isScraped,
      playCount: playCount ?? this.playCount,
      lastPlayedAt: lastPlayedAt ?? this.lastPlayedAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'remote_path': remotePath,
        'folder_path': folderPath,
        'file_size': fileSize,
        'format': format,
        'duration_ms': durationMs,
        'cover_remote_path': coverRemotePath,
        'cover_url': coverUrl,
        'lyric_remote_path': lyricRemotePath,
        'local_audio_path': localAudioPath,
        'local_cover_path': localCoverPath,
        'is_favorite': isFavorite ? 1 : 0,
        'is_scraped': isScraped ? 1 : 0,
        'play_count': playCount,
        'last_played_at': lastPlayedAt,
        'updated_at': updatedAt,
      };

  factory Track.fromDbMap(Map<String, dynamic> map) => Track(
        id: map['id'] as String,
        title: map['title'] as String? ?? '未知歌曲',
        artist: map['artist'] as String? ?? '未知歌手',
        album: map['album'] as String? ?? '未知专辑',
        remotePath: map['remote_path'] as String,
        folderPath: map['folder_path'] as String? ?? '/',
        fileSize: map['file_size'] as int? ?? 0,
        format: map['format'] as String? ?? 'MP3',
        durationMs: map['duration_ms'] as int? ?? 0,
        coverRemotePath: map['cover_remote_path'] as String?,
        coverUrl: map['cover_url'] as String?,
        lyricRemotePath: map['lyric_remote_path'] as String?,
        localAudioPath: map['local_audio_path'] as String?,
        localCoverPath: map['local_cover_path'] as String?,
        isFavorite: (map['is_favorite'] as int? ?? 0) == 1,
        isScraped: (map['is_scraped'] as int? ?? 0) == 1,
        playCount: map['play_count'] as int? ?? 0,
        lastPlayedAt: map['last_played_at'] as int? ?? 0,
        updatedAt: map['updated_at'] as int? ?? 0,
      );
}
