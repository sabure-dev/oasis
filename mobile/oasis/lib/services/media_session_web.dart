import 'dart:js_interop';

@JS('navigator')
external _Navigator get _navigator;

@JS('MediaMetadata')
extension type _MediaMetadata._(JSObject _) implements JSObject {
  external factory _MediaMetadata(_MediaMetadataInit init);
}

extension type _MediaMetadataInit._(JSObject _) implements JSObject {
  external factory _MediaMetadataInit({
    JSString title,
    JSString artist,
    JSString album,
    JSArray<JSAny> artwork,
  });
}

extension type _MediaImage._(JSObject _) implements JSObject {
  external factory _MediaImage({
    JSString src,
    JSString sizes,
    JSString type,
  });
}

extension type _PositionState._(JSObject _) implements JSObject {
  external factory _PositionState({
    double duration,
    double playbackRate,
    double position,
  });
}

extension type _ActionDetails(JSObject _) implements JSObject {
  external JSNumber? get seekTime;
}

extension type _Navigator(JSObject _) implements JSObject {
  external _MediaSession? get mediaSession;
}

extension type _MediaSession(JSObject _) implements JSObject {
  external set metadata(_MediaMetadata? value);
  external set playbackState(JSString value);
  external void setActionHandler(JSString action, JSFunction? handler);
  external void setPositionState(_PositionState state);
}

void registerMediaSessionHandlers({
  required void Function() onPlay,
  required void Function() onPause,
  required void Function() onPrevious,
  required void Function() onNext,
  required void Function(Duration position) onSeekTo,
}) {
  final ms = _navigator.mediaSession;
  if (ms == null) return;
  try {
    ms.setActionHandler('play'.toJS, (() => onPlay()).toJS);
    ms.setActionHandler('pause'.toJS, (() => onPause()).toJS);
    ms.setActionHandler('previoustrack'.toJS, (() => onPrevious()).toJS);
    ms.setActionHandler('nexttrack'.toJS, (() => onNext()).toJS);
    ms.setActionHandler(
      'seekto'.toJS,
      ((JSAny? rawDetails) {
        if (rawDetails == null) return;
        final details = rawDetails as _ActionDetails;
        final seconds = details.seekTime?.toDartDouble;
        if (seconds != null && seconds >= 0) {
          onSeekTo(Duration(milliseconds: (seconds * 1000).round()));
        }
      }).toJS,
    );
  } catch (_) {}
}

void updateMediaSessionMetadata({
  required String title,
  required String artist,
  required String album,
  required String artworkUrl,
}) {
  final ms = _navigator.mediaSession;
  if (ms == null) return;
  try {
    final art = artworkUrl.isNotEmpty
        ? <JSAny>[
            _MediaImage(
              src: artworkUrl.toJS,
              sizes: '512x512'.toJS,
              type: 'image/jpeg'.toJS,
            ),
          ].toJS
        : <JSAny>[].toJS;
    ms.metadata = _MediaMetadata(
      _MediaMetadataInit(
        title: title.toJS,
        artist: artist.toJS,
        album: album.toJS,
        artwork: art,
      ),
    );
  } catch (_) {}
}

void updateMediaSessionPlaybackState({required bool playing}) {
  final ms = _navigator.mediaSession;
  if (ms == null) return;
  try {
    ms.playbackState = (playing ? 'playing' : 'paused').toJS;
  } catch (_) {}
}

void updateMediaSessionPosition({
  required Duration position,
  required Duration duration,
  double playbackRate = 1.0,
}) {
  final ms = _navigator.mediaSession;
  if (ms == null || duration.inMilliseconds <= 0) return;
  try {
    final durSec = duration.inMilliseconds / 1000.0;
    final posSec = (position.inMilliseconds / 1000.0).clamp(0.0, durSec);
    ms.setPositionState(
      _PositionState(
        duration: durSec,
        playbackRate: playbackRate > 0 ? playbackRate : 1.0,
        position: posSec,
      ),
    );
  } catch (_) {}
}
