void registerMediaSessionHandlers({
  required void Function() onPlay,
  required void Function() onPause,
  required void Function() onPrevious,
  required void Function() onNext,
  required void Function(Duration position) onSeekTo,
}) {}

void updateMediaSessionMetadata({
  required String title,
  required String artist,
  required String album,
  required String artworkUrl,
}) {}

void updateMediaSessionPlaybackState({required bool playing}) {}

void updateMediaSessionPosition({
  required Duration position,
  required Duration duration,
  double playbackRate = 1.0,
}) {}
