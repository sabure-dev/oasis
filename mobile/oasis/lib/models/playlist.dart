class Playlist {
  final String id;
  int? remoteId;
  String name;
  String coverImage;
  List<String> trackIds;
  bool isDeleted;

  Playlist({
    required this.id,
    this.remoteId,
    required this.name,
    required this.coverImage,
    required this.trackIds,
    this.isDeleted = false,
  });

  bool get isSynced => remoteId != null;

  factory Playlist.fromJson(Map<String, dynamic> json) {
    return Playlist(
      id: json['id']?.toString() ?? '',
      remoteId: (json['remote_id'] as num?)?.toInt(),
      name: json['name'] as String? ?? '',
      coverImage: json['cover_image'] as String? ?? '',
      trackIds: (json['track_ids'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      isDeleted: json['is_deleted'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'remote_id': remoteId,
      'name': name,
      'cover_image': coverImage,
      'track_ids': trackIds,
      'is_deleted': isDeleted,
    };
  }
}
