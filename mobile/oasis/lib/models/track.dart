class Track {
  final String id;
  final String? identifier;
  final String? filename;
  final String title;
  final String artist;
  final String album;
  final String albumCover;
  final String releaseDate;
  final String genre;
  final int duration;
  final int downloads;
  final String? streamUrl;
  final String source;
  String? localPath;

  Track({
    required this.id,
    this.identifier,
    this.filename,
    required this.title,
    required this.artist,
    required this.album,
    required this.albumCover,
    required this.releaseDate,
    required this.genre,
    required this.duration,
    this.downloads = 0,
    this.streamUrl,
    this.source = 'internet_archive',
    this.localPath,
  });

  /// True for search-result items (collections/albums) that can be expanded into MP3 tracks.
  bool get isExpandableItem =>
      !id.startsWith('ia_') &&
      (streamUrl == null || streamUrl!.isEmpty) &&
      (identifier != null && identifier!.isNotEmpty);

  factory Track.fromJson(Map<String, dynamic> json) {
    final rawId = json['id']?.toString() ?? '';
    return Track(
      id: rawId,
      identifier: json['identifier']?.toString(),
      filename: json['filename']?.toString(),
      title: json['title'] as String? ?? 'Untitled',
      artist: json['artist'] as String? ?? 'Unknown Artist',
      album: json['album'] as String? ?? '',
      albumCover: json['album_cover'] as String? ?? '',
      releaseDate: json['release_date']?.toString() ?? '',
      genre: json['genre'] as String? ?? '',
      duration: (json['duration'] as num?)?.toInt() ?? 0,
      downloads: (json['downloads'] as num?)?.toInt() ?? 0,
      streamUrl: json['stream_url'] as String?,
      source: json['source'] as String? ?? 'internet_archive',
      localPath: json['local_path'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'identifier': identifier,
      'filename': filename,
      'title': title,
      'artist': artist,
      'album': album,
      'album_cover': albumCover,
      'release_date': releaseDate,
      'genre': genre,
      'duration': duration,
      'downloads': downloads,
      'stream_url': streamUrl,
      'source': source,
      'local_path': localPath,
    };
  }

  Map<String, dynamic> toApiJson() {
    return {
      'id': id,
      'title': title,
      'artist': artist,
      'album': album,
      'album_cover': albumCover,
      'duration': duration,
    };
  }

  Track copyWith({
    String? localPath,
    bool clearLocalPath = false,
  }) {
    return Track(
      id: id,
      identifier: identifier,
      filename: filename,
      title: title,
      artist: artist,
      album: album,
      albumCover: albumCover,
      releaseDate: releaseDate,
      genre: genre,
      duration: duration,
      downloads: downloads,
      streamUrl: streamUrl,
      source: source,
      localPath: clearLocalPath ? null : (localPath ?? this.localPath),
    );
  }

  String get formattedDuration {
    if (duration <= 0) return '—';
    final d = Duration(seconds: duration);
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final hours = d.inHours;
    final minutes = twoDigits(d.inMinutes.remainder(60));
    final seconds = twoDigits(d.inSeconds.remainder(60));
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }
}
