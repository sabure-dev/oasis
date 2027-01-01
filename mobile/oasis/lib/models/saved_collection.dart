import 'package:oasis/models/track.dart';

enum SavedCollectionKind { artist, album }

/// Explicitly saved Artist or Album entry stored locally in LocalStore.
class SavedCollection {
  final String id;
  final SavedCollectionKind kind;
  final String title;
  final String subtitle;
  final String coverUrl;
  final String? identifier;
  final List<Track> sampleTracks;
  final DateTime savedAt;

  SavedCollection({
    required this.id,
    required this.kind,
    required this.title,
    this.subtitle = '',
    this.coverUrl = '',
    this.identifier,
    this.sampleTracks = const [],
    DateTime? savedAt,
  }) : savedAt = savedAt ?? DateTime.now();

  static String artistKey(String name) =>
      'artist:${name.trim().toLowerCase()}';

  static String albumKey({
    String? identifier,
    required String title,
    required String artist,
  }) {
    final cleanId = identifier?.trim();
    if (cleanId != null && cleanId.isNotEmpty) {
      return 'album:id:${cleanId.toLowerCase()}';
    }
    return 'album:${title.trim().toLowerCase()}::${artist.trim().toLowerCase()}';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'title': title,
        'subtitle': subtitle,
        'cover_url': coverUrl,
        'identifier': identifier,
        'sample_tracks': sampleTracks.map((t) => t.toJson()).toList(),
        'saved_at': savedAt.toIso8601String(),
      };

  factory SavedCollection.fromJson(Map<String, dynamic> json) {
    final kindRaw = (json['kind'] as String?) ?? 'album';
    final kind = kindRaw == 'artist'
        ? SavedCollectionKind.artist
        : SavedCollectionKind.album;
    final rawTracks = json['sample_tracks'] as List<dynamic>? ?? const [];
    final tracks = rawTracks
        .whereType<Map>()
        .map((m) => Track.fromJson(Map<String, dynamic>.from(m)))
        .toList();
    return SavedCollection(
      id: (json['id'] as String?) ?? '',
      kind: kind,
      title: (json['title'] as String?) ?? '',
      subtitle: (json['subtitle'] as String?) ?? '',
      coverUrl: (json['cover_url'] as String?) ?? '',
      identifier: json['identifier'] as String?,
      sampleTracks: tracks,
      savedAt: DateTime.tryParse((json['saved_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}
