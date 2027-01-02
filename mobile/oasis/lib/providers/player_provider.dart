import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:oasis/models/playlist.dart';
import 'package:oasis/models/saved_collection.dart';
import 'package:oasis/models/track.dart';
import 'package:oasis/services/api_service.dart';
import 'package:oasis/services/audio_cache.dart';
import 'package:oasis/services/audio_player_handler.dart';
import 'package:oasis/services/equalizer_service.dart';
import 'package:oasis/services/local_audio_store.dart';
import 'package:oasis/services/local_store.dart';
import 'package:oasis/services/media_session.dart';
import 'package:oasis/services/storage_backend.dart';

enum LoopMode { off, all, one }

class PlayerProvider with ChangeNotifier {
  final ApiService _apiService = ApiService.instance;
  final AudioHandler _audioHandler;
  final LocalStore store;
  final math.Random _rng = math.Random();

  bool _isSyncing = false;
  bool _isAuthenticated = false;
  bool _isBuffering = false;
  String? _lastError;

  Track? _currentTrack;
  List<Track> _currentPlaylist = [];
  int _currentIndex = -1;
  bool _isPlaying = false;
  double _volume = 1.0;
  double _playbackRate = 1.0;
  bool _isShuffle = false;
  LoopMode _loopMode = LoopMode.off;
  final List<Track> _playHistory = [];
  final List<Track> _forwardHistory = [];
  bool _isHistoryNav = false;
  bool _autoplayLoading = false;
  String? _preloadedTrackId;
  final Map<String, String> _preloadedStreamUrls = {};
  static const int _maxPlayHistory = 50;

  Duration _totalDuration = Duration.zero;
  Duration _currentPosition = Duration.zero;

  List<Playlist> _playlists = [];
  final List<Track> _recentTracks = [];
  List<Track> _uploadedTracks = [];
  bool _loadingUploads = false;
  final Set<String> _downloadingIds = {};
  final Map<String, double> _downloadProgress = {};

  // Sleep timer state
  Timer? _sleepTimer;
  Duration? _sleepRemaining;
  bool _sleepAtTrackEnd = false;
  double? _preFadeVolume;
  double _lastNonZeroVolume = 0.8;
  DateTime _lastMediaSessionSync = DateTime.fromMillisecondsSinceEpoch(0);
  int _lastListeningTickSec = -1;
  int _unsavedListeningSec = 0;
  Timer? _syncStateDebounce;

  void _scheduleMetadataSync() {
    if (!_isAuthenticated) return;
    _syncStateDebounce?.cancel();
    _syncStateDebounce = Timer(const Duration(milliseconds: 1200), () async {
      try {
        await _apiService.putSyncState(store.exportSyncState());
      } catch (e) {
        debugPrint('Metadata sync push skipped (offline?): $e');
      }
    });
  }

  final StreamController<List<String>> _favoritesController =
      StreamController<List<String>>.broadcast();

  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<Duration>? _positionSub;

  Track? get currentTrack => _currentTrack;
  List<Track> get currentQueue => List.unmodifiable(_currentPlaylist);
  int get currentQueueIndex => _currentIndex;
  bool get isPlaying => _isPlaying;
  bool get isBuffering => _isBuffering;
  String? get lastError => _lastError;
  bool get isShuffle => _isShuffle;
  LoopMode get loopMode => _loopMode;
  bool get autoplayEnabled => store.autoplayEnabled;
  bool get autoplayLoading => _autoplayLoading;

  Future<void> setAutoplayEnabled(bool enabled) async {
    await store.setAutoplayEnabled(enabled);
    notifyListeners();
  }

  Future<void> toggleAutoplay() => setAutoplayEnabled(!autoplayEnabled);

  Future<void> setPlaylistCover(Playlist playlist, String coverUrlOrDataUri) async {
    if (playlist.name == 'Favorites') return;
    playlist.coverImage = coverUrlOrDataUri.trim();
    await store.putPlaylist(playlist);
    _playlists = store.getAllPlaylists();
    notifyListeners();
  }

  List<Playlist> get playlists =>
      _playlists.where((p) => p.name != 'History' && !p.isDeleted).toList();

  List<Track> get recentTracks => List.unmodifiable(_recentTracks);
  List<Track> get uploadedTracks => List.unmodifiable(_uploadedTracks);
  List<String> get recentSearches => store.getRecentSearches();
  bool get loadingUploads => _loadingUploads;
  bool _backendOffline = false;
  bool get backendOffline => _backendOffline;

  Future<void> renamePlaylist(Playlist playlist, String newName) async {
    final clean = newName.trim();
    if (clean.isEmpty || playlist.name == 'Favorites') return;
    playlist.name = clean;
    await store.putPlaylist(playlist);
    _playlists = store.getAllPlaylists();
    notifyListeners();
  }

  Future<void> addRecentSearch(String query) async {
    await store.addRecentSearch(query);
    notifyListeners();
    _scheduleMetadataSync();
  }

  Future<void> removeRecentSearch(String query) async {
    await store.removeRecentSearch(query);
    notifyListeners();
    _scheduleMetadataSync();
  }

  Future<void> clearRecentSearches() async {
    await store.clearRecentSearches();
    notifyListeners();
    _scheduleMetadataSync();
  }
  Duration? get sleepRemaining => _sleepRemaining;
  bool get sleepAtTrackEnd => _sleepAtTrackEnd;
  bool get isSleepTimerActive => _sleepRemaining != null || _sleepAtTrackEnd;

  List<SavedCollection> get savedArtists =>
      store.getSavedCollections(SavedCollectionKind.artist);
  List<SavedCollection> get savedAlbums =>
      store.getSavedCollections(SavedCollectionKind.album);
  Duration get totalDuration => _totalDuration;
  Duration get currentPosition => _currentPosition;
  double get volume => _volume;
  double get playbackRate => _playbackRate;

  bool isArtistSaved(String name) {
    final clean = name.trim();
    if (clean.isEmpty) return false;
    return store.isSavedCollection(SavedCollection.artistKey(clean));
  }

  bool isAlbumSaved({
    String? identifier,
    required String title,
    required String artist,
  }) {
    final key = SavedCollection.albumKey(
      identifier: identifier,
      title: title,
      artist: artist,
    );
    return store.isSavedCollection(key);
  }

  Future<bool> toggleSaveArtist({
    required String name,
    String coverUrl = '',
    List<Track> tracks = const [],
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) return false;
    final key = SavedCollection.artistKey(clean);
    if (store.isSavedCollection(key)) {
      await store.removeSavedCollection(key);
      notifyListeners();
      _scheduleMetadataSync();
      return false;
    }
    await store.putSavedCollection(
      SavedCollection(
        id: key,
        kind: SavedCollectionKind.artist,
        title: clean,
        coverUrl: coverUrl,
        sampleTracks: tracks,
      ),
    );
    notifyListeners();
    _scheduleMetadataSync();
    return true;
  }

  Future<bool> toggleSaveAlbum({
    required String title,
    required String artist,
    String coverUrl = '',
    String? identifier,
    List<Track> tracks = const [],
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return false;
    final key = SavedCollection.albumKey(
      identifier: identifier,
      title: cleanTitle,
      artist: artist,
    );
    if (store.isSavedCollection(key)) {
      await store.removeSavedCollection(key);
      notifyListeners();
      _scheduleMetadataSync();
      return false;
    }
    await store.putSavedCollection(
      SavedCollection(
        id: key,
        kind: SavedCollectionKind.album,
        title: cleanTitle,
        subtitle: artist.trim(),
        coverUrl: coverUrl,
        identifier: identifier,
        sampleTracks: tracks,
      ),
    );
    notifyListeners();
    _scheduleMetadataSync();
    return true;
  }

  Future<void> removeSavedCollection(String id) async {
    await store.removeSavedCollection(id);
    notifyListeners();
    _scheduleMetadataSync();
  }

  Future<void> setPlaybackRate(double rate) async {
    final clamped = (rate.clamp(0.5, 2.0) * 20).round() / 20.0;
    if ((_playbackRate - clamped).abs() < 0.001) return;
    _playbackRate = clamped;
    notifyListeners();
    try {
      final handler = _audioHandler as AudioPlayerHandler;
      await handler.setPlaybackRate(clamped);
    } catch (e) {
      debugPrint('Failed to set playback rate: $e');
    }
  }

  // --- Sleep Timer ---

  void setSleepTimer(Duration? duration, {bool endOfTrack = false}) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _restorePreFadeVolume();

    if (endOfTrack) {
      _sleepRemaining = null;
      _sleepAtTrackEnd = true;
      notifyListeners();
      return;
    }

    _sleepAtTrackEnd = false;
    if (duration == null || duration <= Duration.zero) {
      _sleepRemaining = null;
      notifyListeners();
      return;
    }

    _sleepRemaining = duration;
    _preFadeVolume = _volume;
    notifyListeners();

    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final rem = _sleepRemaining;
      if (rem == null) {
        timer.cancel();
        return;
      }
      final next = rem - const Duration(seconds: 1);
      if (next <= Duration.zero) {
        timer.cancel();
        _sleepTimer = null;
        _sleepRemaining = null;
        pause();
        _restorePreFadeVolume();
        notifyListeners();
        return;
      }
      _sleepRemaining = next;
      // Smooth 10-second fade-out before pausing
      if (next.inSeconds <= 10 && _preFadeVolume != null) {
        final factor = next.inSeconds / 10.0;
        final handler = _audioHandler as AudioPlayerHandler;
        handler.setVolume((_preFadeVolume! * factor).clamp(0.0, 1.0));
      }
      notifyListeners();
    });
  }

  void _restorePreFadeVolume() {
    final prev = _preFadeVolume;
    _preFadeVolume = null;
    if (prev != null) {
      final handler = _audioHandler as AudioPlayerHandler;
      handler.setVolume(prev);
    }
  }

  // --- Quick Listening Controls ---

  void skipBy(Duration delta) {
    if (_totalDuration <= Duration.zero) return;
    final nextMs = (_currentPosition.inMilliseconds + delta.inMilliseconds)
        .clamp(0, _totalDuration.inMilliseconds);
    seek(Duration(milliseconds: nextMs));
  }

  void toggleMute() {
    if (_volume > 0.001) {
      _lastNonZeroVolume = _volume;
      setVolume(0.0);
    } else {
      setVolume(_lastNonZeroVolume > 0 ? _lastNonZeroVolume : 0.8);
    }
  }

  // --- Queue Management ---

  void moveQueueItem(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _currentPlaylist.length) return;
    if (newIndex > oldIndex) newIndex -= 1;
    if (newIndex < 0 || newIndex >= _currentPlaylist.length) return;
    if (oldIndex == newIndex) return;

    final item = _currentPlaylist.removeAt(oldIndex);
    _currentPlaylist.insert(newIndex, item);

    if (_currentTrack != null) {
      _currentIndex =
          _currentPlaylist.indexWhere((t) => t.id == _currentTrack!.id);
    }
    notifyListeners();
  }

  void removeFromQueue(int index) {
    if (index < 0 || index >= _currentPlaylist.length) return;
    final removed = _currentPlaylist.removeAt(index);
    if (_currentTrack?.id == removed.id) {
      if (_currentPlaylist.isEmpty) {
        _currentIndex = -1;
        _audioHandler.stop();
      } else {
        _currentIndex = index.clamp(0, _currentPlaylist.length - 1);
      }
    } else if (_currentTrack != null) {
      _currentIndex =
          _currentPlaylist.indexWhere((t) => t.id == _currentTrack!.id);
    }
    notifyListeners();
  }

  void playNextInQueue(Track track) {
    final existingIdx = _currentPlaylist.indexWhere((t) => t.id == track.id);
    if (existingIdx != -1) {
      _currentPlaylist.removeAt(existingIdx);
      if (_currentTrack != null) {
        _currentIndex =
            _currentPlaylist.indexWhere((t) => t.id == _currentTrack!.id);
      }
    }
    final insertAt = (_currentIndex + 1).clamp(0, _currentPlaylist.length);
    _currentPlaylist.insert(insertAt, track);
    notifyListeners();
  }

  /// Appends tracks not already queued to the end of the active queue.
  /// Returns the number of newly added tracks.
  int addTracksToQueue(List<Track> tracks) {
    if (tracks.isEmpty) return 0;
    final existing = _currentPlaylist.map((t) => t.id).toSet();
    final toAdd = tracks.where((t) => existing.add(t.id)).toList();
    if (toAdd.isEmpty) return 0;
    _currentPlaylist.addAll(toAdd);
    notifyListeners();
    return toAdd.length;
  }

  void clearQueue() {
    if (_currentTrack != null) {
      _currentPlaylist = [_currentTrack!];
      _currentIndex = 0;
    } else {
      _currentPlaylist.clear();
      _currentIndex = -1;
    }
    notifyListeners();
  }

  // --- Playlist Reordering ---

  Future<void> reorderPlaylistTracks(
    Playlist playlist,
    int oldIndex,
    int newIndex,
  ) async {
    if (oldIndex < 0 || oldIndex >= playlist.trackIds.length) return;
    if (newIndex > oldIndex) newIndex -= 1;
    if (newIndex < 0 || newIndex >= playlist.trackIds.length) return;
    if (oldIndex == newIndex) return;

    final ids = List<String>.from(playlist.trackIds);
    final moved = ids.removeAt(oldIndex);
    ids.insert(newIndex, moved);
    playlist.trackIds = ids;
    await store.putPlaylist(playlist);
    _playlists = store.getAllPlaylists();
    notifyListeners();
  }

  // --- User Uploads ---

  String _inferLocalTitle(String filename) {
    final dot = filename.lastIndexOf('.');
    var stem = (dot > 0 ? filename.substring(0, dot) : filename)
        .replaceAll('_', ' ')
        .trim();
    stem = stem.replaceAll(RegExp(r'\s+'), ' ');
    if (stem.contains(' - ')) {
      final parts = stem.split(' - ');
      return parts.sublist(1).join(' - ').trim();
    }
    return stem.isNotEmpty ? stem : 'Untitled Track';
  }

  String _inferLocalArtist(String filename) {
    final dot = filename.lastIndexOf('.');
    final stem = (dot > 0 ? filename.substring(0, dot) : filename)
        .replaceAll('_', ' ')
        .trim();
    if (stem.contains(' - ')) {
      final artist = stem.split(' - ').first.trim();
      if (artist.isNotEmpty) return artist;
    }
    return 'Local Files';
  }

  Future<void> loadUploadedTracks() async {
    _loadingUploads = true;
    notifyListeners();
    try {
      // Strictly local-first: uploaded audio never leaves the user's device.
      _uploadedTracks = store.getCachedUploads();
    } finally {
      _loadingUploads = false;
      notifyListeners();
    }
  }

  Future<Track> uploadLocalTrack({
    required Uint8List bytes,
    required String filename,
    String? title,
    String? artist,
    Playlist? addToPlaylist,
  }) async {
    final id = 'local_upload:${store.nextId('aud')}';
    final urlOrPath = await saveLocalAudioBytes(
      id: id,
      bytes: bytes,
      filename: filename,
    );
    final track = Track(
      id: id,
      title: (title != null && title.trim().isNotEmpty)
          ? title.trim()
          : _inferLocalTitle(filename),
      artist: (artist != null && artist.trim().isNotEmpty)
          ? artist.trim()
          : _inferLocalArtist(filename),
      album: 'Local Files',
      albumCover: '',
      duration: 0,
      genre: '',
      releaseDate: '',
      filename: filename,
      streamUrl: kIsWeb ? urlOrPath : null,
      localPath: kIsWeb ? 'idb:$id' : urlOrPath,
    );
    await store.putTrack(track);
    _uploadedTracks = [
      track,
      ..._uploadedTracks.where((t) => t.id != track.id),
    ];
    await store.setCachedUploadIds(_uploadedTracks.map((t) => t.id).toList());
    if (addToPlaylist != null) {
      await addTrackToPlaylist(track, addToPlaylist);
    }
    notifyListeners();
    return track;
  }

  Future<void> deleteUploadedTrack(Track track) async {
    if (track.id.startsWith('local_upload:')) {
      await deleteLocalAudio(track.id, fallbackPath: track.localPath);
    } else {
      await _apiService.deleteUploadedTrack(track.id);
    }
    _uploadedTracks.removeWhere((t) => t.id == track.id);
    await store.setCachedUploadIds(_uploadedTracks.map((t) => t.id).toList());
    _currentPlaylist.removeWhere((t) => t.id == track.id);
    if (_currentTrack?.id == track.id) {
      await _audioHandler.stop();
      _currentTrack = null;
      _currentIndex = -1;
    }
    notifyListeners();
  }

  Stream<List<String>> get favoritesStream => _favoritesController.stream;
  Stream<Duration> get positionStream =>
      (_audioHandler as AudioPlayerHandler).onPositionChanged;
  Stream<Duration> get durationStream =>
      (_audioHandler as AudioPlayerHandler).onDurationChanged;

  bool isDownloading(String trackId) => _downloadingIds.contains(trackId);
  double? downloadProgress(String trackId) => _downloadProgress[trackId];

  PlayerProvider({required this.store, required AudioHandler audioHandler})
      : _audioHandler = audioHandler {
    _init();
  }

  void _init() {
    _loadLocalPlaylists();
    _uploadedTracks = store.getCachedUploads();
    unawaited(EqualizerService.instance.init());

    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      if (results.contains(ConnectivityResult.none)) {
        if (!_backendOffline) {
          _backendOffline = true;
          notifyListeners();
        }
        return;
      }
      if (_isAuthenticated) {
        syncWithServer();
        loadUploadedTracks();
      }
    });

    final handler = _audioHandler as AudioPlayerHandler;
    handler.onNextCallback = () => _handleTrackEnded();
    handler.onPreviousCallback = playPrevious;
    handler.onToggleFavoriteCallback = () {
      final track = _currentTrack;
      if (track != null) {
        toggleFavorite(track);
      }
    };

    registerMediaSessionHandlers(
      onPlay: () => resume(),
      onPause: () => pause(),
      onPrevious: () => playPrevious(),
      onNext: () => playNext(),
      onSeekTo: (pos) => seek(pos),
    );

    _stateSub = handler.onPlayerStateChanged.listen((state) {
      final playing = state == PlayerState.playing;
      updateMediaSessionPlaybackState(playing: playing);
      if (_isPlaying != playing) {
        _isPlaying = playing;
        notifyListeners();
      }
    });

    _durationSub = handler.onDurationChanged.listen((d) {
      _totalDuration = d;
      notifyListeners();
    });

    _positionSub = handler.onPositionChanged.listen((p) {
      _currentPosition = p;
      final now = DateTime.now();
      if (now.difference(_lastMediaSessionSync).inMilliseconds >= 900) {
        _lastMediaSessionSync = now;
        updateMediaSessionPosition(
          position: p,
          duration: _totalDuration,
          playbackRate: _playbackRate,
        );
      }
      if (_isPlaying) {
        final sec = p.inSeconds;
        if (_lastListeningTickSec >= 0 && sec > _lastListeningTickSec) {
          final delta = sec - _lastListeningTickSec;
          if (delta <= 5) {
            _unsavedListeningSec += delta;
            if (_unsavedListeningSec >= 15) {
              final flush = _unsavedListeningSec;
              _unsavedListeningSec = 0;
              store.addListeningSeconds(flush);
            }
          }
        }
        _lastListeningTickSec = sec;
      } else {
        _lastListeningTickSec = -1;
      }
    });
  }

  void setAuthenticated(bool authenticated) {
    final changed = _isAuthenticated != authenticated;
    _isAuthenticated = authenticated;
    if (authenticated && changed) {
      syncWithServer();
    }
  }

  void clearError() {
    _lastError = null;
    notifyListeners();
  }

  void toggleShuffle() {
    _isShuffle = !_isShuffle;
    notifyListeners();
  }

  void cycleLoopMode() {
    switch (_loopMode) {
      case LoopMode.off:
        _loopMode = LoopMode.all;
      case LoopMode.all:
        _loopMode = LoopMode.one;
      case LoopMode.one:
        _loopMode = LoopMode.off;
    }
    notifyListeners();
  }

  void _updateFavoritesStream() {
    final fav = _findPlaylist('Favorites');
    _favoritesController.add(fav?.trackIds ?? const []);
  }

  Playlist? _findPlaylist(String name) {
    for (final p in _playlists) {
      if (p.name == name && !p.isDeleted) return p;
    }
    return null;
  }

  Future<void> play(Track track, {List<Track>? playlist}) async {
    _lastError = null;
    final fromHistory = _isHistoryNav;
    _isHistoryNav = false;
    final prevTrack = _currentTrack;

    if (playlist != null) {
      _currentPlaylist = List<Track>.from(playlist);
    } else if (_currentPlaylist.isEmpty ||
        !_currentPlaylist.any((t) => t.id == track.id)) {
      _currentPlaylist = [track];
    }

    _currentIndex = _currentPlaylist.indexWhere((t) => t.id == track.id);

    if (_currentTrack?.id == track.id && !track.isExpandableItem) {
      if (_isPlaying) {
        await _audioHandler.pause();
      } else {
        await _audioHandler.play();
      }
      return;
    }

    if (!fromHistory && prevTrack != null && prevTrack.id != track.id) {
      _playHistory.add(prevTrack);
      if (_playHistory.length > _maxPlayHistory) {
        _playHistory.removeAt(0);
      }
      _forwardHistory.clear();
    }

    _isBuffering = true;
    _currentTrack = track;
    notifyListeners();

    try {
      final handler = _audioHandler as AudioPlayerHandler;

      Track playableTrack = track;
      String? streamUrl = track.streamUrl;

      // If user tapped an Internet Archive album/item directly, resolve its first MP3 track.
      if (track.isExpandableItem && track.identifier != null) {
        final itemTracks = await _apiService.getItemTracks(track.identifier!);
        if (itemTracks.isEmpty) {
          throw Exception('No playable MP3 files found in this item');
        }
        playableTrack = itemTracks.first;
        streamUrl = playableTrack.streamUrl;
        _currentPlaylist = itemTracks;
        _currentIndex = 0;
        _currentTrack = playableTrack;
      }

      Uri? artUri;
      final resolvedCover = ApiService.resolveCoverUrl(playableTrack.albumCover);
      if (resolvedCover.isNotEmpty) {
        final parsed = Uri.tryParse(resolvedCover);
        if (parsed != null &&
            (parsed.scheme == 'http' || parsed.scheme == 'https')) {
          artUri = parsed;
        }
      }

      final isFavNow = isFavorite(playableTrack);
      handler.setFavoriteState(isFavNow);
      await handler.updateMediaItem(
        MediaItem(
          id: playableTrack.id,
          album: playableTrack.album.isNotEmpty
              ? playableTrack.album
              : playableTrack.artist,
          title: playableTrack.title,
          artist: playableTrack.artist,
          artUri: artUri,
          duration: playableTrack.duration > 0
              ? Duration(seconds: playableTrack.duration)
              : null,
          rating: Rating.newHeartRating(isFavNow),
        ),
      );

      final stored = store.getTrack(playableTrack.id);
      if (stored?.localPath != null && playableTrack.localPath == null) {
        playableTrack.localPath = stored!.localPath;
      }

      await _addToRecent(playableTrack);
      await store.recordPlay(playableTrack);

      updateMediaSessionMetadata(
        title: playableTrack.title,
        artist: playableTrack.artist,
        album: playableTrack.album,
        artworkUrl: resolvedCover,
      );

      final cf = store.crossfadeSeconds;
      final useFade = cf > 0 && _isPlaying;
      if (useFade) {
        final fadeOut = Duration(milliseconds: (cf * 450).clamp(150, 2200));
        await _rampVolume(handler, _volume, 0.0, fadeOut);
      }

      var alreadyStarted = false;
      if (playableTrack.id.startsWith('local_upload:')) {
        final localUrl = await resolveLocalAudioUrl(
          playableTrack.id,
          fallbackPath: playableTrack.localPath,
        );
        if (localUrl == null || localUrl.isEmpty) {
          throw Exception('Local audio file not found on this device');
        }
        if (kIsWeb) {
          await handler.setSourceUrl(localUrl);
        } else {
          await handler.setSourceDeviceFile(localUrl);
        }
      } else if (!kIsWeb &&
          playableTrack.localPath != null &&
          await localFileExists(playableTrack.localPath!)) {
        await handler.setSourceDeviceFile(playableTrack.localPath!);
      } else {
        final rawUrl = (streamUrl != null && streamUrl.isNotEmpty)
            ? streamUrl
            : (_preloadedStreamUrls[playableTrack.id] ??
                await _apiService.getStreamUrl(playableTrack.id));
        final url = ApiService.resolveStreamUrl(rawUrl);
        if (url.isEmpty) {
          throw Exception('No stream URL returned for this track');
        }
        await handler.playUrl(url);
        alreadyStarted = true;
      }

      if (!alreadyStarted) {
        await _audioHandler.play();
      }
      if (useFade) {
        final fadeIn = Duration(milliseconds: (cf * 550).clamp(200, 2600));
        unawaited(_rampVolume(handler, 0.0, _volume, fadeIn));
      } else {
        await handler.setVolume(_volume);
      }
      if ((_playbackRate - 1.0).abs() > 0.001) {
        await handler.setPlaybackRate(_playbackRate);
      }
      unawaited(_preloadNextTrack());
    } on SessionExpiredException {
      _isPlaying = false;
      rethrow;
    } catch (e) {
      debugPrint('Error playing track: $e');
      _lastError = e.toString().replaceFirst('Exception: ', '');
      _isPlaying = false;
    } finally {
      _isBuffering = false;
      notifyListeners();
    }
  }

  void _handleTrackEnded() {
    if (_sleepAtTrackEnd) {
      _sleepAtTrackEnd = false;
      _audioHandler.pause();
      notifyListeners();
      return;
    }
    if (_loopMode == LoopMode.one && _currentTrack != null) {
      _audioHandler.seek(Duration.zero);
      _audioHandler.play();
      return;
    }
    playNext(fromComplete: true);
  }

  void playNext({bool fromComplete = false}) {
    // 1. Always step forward through real navigation history first (fixes Back -> Next in shuffle!).
    if (_forwardHistory.isNotEmpty) {
      final nextTrack = _forwardHistory.removeLast();
      if (_currentTrack != null && _currentTrack!.id != nextTrack.id) {
        _playHistory.add(_currentTrack!);
        if (_playHistory.length > _maxPlayHistory) _playHistory.removeAt(0);
      }
      _isHistoryNav = true;
      unawaited(play(nextTrack, playlist: _currentPlaylist));
      return;
    }

    if (_currentPlaylist.isEmpty) {
      if (autoplayEnabled && _currentTrack != null) {
        unawaited(_playAutoplayNext());
      } else {
        _audioHandler.stop();
      }
      return;
    }

    if (_isShuffle && _currentPlaylist.length > 1) {
      final recentIds = _playHistory.reversed
          .take((_currentPlaylist.length / 2).floor().clamp(1, 12))
          .map((t) => t.id)
          .toSet();
      final unplayedIndices = <int>[];
      for (var i = 0; i < _currentPlaylist.length; i++) {
        if (i != _currentIndex && !recentIds.contains(_currentPlaylist[i].id)) {
          unplayedIndices.add(i);
        }
      }
      int nextIndex;
      if (unplayedIndices.isNotEmpty) {
        nextIndex = unplayedIndices[_rng.nextInt(unplayedIndices.length)];
      } else {
        do {
          nextIndex = _rng.nextInt(_currentPlaylist.length);
        } while (nextIndex == _currentIndex);
      }
      final nextTrack = _currentPlaylist[nextIndex];
      if (_currentTrack != null && _currentTrack!.id != nextTrack.id) {
        _playHistory.add(_currentTrack!);
        if (_playHistory.length > _maxPlayHistory) _playHistory.removeAt(0);
      }
      _currentIndex = nextIndex;
      _isHistoryNav = true;
      unawaited(play(nextTrack, playlist: _currentPlaylist));
      return;
    }

    if (_currentIndex < _currentPlaylist.length - 1) {
      _currentIndex++;
      final nextTrack = _currentPlaylist[_currentIndex];
      if (_currentTrack != null && _currentTrack!.id != nextTrack.id) {
        _playHistory.add(_currentTrack!);
        if (_playHistory.length > _maxPlayHistory) _playHistory.removeAt(0);
      }
      _isHistoryNav = true;
      unawaited(play(nextTrack, playlist: _currentPlaylist));
    } else if (_loopMode == LoopMode.all) {
      _currentIndex = 0;
      final nextTrack = _currentPlaylist[0];
      if (_currentTrack != null && _currentTrack!.id != nextTrack.id) {
        _playHistory.add(_currentTrack!);
        if (_playHistory.length > _maxPlayHistory) _playHistory.removeAt(0);
      }
      _isHistoryNav = true;
      unawaited(play(nextTrack, playlist: _currentPlaylist));
    } else if (autoplayEnabled && _currentTrack != null) {
      unawaited(_playAutoplayNext());
    } else {
      _audioHandler.stop();
    }
  }

  Future<void> playPrevious() async {
    final position =
        await (_audioHandler as AudioPlayerHandler).getCurrentPosition();

    if (position.inSeconds > 3) {
      await _audioHandler.seek(Duration.zero);
      return;
    }

    // 1. Return to the actual previously played track (works identically in shuffle & normal mode).
    if (_playHistory.isNotEmpty) {
      final prevTrack = _playHistory.removeLast();
      if (_currentTrack != null && _currentTrack!.id != prevTrack.id) {
        _forwardHistory.add(_currentTrack!);
      }
      _isHistoryNav = true;
      await play(prevTrack, playlist: _currentPlaylist);
      return;
    }

    // 2. Fallback to list order when there is no navigation history yet.
    if (_currentPlaylist.isNotEmpty && _currentIndex > 0) {
      if (_currentTrack != null) {
        _forwardHistory.add(_currentTrack!);
      }
      _currentIndex--;
      _isHistoryNav = true;
      await play(_currentPlaylist[_currentIndex], playlist: _currentPlaylist);
    } else {
      await _audioHandler.seek(Duration.zero);
    }
  }

  /// Resolves the next track's stream URL and gently warms its CDN connection
  /// so skipping to the next track feels instant.
  Future<void> _preloadNextTrack() async {
    Track? next;
    if (_forwardHistory.isNotEmpty) {
      next = _forwardHistory.last;
    } else if (_currentPlaylist.isNotEmpty &&
        _currentIndex >= 0 &&
        _currentIndex < _currentPlaylist.length - 1 &&
        !_isShuffle) {
      next = _currentPlaylist[_currentIndex + 1];
    }
    if (next == null ||
        next.id == _preloadedTrackId ||
        next.id.startsWith('local_upload:') ||
        next.isExpandableItem) {
      return;
    }
    _preloadedTrackId = next.id;
    try {
      String rawUrl = next.streamUrl ?? _preloadedStreamUrls[next.id] ?? '';
      if (rawUrl.isEmpty) {
        rawUrl = await _apiService.getStreamUrl(next.id);
        if (rawUrl.isNotEmpty) {
          _preloadedStreamUrls[next.id] = rawUrl;
          if (_preloadedStreamUrls.length > 24) {
            _preloadedStreamUrls.remove(_preloadedStreamUrls.keys.first);
          }
        }
      }
      final url = ApiService.resolveStreamUrl(rawUrl);
      if (!kIsWeb && url.startsWith('http')) {
        await Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 6),
            receiveTimeout: const Duration(seconds: 8),
          ),
        ).get<List<int>>(
          url,
          options: Options(
            headers: const {'Range': 'bytes=0-65535'},
            responseType: ResponseType.bytes,
            validateStatus: (s) => s != null && s < 400,
          ),
        );
      }
    } catch (_) {
      // Preload is purely best-effort.
    }
  }

  /// Infinite queue / Autoplay strictly prioritizing unplayed tracks by the SAME artist.
  Future<void> _playAutoplayNext() async {
    if (_autoplayLoading) return;
    final seed = _currentTrack;
    if (seed == null) return;
    final artist = seed.artist.trim();
    if (artist.isEmpty || artist.toLowerCase() == 'unknown') {
      _audioHandler.stop();
      return;
    }

    _autoplayLoading = true;
    notifyListeners();
    try {
      final results = await _apiService.search(
        artist,
        musicOnly: true,
        limit: 20,
      );
      final targetArtist = artist.toLowerCase();
      final seenIds = <String>{
        ..._currentPlaylist.map((t) => t.id),
        ..._playHistory.reversed.take(30).map((t) => t.id),
        seed.id,
      };
      final seenTitles = <String>{
        seed.title.trim().toLowerCase(),
        ..._currentPlaylist.map((t) => t.title.trim().toLowerCase()),
      };

      bool artistMatches(Track t) {
        final itemArtist = t.artist.trim().toLowerCase();
        return itemArtist.isNotEmpty &&
            (itemArtist.contains(targetArtist) ||
                targetArtist.contains(itemArtist));
      }

      final sameArtist = <Track>[];
      final expandableAlbums = <Track>[];
      for (final item in results) {
        if (!artistMatches(item)) continue;
        if (item.isExpandableItem) {
          if (item.identifier != null) expandableAlbums.add(item);
          continue;
        }
        final titleKey = item.title.trim().toLowerCase();
        if (seenIds.contains(item.id) || seenTitles.contains(titleKey)) {
          continue;
        }
        seenIds.add(item.id);
        seenTitles.add(titleKey);
        sameArtist.add(item);
        if (sameArtist.length >= 6) break;
      }

      // On Internet Archive, search results are often album items — expand up to
      // 2 matching same-artist albums to pull real playable tracks.
      if (sameArtist.length < 3) {
        for (final album in expandableAlbums.take(2)) {
          if (album.identifier == null) continue;
          try {
            final albumTracks =
                await _apiService.getItemTracks(album.identifier!);
            for (final tr in albumTracks) {
              if (!artistMatches(tr) && tr.artist.trim().isNotEmpty) {
                continue;
              }
              final titleKey = tr.title.trim().toLowerCase();
              if (seenIds.contains(tr.id) || seenTitles.contains(titleKey)) {
                continue;
              }
              seenIds.add(tr.id);
              seenTitles.add(titleKey);
              sameArtist.add(tr);
              if (sameArtist.length >= 6) break;
            }
          } catch (_) {
            // Skip unreadable album.
          }
          if (sameArtist.length >= 6) break;
        }
      }

      if (sameArtist.isEmpty) {
        _audioHandler.stop();
        return;
      }

      _currentPlaylist = [..._currentPlaylist, ...sameArtist];
      final nextTrack = sameArtist.first;
      if (_currentTrack != null && _currentTrack!.id != nextTrack.id) {
        _playHistory.add(_currentTrack!);
        if (_playHistory.length > _maxPlayHistory) _playHistory.removeAt(0);
      }
      _isHistoryNav = true;
      await play(nextTrack, playlist: _currentPlaylist);
    } catch (e) {
      debugPrint('Autoplay failed: $e');
      _audioHandler.stop();
    } finally {
      _autoplayLoading = false;
      notifyListeners();
    }
  }

  void pause() => _audioHandler.pause();
  void resume() => _audioHandler.play();
  void seek(Duration position) => _audioHandler.seek(position);

  void setVolume(double v) {
    _volume = v.clamp(0.0, 1.0);
    (_audioHandler as AudioPlayerHandler).setVolume(_volume);
    notifyListeners();
  }

  Future<void> _loadLocalPlaylists() async {
    _playlists = store.getAllPlaylists();

    if (store.findPlaylistByName('History') == null) {
      final history = Playlist(
        id: 'sys_history',
        name: 'History',
        coverImage: '',
        trackIds: [],
      );
      await store.putPlaylist(history);
    }

    final existingFav = store.findPlaylistByName('Favorites');
    if (existingFav == null) {
      final favorites = Playlist(
        id: 'sys_favorites',
        name: 'Favorites',
        coverImage: '',
        trackIds: [],
      );
      await store.putPlaylist(favorites);
    } else if (existingFav.isDeleted) {
      existingFav.isDeleted = false;
      await store.putPlaylist(existingFav);
    }

    _playlists = store.getAllPlaylists();

    final historyPlaylist = store.findPlaylistByName('History');
    _recentTracks
      ..clear()
      ..addAll(store.getTracksByIds(historyPlaylist?.trackIds ?? const []));

    _updateFavoritesStream();
    notifyListeners();
  }

  Future<void> syncWithServer() async {
    if (_isSyncing || !_isAuthenticated) return;
    _isSyncing = true;

    try {
      // A. Push pending deletions
      final pendingDeletes =
          store.getAllPlaylists().where((p) => p.isDeleted).toList();
      for (final p in pendingDeletes) {
        if (p.remoteId != null) {
          try {
            await _apiService.deletePlaylist(p.remoteId!);
            await store.deletePlaylist(p.id);
          } catch (_) {}
        } else {
          await store.deletePlaylist(p.id);
        }
      }

      // B. Push unsynced new playlists
      final unsynced = store
          .getAllPlaylists()
          .where((p) => p.remoteId == null && !p.isDeleted && p.name != 'History')
          .toList();

      for (final p in unsynced) {
        try {
          final newRemoteId = await _apiService.createPlaylist(p.name);
          p.remoteId = newRemoteId;
          await store.putPlaylist(p);

          for (final trackId in p.trackIds) {
            final track = store.getTrack(trackId);
            if (track != null) {
              try {
                await _apiService.addTrackToPlaylist(newRemoteId, track);
              } catch (_) {}
            }
          }
        } catch (e) {
          debugPrint('Sync push error: $e');
        }
      }

      // C. Pull server state
      final serverData = await _apiService.fetchPlaylistsRaw();
      final serverIds = <int>{};

      for (final data in serverData) {
        final sId = (data['id'] as num).toInt();
        serverIds.add(sId);

        final trackIds = <String>[];
        final tracksRaw = data['tracks'] as List<dynamic>? ?? [];
        for (final tJson in tracksRaw) {
          final newTrack =
              Track.fromJson(Map<String, dynamic>.from(tJson as Map));
          await store.putTrack(newTrack, save: false);
          trackIds.add(newTrack.id);
        }

        Playlist? existing = store.findPlaylistByRemoteId(sId);
        existing ??= store.findPlaylistByName(data['name'] as String? ?? '');
        if (existing != null && existing.isDeleted) continue;

        if (existing != null) {
          existing.remoteId = sId;
          existing.name = data['name'] as String? ?? existing.name;
          existing.coverImage = data['cover_image'] as String? ?? '';
          existing.trackIds = trackIds;
          await store.putPlaylist(existing, save: false);
        } else {
          final newPl = Playlist(
            id: store.nextId('pl'),
            remoteId: sId,
            name: data['name'] as String? ?? 'Playlist',
            coverImage: data['cover_image'] as String? ?? '',
            trackIds: trackIds,
          );
          await store.putPlaylist(newPl, save: false);
        }
      }

      // Remove synced playlists deleted on server
      final toRemove = store
          .getAllPlaylists()
          .where((p) => p.remoteId != null && !serverIds.contains(p.remoteId))
          .toList();
      for (final p in toRemove) {
        await store.deletePlaylist(p.id, save: false);
      }

      await store.flush();

      // D. Sync saved albums, saved artists, searches, stats, crossfade & theme
      try {
        final remoteState = await _apiService.getSyncState();
        if (remoteState.isNotEmpty) {
          await store.mergeSyncState(remoteState);
        }
        await _apiService.putSyncState(store.exportSyncState());
      } catch (e) {
        debugPrint('Sync state error: $e');
      }
    } on SessionExpiredException {
      debugPrint('Sync stopped: session expired');
    } catch (e) {
      debugPrint('Sync failed: $e');
    } finally {
      await _loadLocalPlaylists();
      _isSyncing = false;
    }
  }

  Future<void> createPlaylist(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed == 'Favorites' || trimmed == 'History') {
      return;
    }

    final newPlaylist = Playlist(
      id: store.nextId('pl'),
      name: trimmed,
      coverImage: '',
      trackIds: [],
    );
    await store.putPlaylist(newPlaylist);
    await _loadLocalPlaylists();
    syncWithServer();
  }

  Future<void> deletePlaylist(Playlist playlist) async {
    if (playlist.name == 'History' || playlist.name == 'Favorites') return;
    playlist.isDeleted = true;
    await store.putPlaylist(playlist);
    _playlists = store.getAllPlaylists();
    notifyListeners();
    syncWithServer();
  }

  Future<void> addTrackToPlaylist(Track track, Playlist playlist) async {
    await store.putTrack(track, save: false);
    final p = store.getPlaylist(playlist.id);
    if (p != null && !p.trackIds.contains(track.id)) {
      p.trackIds = [...p.trackIds, track.id];
      if (p.coverImage.isEmpty && track.albumCover.isNotEmpty) {
        p.coverImage = track.albumCover;
      }
      await store.putPlaylist(p);
    } else {
      await store.flush();
    }
    await _loadLocalPlaylists();

    if (playlist.remoteId != null && _isAuthenticated) {
      try {
        await _apiService.addTrackToPlaylist(playlist.remoteId!, track);
      } catch (e) {
        debugPrint('Offline add: sync later ($e)');
      }
    }
  }

  Future<int> removeFromMostPlayed(Track track) async {
    final prev = await store.removePlayCount(track.id);
    notifyListeners();
    _scheduleMetadataSync();
    return prev;
  }

  Future<void> restorePlayCount(Track track, int count) async {
    await store.putTrack(track, save: false);
    await store.setPlayCount(track.id, count);
    notifyListeners();
    _scheduleMetadataSync();
  }

  Future<void> removeTrackFromPlaylist(Track track, Playlist playlist) async {
    final p = store.getPlaylist(playlist.id);
    if (p != null) {
      p.trackIds = p.trackIds.where((id) => id != track.id).toList();
      await store.putPlaylist(p);
    }
    await _loadLocalPlaylists();

    if (playlist.remoteId != null && _isAuthenticated) {
      try {
        await _apiService.removeTrackFromPlaylist(playlist.remoteId!, track.id);
      } catch (_) {}
    }
  }

  Future<void> toggleFavorite(Track track) async {
    await store.putTrack(track);
    final fav = _findPlaylist('Favorites');
    if (fav == null) return;

    if (fav.trackIds.contains(track.id)) {
      await removeTrackFromPlaylist(track, fav);
    } else {
      await addTrackToPlaylist(track, fav);
    }
    if (_currentTrack?.id == track.id) {
      (_audioHandler as AudioPlayerHandler).setFavoriteState(isFavorite(track));
    }
  }

  bool isFavorite(Track track) {
    final fav = _findPlaylist('Favorites');
    return fav?.trackIds.contains(track.id) ?? false;
  }

  List<Track> getTracksForPlaylist(Playlist playlist) {
    final fresh = store.getPlaylist(playlist.id);
    if (fresh == null) return [];
    return store.getTracksByIds(fresh.trackIds);
  }

  List<SavedCollection> getSavedAlbumsForArtist(String artistName) {
    final needle = artistName.trim().toLowerCase();
    if (needle.isEmpty) return const [];
    return savedAlbums.where((album) {
      final sub = album.subtitle.trim().toLowerCase();
      return sub.isNotEmpty && (sub == needle || sub.contains(needle));
    }).toList();
  }

  /// Collects every genuinely saved track matching [artistName] across:
  /// Favorites, all user playlists, saved albums, saved artist snapshot,
  /// uploaded tracks, and downloaded tracks (deduplicated by track ID).
  List<Track> getSavedTracksForArtist(
    String artistName, {
    List<Track> extra = const [],
  }) {
    final needle = artistName.trim().toLowerCase();
    if (needle.isEmpty) return const [];
    bool matches(Track t) {
      final a = t.artist.trim().toLowerCase();
      return a.isNotEmpty && (a == needle || a.contains(needle));
    }

    final seen = <String>{};
    final result = <Track>[];
    void addIfMatch(Track t) {
      if (t.id.isEmpty) return;
      if (matches(t) && seen.add(t.id)) {
        result.add(t);
      }
    }

    // 1. Favorites first (highest priority)
    final fav = _findPlaylist('Favorites');
    if (fav != null) {
      for (final t in store.getTracksByIds(fav.trackIds)) {
        addIfMatch(t);
      }
    }
    // 2. All other user playlists (excluding ephemeral History)
    for (final pl in playlists) {
      if (pl.name == 'Favorites' || pl.name == 'History') continue;
      for (final t in store.getTracksByIds(pl.trackIds)) {
        addIfMatch(t);
      }
    }
    // 3. Downloaded tracks & uploaded tracks
    for (final t in store.getDownloadedTracks()) {
      addIfMatch(t);
    }
    for (final t in _uploadedTracks) {
      addIfMatch(t);
    }
    // 4. Saved albums' cached tracks
    for (final album in getSavedAlbumsForArtist(artistName)) {
      for (final t in album.sampleTracks) {
        addIfMatch(t);
      }
    }
    // 5. Saved artist entry snapshot & caller fallback tracks
    final savedArtist = store.getSavedCollections(SavedCollectionKind.artist).where(
          (a) => a.title.trim().toLowerCase() == needle,
        );
    for (final a in savedArtist) {
      for (final t in a.sampleTracks) {
        addIfMatch(t);
      }
    }
    for (final t in extra) {
      addIfMatch(t);
    }
    return result;
  }

  List<Track> getDownloadedTracks() => store.getDownloadedTracks();

  Future<void> _addToRecent(Track track) async {
    _recentTracks.removeWhere((t) => t.id == track.id);
    _recentTracks.insert(0, track);
    if (_recentTracks.length > 20) _recentTracks.removeLast();

    try {
      await store.putTrack(track, save: false);
      final history = store.findPlaylistByName('History') ??
          Playlist(
            id: 'sys_history',
            name: 'History',
            coverImage: '',
            trackIds: [],
          );
      history.trackIds = _recentTracks.map((t) => t.id).toList();
      await store.putPlaylist(history);
      _playlists = store.getAllPlaylists();
    } catch (e) {
      debugPrint('Error saving history: $e');
    }
    notifyListeners();
  }

  Future<Playlist?> duplicatePlaylist(Playlist source) async {
    final fresh = store.getPlaylist(source.id) ?? source;
    final existingNames = _playlists.map((p) => p.name.toLowerCase()).toSet();
    var candidate = '${fresh.name} (Copy)';
    var n = 2;
    while (existingNames.contains(candidate.toLowerCase())) {
      candidate = '${fresh.name} (Copy $n)';
      n++;
    }
    final copy = Playlist(
      id: store.nextId('pl'),
      name: candidate,
      coverImage: fresh.coverImage,
      trackIds: List<String>.from(fresh.trackIds),
    );
    await store.putPlaylist(copy);
    await _loadLocalPlaylists();
    syncWithServer();
    return copy;
  }

  Future<void> insertTrackInPlaylist(
    Track track,
    Playlist playlist,
    int index,
  ) async {
    await store.putTrack(track, save: false);
    final p = store.getPlaylist(playlist.id);
    if (p != null && !p.trackIds.contains(track.id)) {
      final list = List<String>.from(p.trackIds);
      final clamped = index.clamp(0, list.length);
      list.insert(clamped, track.id);
      p.trackIds = list;
      await store.putPlaylist(p);
    } else {
      await store.flush();
    }
    await _loadLocalPlaylists();

    if (playlist.remoteId != null && _isAuthenticated) {
      try {
        await _apiService.addTrackToPlaylist(playlist.remoteId!, track);
      } catch (e) {
        debugPrint('Offline restore: sync later ($e)');
      }
    }
  }

  Future<void> removeFromRecent(Track track) async {
    _recentTracks.removeWhere((t) => t.id == track.id);
    await _persistRecentHistory();
    notifyListeners();
  }

  Future<void> restoreRecent(List<Track> tracks) async {
    _recentTracks
      ..clear()
      ..addAll(tracks.take(20));
    await _persistRecentHistory();
    notifyListeners();
  }

  Future<void> _persistRecentHistory() async {
    try {
      final history = store.findPlaylistByName('History') ??
          Playlist(
            id: 'sys_history',
            name: 'History',
            coverImage: '',
            trackIds: [],
          );
      history.trackIds = _recentTracks.map((t) => t.id).toList();
      await store.putPlaylist(history);
      _playlists = store.getAllPlaylists();
    } catch (e) {
      debugPrint('Error persisting history: $e');
    }
  }

  Future<void> clearHistory() async {
    final history = store.findPlaylistByName('History');
    if (history != null) {
      history.trackIds = [];
      await store.putPlaylist(history);
    }
    _recentTracks.clear();
    notifyListeners();
  }

  String _safeExtension(String url, String? filename) {
    final source = (filename ?? Uri.tryParse(url)?.path ?? '').toLowerCase();
    for (final ext in ['.mp3', '.flac', '.m4a', '.ogg', '.wav', '.opus']) {
      if (source.endsWith(ext)) return ext;
    }
    return '.mp3';
  }

  // --- Crossfade, Listening Stats, Export/Import & Upload Tag Editor ---

  int get crossfadeSeconds => store.crossfadeSeconds;

  Future<void> setCrossfadeSeconds(int seconds) async {
    await store.setCrossfadeSeconds(seconds);
    notifyListeners();
    _scheduleMetadataSync();
  }

  int get totalPlays => store.totalPlays;
  int get totalListeningSeconds =>
      store.totalListeningSeconds + _unsavedListeningSec;

  List<Track> get mostPlayedTracks {
    final counts = store.getPlayCounts();
    final entries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final result = <Track>[];
    for (final e in entries.take(25)) {
      final t = store.getTrack(e.key);
      if (t != null) result.add(t);
    }
    return result;
  }

  List<MapEntry<String, int>> get topArtists {
    final counts = store.getPlayCounts();
    final totals = <String, int>{};
    counts.forEach((id, count) {
      final t = store.getTrack(id);
      final artist = t?.artist.trim() ?? '';
      if (artist.isNotEmpty && artist.toLowerCase() != 'unknown') {
        totals[artist] = (totals[artist] ?? 0) + count;
      }
    });
    final sorted = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.take(5).toList();
  }

  Playlist get mostPlayedPlaylist => Playlist(
        id: 'smart_most_played',
        name: 'Most Played',
        coverImage: mostPlayedTracks.isNotEmpty
            ? mostPlayedTracks.first.albumCover
            : '',
        trackIds: mostPlayedTracks.map((t) => t.id).toList(),
      );

  Future<void> _rampVolume(
    AudioPlayerHandler handler,
    double from,
    double to,
    Duration duration,
  ) async {
    const steps = 6;
    if (duration.inMilliseconds <= 0) {
      await handler.setVolume(to);
      return;
    }
    final stepDelay = Duration(milliseconds: duration.inMilliseconds ~/ steps);
    for (var i = 1; i <= steps; i++) {
      final v = from + (to - from) * (i / steps);
      await handler.setVolume(v.clamp(0.0, 1.0));
      if (i < steps) await Future<void>.delayed(stepDelay);
    }
  }

  Future<Track> updateUploadedTrackMetadata({
    required Track track,
    required String title,
    required String artist,
    required String album,
  }) async {
    final cleanTitle = title.trim().isNotEmpty ? title.trim() : track.title;
    final cleanArtist = artist.trim().isNotEmpty ? artist.trim() : track.artist;
    final cleanAlbum = album.trim().isNotEmpty ? album.trim() : track.album;

    Track updated = Track(
      id: track.id,
      title: cleanTitle,
      artist: cleanArtist,
      album: cleanAlbum,
      albumCover: track.albumCover,
      duration: track.duration,
      streamUrl: track.streamUrl,
      identifier: track.identifier,
      filename: track.filename,
      localPath: track.localPath,
      downloads: track.downloads,
      releaseDate: track.releaseDate,
      genre: track.genre,
    );
    if (!track.id.startsWith('local_upload:')) {
      try {
        updated = await _apiService.updateUploadedTrack(
          trackId: track.id,
          title: cleanTitle,
          artist: cleanArtist,
          album: cleanAlbum,
        );
      } catch (e) {
        debugPrint('Offline metadata update saved locally: $e');
      }
    }
    await store.putTrack(updated);
    final idx = _uploadedTracks.indexWhere((t) => t.id == track.id);
    if (idx != -1) {
      _uploadedTracks[idx] = updated;
    }
    if (_currentTrack?.id == track.id) {
      _currentTrack = updated;
    }
    notifyListeners();
    return updated;
  }

  String exportPlaylistJson(Playlist playlist) {
    final tracks = getTracksForPlaylist(playlist);
    return const JsonEncoder.withIndent('  ').convert({
      'format': 'oasis-playlist-v1',
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'playlists': [
        {
          'name': playlist.name,
          'coverImage': playlist.coverImage,
          'tracks': tracks.map((t) => t.toJson()).toList(),
        },
      ],
    });
  }

  String exportAllPlaylistsJson() {
    return const JsonEncoder.withIndent('  ').convert({
      'format': 'oasis-playlist-v1',
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'playlists': playlists.map((pl) {
        final tracks = getTracksForPlaylist(pl);
        return {
          'name': pl.name,
          'coverImage': pl.coverImage,
          'tracks': tracks.map((t) => t.toJson()).toList(),
        };
      }).toList(),
    });
  }

  Future<int> importPlaylistsFromJson(String rawJson) async {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid playlist file format');
    }
    final rawList = decoded['playlists'] as List<dynamic>? ??
        (decoded.containsKey('tracks') ? [decoded] : const []);
    var importedCount = 0;
    for (final entry in rawList) {
      if (entry is! Map) continue;
      final map = Map<String, dynamic>.from(entry);
      final name = (map['name']?.toString().trim() ?? '');
      if (name.isEmpty) continue;
      final rawTracks = map['tracks'] as List<dynamic>? ?? const [];
      final trackIds = <String>[];
      for (final rawT in rawTracks) {
        if (rawT is! Map) continue;
        final t = Track.fromJson(Map<String, dynamic>.from(rawT));
        if (t.id.isEmpty) continue;
        await store.putTrack(t, save: false);
        trackIds.add(t.id);
      }
      if (name == 'Favorites') {
        final fav = _findPlaylist('Favorites');
        if (fav != null) {
          final merged = {...fav.trackIds, ...trackIds}.toList();
          fav.trackIds = merged;
          await store.putPlaylist(fav, save: false);
          importedCount++;
          continue;
        }
      }
      final existingNames = _playlists.map((p) => p.name.toLowerCase()).toSet();
      var finalName = name;
      var n = 2;
      while (existingNames.contains(finalName.toLowerCase())) {
        finalName = '$name ($n)';
        n++;
      }
      final pl = Playlist(
        id: store.nextId('pl'),
        name: finalName,
        coverImage: map['coverImage']?.toString() ?? '',
        trackIds: trackIds,
      );
      await store.putPlaylist(pl, save: false);
      importedCount++;
    }
    await store.flush();
    await _loadLocalPlaylists();
    syncWithServer();
    return importedCount;
  }

  Future<bool> downloadTrack(Track track) async {
    if (kIsWeb) {
      if (!supportsWebAudioCache) {
        _lastError = 'Browser offline cache is unavailable';
        notifyListeners();
        return false;
      }
      if (_downloadingIds.contains(track.id)) return false;
      _downloadingIds.add(track.id);
      _downloadProgress[track.id] = 0.2;
      notifyListeners();
      try {
        final rawUrl = (track.streamUrl != null && track.streamUrl!.isNotEmpty)
            ? track.streamUrl!
            : await _apiService.getStreamUrl(track.id);
        final url = ApiService.resolveStreamUrl(rawUrl);
        final ok = await cacheAudioUrl(url);
        if (ok) {
          track.localPath = 'webcache:$url';
          await store.putTrack(track);
          if (_currentTrack?.id == track.id) {
            _currentTrack!.localPath = track.localPath;
          }
          return true;
        }
        _lastError = 'Could not cache audio in browser (CORS or network)';
        return false;
      } catch (e) {
        _lastError =
            'Cache failed: ${e.toString().replaceFirst('Exception: ', '')}';
        return false;
      } finally {
        _downloadingIds.remove(track.id);
        _downloadProgress.remove(track.id);
        notifyListeners();
      }
    }
    if (_downloadingIds.contains(track.id)) return false;
    if (track.localPath != null && await localFileExists(track.localPath!)) {
      return true;
    }

    _downloadingIds.add(track.id);
    _downloadProgress[track.id] = 0;
    notifyListeners();

    try {
      final streamUrl =
          (track.streamUrl != null && track.streamUrl!.isNotEmpty)
              ? track.streamUrl!
              : await _apiService.getStreamUrl(track.id);

      final dirPath = await getDownloadDirectoryPath();
      if (dirPath == null) {
        throw Exception('Downloads directory is unavailable on this platform');
      }
      final ext = _safeExtension(streamUrl, track.filename);
      final safeName = track.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final path = '$dirPath/$safeName$ext';

      await _apiService.downloadFile(
        streamUrl,
        path,
        onProgress: (received, total) {
          if (total > 0) {
            _downloadProgress[track.id] = received / total;
            notifyListeners();
          }
        },
      );

      track.localPath = path;
      await store.putTrack(track);
      if (_currentTrack?.id == track.id) {
        _currentTrack!.localPath = path;
      }
      return true;
    } catch (e) {
      debugPrint('Download error: $e');
      _lastError = 'Download failed: ${e.toString().replaceFirst('Exception: ', '')}';
      return false;
    } finally {
      _downloadingIds.remove(track.id);
      _downloadProgress.remove(track.id);
      notifyListeners();
    }
  }

  Future<void> removeDownload(Track track) async {
    if (track.localPath != null) {
      if (kIsWeb && track.localPath!.startsWith('webcache:')) {
        final url = track.localPath!.substring('webcache:'.length);
        await removeCachedAudio(url);
      } else if (!kIsWeb) {
        await deleteLocalFile(track.localPath!);
      }
      track.localPath = null;
      await store.clearLocalPath(track.id);
      if (_currentTrack?.id == track.id) {
        _currentTrack!.localPath = null;
      }
      notifyListeners();
    }
  }

  Future<void> clearAllDownloads() async {
    final downloaded = store.getDownloadedTracks();
    for (final track in downloaded) {
      if (track.localPath != null) {
        await deleteLocalFile(track.localPath!);
        track.localPath = null;
        await store.putTrack(track, save: false);
        if (_currentTrack?.id == track.id) {
          _currentTrack!.localPath = null;
        }
      }
    }
    await store.flush();
    notifyListeners();
  }

  Future<void> clearDataOnLogout() async {
    _isSyncing = false;
    _isAuthenticated = false;
    await _audioHandler.stop();

    final downloaded = store.getDownloadedTracks();
    for (final track in downloaded) {
      if (track.localPath != null) {
        try {
          await deleteLocalFile(track.localPath!);
        } catch (e) {
          debugPrint('Error deleting file on logout: $e');
        }
      }
    }

    await store.clearLibraryData();
    _playlists = [];
    _currentTrack = null;
    _currentPlaylist = [];
    _currentIndex = -1;
    _recentTracks.clear();
    _lastError = null;
    await _loadLocalPlaylists();
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _syncStateDebounce?.cancel();
    _connectivitySub?.cancel();
    _stateSub?.cancel();
    _durationSub?.cancel();
    _positionSub?.cancel();
    _favoritesController.close();
    super.dispose();
  }
}
