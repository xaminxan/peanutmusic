class OnlineTrack {
  final String id;
  final String title;
  final String artist;
  final String album;
  final String? coverUrl;
  final String? downloadUrl;
  final String sourceName;
  final int durationMs;
  final String format;

  const OnlineTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    this.coverUrl,
    this.downloadUrl,
    required this.sourceName,
    this.durationMs = 0,
    this.format = 'M4A',
  });
}

/// User-configurable custom online music API source (plugin-style).
/// The search URL template supports `{keyword}` placeholder.
/// Expected JSON response: list or object containing a list at [resultsField],
/// with item keys matching [titleField], [artistField], [albumField], [urlField], [coverField].
class CustomMusicSource {
  final String id;
  final String name;
  final String searchUrlTemplate;
  final String resultsField;
  final String titleField;
  final String artistField;
  final String albumField;
  final String urlField;
  final String coverField;
  final bool enabled;

  const CustomMusicSource({
    required this.id,
    required this.name,
    required this.searchUrlTemplate,
    this.resultsField = 'results',
    this.titleField = 'title',
    this.artistField = 'artist',
    this.albumField = 'album',
    this.urlField = 'url',
    this.coverField = 'cover',
    this.enabled = true,
  });

  static const CustomMusicSource itunesBuiltin = CustomMusicSource(
    id: 'builtin_itunes',
    name: 'iTunes 公开曲库 (试听/元数据)',
    searchUrlTemplate:
        'https://itunes.apple.com/search?term={keyword}&media=music&entity=song&limit=25',
    resultsField: 'results',
    titleField: 'trackName',
    artistField: 'artistName',
    albumField: 'collectionName',
    urlField: 'previewUrl',
    coverField: 'artworkUrl100',
    enabled: true,
  );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'searchUrlTemplate': searchUrlTemplate,
        'resultsField': resultsField,
        'titleField': titleField,
        'artistField': artistField,
        'albumField': albumField,
        'urlField': urlField,
        'coverField': coverField,
        'enabled': enabled,
      };

  factory CustomMusicSource.fromJson(Map<String, dynamic> json) =>
      CustomMusicSource(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '自定义音源',
        searchUrlTemplate: json['searchUrlTemplate'] as String? ?? '',
        resultsField: json['resultsField'] as String? ?? 'results',
        titleField: json['titleField'] as String? ?? 'title',
        artistField: json['artistField'] as String? ?? 'artist',
        albumField: json['albumField'] as String? ?? 'album',
        urlField: json['urlField'] as String? ?? 'url',
        coverField: json['coverField'] as String? ?? 'cover',
        enabled: json['enabled'] as bool? ?? true,
      );
}

enum DownloadStatus {
  queued,
  downloading,
  uploadingToNas,
  completed,
  failed,
}

class DownloadTaskItem {
  final String id;
  final String title;
  final String artist;
  final double progress;
  final DownloadStatus status;
  final String? message;

  const DownloadTaskItem({
    required this.id,
    required this.title,
    required this.artist,
    this.progress = 0,
    this.status = DownloadStatus.queued,
    this.message,
  });

  DownloadTaskItem copyWith({
    double? progress,
    DownloadStatus? status,
    String? message,
  }) {
    return DownloadTaskItem(
      id: id,
      title: title,
      artist: artist,
      progress: progress ?? this.progress,
      status: status ?? this.status,
      message: message ?? this.message,
    );
  }
}
