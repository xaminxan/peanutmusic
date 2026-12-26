import 'dart:convert';

class SmartPlaylist {
  final String id;
  final String name;
  final String description;
  final String moodTag;
  final List<String> trackIds;
  final bool isAiGenerated;
  final int updatedAt;

  const SmartPlaylist({
    required this.id,
    required this.name,
    required this.description,
    this.moodTag = '雅集',
    required this.trackIds,
    this.isAiGenerated = true,
    this.updatedAt = 0,
  });

  SmartPlaylist copyWith({
    String? name,
    String? description,
    String? moodTag,
    List<String>? trackIds,
    int? updatedAt,
  }) {
    return SmartPlaylist(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      moodTag: moodTag ?? this.moodTag,
      trackIds: trackIds ?? this.trackIds,
      isAiGenerated: isAiGenerated,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'name': name,
        'description': description,
        'mood_tag': moodTag,
        'track_ids_json': jsonEncode(trackIds),
        'is_ai_generated': isAiGenerated ? 1 : 0,
        'updated_at': updatedAt,
      };

  factory SmartPlaylist.fromDbMap(Map<String, dynamic> map) {
    List<String> ids = const [];
    try {
      final raw = map['track_ids_json'] as String? ?? '[]';
      ids = (jsonDecode(raw) as List<dynamic>).map((e) => e.toString()).toList();
    } catch (_) {}
    return SmartPlaylist(
      id: map['id'] as String,
      name: map['name'] as String? ?? '未命名雅集',
      description: map['description'] as String? ?? '',
      moodTag: map['mood_tag'] as String? ?? '雅集',
      trackIds: ids,
      isAiGenerated: (map['is_ai_generated'] as int? ?? 1) == 1,
      updatedAt: map['updated_at'] as int? ?? 0,
    );
  }
}
