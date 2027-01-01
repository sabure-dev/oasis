import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

class AudioPlayerHandler extends BaseAudioHandler {
  final _player = AudioPlayer();
  final _redirectDio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 8),
      followRedirects: false,
      validateStatus: (s) => s != null && s < 500,
    ),
  );

  void Function()? onNextCallback;
  void Function()? onPreviousCallback;
  void Function()? onToggleFavoriteCallback;
  bool _isFavorite = false;
  double _playbackRate = 1.0;

  void setFavoriteState(bool isFav) {
    if (_isFavorite == isFav) return;
    _isFavorite = isFav;
    final oldItem = mediaItem.value;
    if (oldItem != null) {
      mediaItem.add(
        oldItem.copyWith(rating: Rating.newHeartRating(isFav)),
      );
    }
    _broadcastState();
  }

  AudioPlayerHandler() {
    if (!kIsWeb) {
      unawaited(
        _player.setAudioContext(
          AudioContext(
            android: const AudioContextAndroid(
              isSpeakerphoneOn: false,
              stayAwake: true,
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.media,
              audioFocus: AndroidAudioFocus.gain,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.playback,
            ),
          ),
        ),
      );
    }
    _player.onPlayerStateChanged.listen((_) {
      _broadcastState();
    });

    _player.onPositionChanged.listen((position) {
      _broadcastState(position: position);
    });

    _player.onDurationChanged.listen((duration) {
      final oldItem = mediaItem.value;
      if (oldItem != null) {
        mediaItem.add(oldItem.copyWith(duration: duration));
      }
    });

    _player.onPlayerComplete.listen((_) {
      playbackState.add(
        playbackState.value.copyWith(
          processingState: AudioProcessingState.completed,
          playing: false,
        ),
      );
      onNextCallback?.call();
    });
  }

  AudioProcessingState _mapState(PlayerState state) {
    switch (state) {
      case PlayerState.playing:
      case PlayerState.paused:
        return AudioProcessingState.ready;
      case PlayerState.completed:
        return AudioProcessingState.completed;
      case PlayerState.stopped:
      case PlayerState.disposed:
        return AudioProcessingState.idle;
    }
  }

  Future<void> _broadcastState({Duration? position}) async {
    final currentPos =
        position ?? await _player.getCurrentPosition() ?? Duration.zero;
    final playing = _player.state == PlayerState.playing;
    final likeControl = MediaControl.custom(
      androidIcon:
          _isFavorite ? 'drawable/ic_heart_filled' : 'drawable/ic_heart_outline',
      label: _isFavorite ? 'Unlike' : 'Like',
      name: 'toggle_favorite',
    );

    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
          likeControl,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
          MediaAction.skipToNext,
          MediaAction.skipToPrevious,
          MediaAction.play,
          MediaAction.pause,
          MediaAction.playPause,
          MediaAction.stop,
          MediaAction.setRating,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: _mapState(_player.state),
        playing: playing,
        updatePosition: currentPos,
        bufferedPosition: Duration.zero,
        speed: playing ? _playbackRate : 0.0,
        queueIndex: 0,
      ),
    );
  }

  @override
  Future<dynamic> customAction(String name, [Map<String, dynamic>? extras]) async {
    if (name == 'toggle_favorite') {
      onToggleFavoriteCallback?.call();
      return null;
    }
    return super.customAction(name, extras);
  }

  @override
  Future<void> setRating(Rating rating, [Map<String, dynamic>? extras]) async {
    onToggleFavoriteCallback?.call();
  }

  @override
  Future<void> fastForward() async {
    final pos = await _player.getCurrentPosition() ?? Duration.zero;
    await seek(pos + const Duration(seconds: 10));
  }

  @override
  Future<void> rewind() async {
    final pos = await _player.getCurrentPosition() ?? Duration.zero;
    final next = pos - const Duration(seconds: 10);
    await seek(next.isNegative ? Duration.zero : next);
  }

  @override
  Future<void> play() => _player.resume();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() async {
    onNextCallback?.call();
  }

  @override
  Future<void> skipToPrevious() async {
    onPreviousCallback?.call();
  }

  @override
  Future<void> updateMediaItem(MediaItem mediaItem) async {
    this.mediaItem.add(mediaItem);
  }

  Future<String> _resolveRedirectUrl(String url) async {
    if (kIsWeb || !url.startsWith('http')) return url;
    var current = url;
    for (var i = 0; i < 4; i++) {
      try {
        final resp = await _redirectDio.head<dynamic>(current);
        final loc = resp.headers.value('location');
        if (resp.statusCode != null &&
            resp.statusCode! >= 300 &&
            resp.statusCode! < 400 &&
            loc != null &&
            loc.isNotEmpty) {
          current = Uri.parse(current).resolve(loc).toString();
          continue;
        }
        break;
      } catch (_) {
        break;
      }
    }
    return current;
  }

  String? _guessMimeType(String url) {
    final lower = url.toLowerCase().split('?').first;
    if (lower.endsWith('.flac')) return 'audio/flac';
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.m4a') || lower.endsWith('.aac')) return 'audio/mp4';
    if (lower.endsWith('.ogg') || lower.endsWith('.opus')) return 'audio/ogg';
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    return null;
  }

  Future<void> setSourceUrl(String url) async {
    final target = await _resolveRedirectUrl(url);
    final mime = _guessMimeType(target);
    if (!kIsWeb) {
      await _player.stop();
      await _player.setReleaseMode(ReleaseMode.stop);
      await _player.setPlayerMode(PlayerMode.mediaPlayer);
    }
    await _player.setSource(UrlSource(target, mimeType: mime));
  }

  /// Resolves redirects and starts playback directly on Android to avoid
  /// the 30s `setSourceUrl` prepare timeout bug on chunked/302 streams.
  Future<void> playUrl(String url) async {
    final target = await _resolveRedirectUrl(url);
    final mime = _guessMimeType(target);
    if (kIsWeb) {
      await _player.setSource(UrlSource(target, mimeType: mime));
      await _player.resume();
      return;
    }
    await _player.stop();
    await _player.setReleaseMode(ReleaseMode.stop);
    await _player.setPlayerMode(PlayerMode.mediaPlayer);
    await _player.play(UrlSource(target, mimeType: mime));
  }

  Future<void> setSourceDeviceFile(String path) async {
    await _player.setSourceDeviceFile(path);
  }

  Future<void> setVolume(double volume) async {
    await _player.setVolume(volume.clamp(0.0, 1.0));
  }

  Future<void> setPlaybackRate(double rate) async {
    _playbackRate = rate.clamp(0.5, 2.0);
    await _player.setPlaybackRate(_playbackRate);
    await _broadcastState();
  }

  Future<Duration> getCurrentPosition() async {
    return await _player.getCurrentPosition() ?? Duration.zero;
  }

  Stream<Duration> get onPositionChanged => _player.onPositionChanged;

  Stream<Duration> get onDurationChanged => _player.onDurationChanged;

  Stream<PlayerState> get onPlayerStateChanged => _player.onPlayerStateChanged;

  Stream<void> get onPlayerComplete => _player.onPlayerComplete;
}
