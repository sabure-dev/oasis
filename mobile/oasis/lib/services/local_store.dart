import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:oasis/models/gradient_theme.dart';
import 'package:oasis/models/playlist.dart';
import 'package:oasis/models/saved_collection.dart';
import 'package:oasis/models/track.dart';
import 'package:oasis/services/storage_backend.dart';

/// Lightweight pure-Dart JSON persistence replacing the abandoned Isar v3 native plugin.
/// Works across Android, iOS, macOS, Windows, Linux (file-backed) and Web (localStorage).
class LocalStore {
  static const String _fileName = 'oasis_store.json';

  final Map<String, Track> _tracks = {};
  final Map<String, Playlist> _playlists = {};
  final Map<String, SavedCollection> _savedCollections = {};
  final List<GradientTheme> _customThemes = [];
  final List<String> _recentSearches = [];
  final Map<String, List<Track>> _cachedMoodTracks = {};
  final Map<String, String> _cachedLyrics = {};
  final Map<String, int> _playCounts = {};
  int _totalListeningSeconds = 0;
  int _crossfadeSeconds = 0;
  double _playerMotionSpeed = 0.32;
  double _playerGlowIntensity = 0.70;
  bool _autoplayEnabled = true;
  List<String> _cachedUploadIds = [];
  String? _currentThemeName;
  String? _currentThemeId;
  int _idCounter = 0;

  String nextId([String prefix = 'local']) {
    _idCounter++;
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$_idCounter';
  }

  Future<void> init() async {
    try {
      final raw = await readStoreString(_fileName);
      if (raw == null || raw.isEmpty) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;

      final tracksJson = data['tracks'] as List<dynamic>? ?? [];
      for (final item in tracksJson) {
        final track = Track.fromJson(Map<String, dynamic>.from(item as Map));
        if (track.id.isNotEmpty) {
          _tracks[track.id] = track;
        }
      }

      final playlistsJson = data['playlists'] as List<dynamic>? ?? [];
      for (final item in playlistsJson) {
        final playlist =
            Playlist.fromJson(Map<String, dynamic>.from(item as Map));
        if (playlist.id.isNotEmpty) {
          _playlists[playlist.id] = playlist;
        }
      }

      final themesJson = data['custom_themes'] as List<dynamic>? ?? [];
      for (final item in themesJson) {
        _customThemes.add(
          GradientTheme.fromJson(Map<String, dynamic>.from(item as Map)),
        );
      }

      final savedJson = data['saved_collections'] as List<dynamic>? ?? [];
      for (final item in savedJson) {
        final col = SavedCollection.fromJson(
          Map<String, dynamic>.from(item as Map),
        );
        if (col.id.isNotEmpty) {
          _savedCollections[col.id] = col;
        }
      }

      final searchesJson = data['recent_searches'] as List<dynamic>? ?? [];
      for (final item in searchesJson) {
        final s = item.toString().trim();
        if (s.isNotEmpty) _recentSearches.add(s);
      }

      final moodsJson = data['cached_mood_tracks'] as Map<String, dynamic>?;
      if (moodsJson != null) {
        moodsJson.forEach((key, value) {
          if (value is List) {
            _cachedMoodTracks[key] = value
                .map((e) => Track.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList();
          }
        });
      }

      final uploadsJson = data['cached_upload_ids'] as List<dynamic>? ?? [];
      _cachedUploadIds = uploadsJson
          .map((e) => e.toString())
          .where((s) => s.isNotEmpty)
          .toList();

      final lyricsJson = data['cached_lyrics'] as Map<String, dynamic>?;
      if (lyricsJson != null) {
        lyricsJson.forEach((k, v) {
          if (v is String && v.isNotEmpty) _cachedLyrics[k] = v;
        });
      }

      final countsJson = data['play_counts'] as Map<String, dynamic>?;
      if (countsJson != null) {
        countsJson.forEach((k, v) {
          final n = (v as num?)?.toInt() ?? 0;
          if (n > 0) _playCounts[k] = n;
        });
      }

      _totalListeningSeconds =
          (data['total_listening_seconds'] as num?)?.toInt() ?? 0;
      _crossfadeSeconds =
          ((data['crossfade_seconds'] as num?)?.toInt() ?? 0).clamp(0, 8);
      _playerMotionSpeed =
          ((data['player_motion_speed'] as num?)?.toDouble() ?? 0.32)
              .clamp(0.0, 1.0);
      _playerGlowIntensity =
          ((data['player_glow_intensity'] as num?)?.toDouble() ?? 0.70)
              .clamp(0.0, 1.0);
      _autoplayEnabled = data['autoplay_enabled'] as bool? ?? true;

      _currentThemeName = data['current_theme_name'] as String?;
      _currentThemeId = data['current_theme_id'] as String?;
    } catch (e) {
      debugPrint('LocalStore failed to load existing store: $e');
    }
  }

  Future<void> _persist() async {
    final payload = jsonEncode({
      'tracks': _tracks.values.map((t) => t.toJson()).toList(),
      'playlists': _playlists.values.map((p) => p.toJson()).toList(),
      'saved_collections':
          _savedCollections.values.map((c) => c.toJson()).toList(),
      'custom_themes': _customThemes.map((t) => t.toJson()).toList(),
      'recent_searches': _recentSearches,
      'cached_mood_tracks': _cachedMoodTracks.map(
        (k, v) => MapEntry(k, v.map((t) => t.toJson()).toList()),
      ),
      'cached_upload_ids': _cachedUploadIds,
      'cached_lyrics': _cachedLyrics,
      'play_counts': _playCounts,
      'total_listening_seconds': _totalListeningSeconds,
      'crossfade_seconds': _crossfadeSeconds,
      'player_motion_speed': _playerMotionSpeed,
      'player_glow_intensity': _playerGlowIntensity,
      'autoplay_enabled': _autoplayEnabled,
      'current_theme_name': _currentThemeName,
      'current_theme_id': _currentThemeId,
    });
    await writeStoreString(_fileName, payload);
  }

  // --- Tracks ---

  Track? getTrack(String id) => _tracks[id];

  Iterable<Track> get allTracks => _tracks.values;

  Map<String, List<Track>> getAllCachedMoodTracks() =>
      Map.unmodifiable(_cachedMoodTracks);

  Future<void> setCachedMoodTracks(String query, List<Track> tracks) async {
    _cachedMoodTracks[query] = List<Track>.from(tracks);
    await _persist();
  }

  List<Track> getCachedUploads() => getTracksByIds(_cachedUploadIds);

  Future<void> setCachedUploadIds(List<String> ids) async {
    _cachedUploadIds = ids.where((id) => id.isNotEmpty).toList();
    await _persist();
  }

  // --- Lyrics cache ---

  String? getCachedLyrics(String trackId) => _cachedLyrics[trackId];

  Future<void> setCachedLyrics(String trackId, String jsonPayload) async {
    _cachedLyrics[trackId] = jsonPayload;
    if (_cachedLyrics.length > 200) {
      _cachedLyrics.remove(_cachedLyrics.keys.first);
    }
    await _persist();
  }

  // --- Listening stats & smart playlists ---

  Map<String, int> getPlayCounts() => Map.unmodifiable(_playCounts);

  int getPlayCount(String trackId) => _playCounts[trackId] ?? 0;

  int get totalPlays =>
      _playCounts.values.fold<int>(0, (sum, count) => sum + count);

  int get totalListeningSeconds => _totalListeningSeconds;

  Future<void> recordPlay(Track track) async {
    await putTrack(track, save: false);
    _playCounts[track.id] = (_playCounts[track.id] ?? 0) + 1;
    await _persist();
  }

  Future<int> removePlayCount(String trackId) async {
    final prev = _playCounts.remove(trackId) ?? 0;
    if (prev > 0) await _persist();
    return prev;
  }

  Future<void> setPlayCount(String trackId, int count) async {
    if (count <= 0) {
      _playCounts.remove(trackId);
    } else {
      _playCounts[trackId] = count;
    }
    await _persist();
  }

  Future<void> addListeningSeconds(int seconds) async {
    if (seconds <= 0) return;
    _totalListeningSeconds += seconds;
    await _persist();
  }

  // --- Crossfade preference ---

  int get crossfadeSeconds => _crossfadeSeconds;

  Future<void> setCrossfadeSeconds(int seconds) async {
    _crossfadeSeconds = seconds.clamp(0, 8);
    await _persist();
  }

  // --- Fullscreen player atmosphere preferences ---

  double get playerMotionSpeed => _playerMotionSpeed;
  double get playerGlowIntensity => _playerGlowIntensity;

  Future<void> setPlayerMotionSpeed(double value) async {
    _playerMotionSpeed = value.clamp(0.0, 1.0);
    await _persist();
  }

  Future<void> setPlayerGlowIntensity(double value) async {
    _playerGlowIntensity = value.clamp(0.0, 1.0);
    await _persist();
  }

  bool get autoplayEnabled => _autoplayEnabled;

  Future<void> setAutoplayEnabled(bool enabled) async {
    _autoplayEnabled = enabled;
    await _persist();
  }

  List<Track> getTracksByIds(List<String> ids) {
    final result = <Track>[];
    for (final id in ids) {
      final t = _tracks[id];
      if (t != null) result.add(t);
    }
    return result;
  }

  List<Track> getDownloadedTracks() {
    return _tracks.values
        .where((t) => t.localPath != null && t.localPath!.isNotEmpty)
        .toList();
  }

  Future<void> putTrack(Track track, {bool save = true}) async {
    final existing = _tracks[track.id];
    if (existing != null &&
        existing.localPath != null &&
        track.localPath == null) {
      track.localPath = existing.localPath;
    }
    _tracks[track.id] = track;
    if (save) await _persist();
  }

  Future<void> clearLocalPath(String trackId) async {
    final track = _tracks[trackId];
    if (track != null) {
      track.localPath = null;
      await _persist();
    }
  }

  // --- Playlists ---

  List<Playlist> getAllPlaylists() => _playlists.values.toList();

  Playlist? getPlaylist(String id) => _playlists[id];

  Playlist? findPlaylistByName(String name) {
    for (final p in _playlists.values) {
      if (p.name == name) return p;
    }
    return null;
  }

  Playlist? findPlaylistByRemoteId(int remoteId) {
    for (final p in _playlists.values) {
      if (p.remoteId == remoteId) return p;
    }
    return null;
  }

  Future<void> putPlaylist(Playlist playlist, {bool save = true}) async {
    _playlists[playlist.id] = playlist;
    if (save) await _persist();
  }

  Future<void> deletePlaylist(String id, {bool save = true}) async {
    _playlists.remove(id);
    if (save) await _persist();
  }

  Future<void> clearLibraryData() async {
    _playlists.clear();
    _tracks.clear();
    _savedCollections.clear();
    await _persist();
  }

  // --- Saved Artists & Albums ---

  List<SavedCollection> getSavedCollections(SavedCollectionKind kind) {
    final items = _savedCollections.values
        .where((c) => c.kind == kind)
        .toList()
      ..sort((a, b) => b.savedAt.compareTo(a.savedAt));
    return items;
  }

  bool isSavedCollection(String id) => _savedCollections.containsKey(id);

  Future<void> putSavedCollection(SavedCollection item) async {
    _savedCollections[item.id] = item;
    await _persist();
  }

  Future<void> removeSavedCollection(String id) async {
    if (_savedCollections.remove(id) != null) {
      await _persist();
    }
  }

  // --- Recent Searches ---

  List<String> getRecentSearches() => List.unmodifiable(_recentSearches);

  Future<void> addRecentSearch(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return;
    _recentSearches.removeWhere((s) => s.toLowerCase() == clean.toLowerCase());
    _recentSearches.insert(0, clean);
    if (_recentSearches.length > 8) _recentSearches.removeLast();
    await _persist();
  }

  Future<void> removeRecentSearch(String query) async {
    _recentSearches.removeWhere((s) => s.toLowerCase() == query.toLowerCase());
    await _persist();
  }

  Future<void> clearRecentSearches() async {
    _recentSearches.clear();
    await _persist();
  }

  Future<void> flush() => _persist();

  // --- Cross-Device Sync Export / Merge ---

  /// Exports syncable user metadata (NO local audio bytes or offline file paths).
  Map<String, dynamic> exportSyncState() {
    return {
      'saved_collections':
          _savedCollections.values.map((c) => c.toJson()).toList(),
      'recent_searches': _recentSearches,
      'play_counts': _playCounts,
      'total_listening_seconds': _totalListeningSeconds,
      'crossfade_seconds': _crossfadeSeconds,
      'theme_name': _currentThemeName,
    };
  }

  /// Merges remote sync state cleanly into the local store without losing local progress.
  Future<void> mergeSyncState(Map<String, dynamic> remote) async {
    final remoteSaved = remote['saved_collections'] as List<dynamic>? ?? const [];
    for (final raw in remoteSaved) {
      if (raw is! Map) continue;
      final col = SavedCollection.fromJson(Map<String, dynamic>.from(raw));
      if (col.id.isEmpty) continue;
      final existing = _savedCollections[col.id];
      if (existing == null || col.savedAt.isAfter(existing.savedAt)) {
        _savedCollections[col.id] = col;
      }
    }

    final remoteSearches = remote['recent_searches'] as List<dynamic>? ?? const [];
    for (final item in remoteSearches.reversed) {
      final s = item.toString().trim();
      if (s.isEmpty) continue;
      _recentSearches.removeWhere((e) => e.toLowerCase() == s.toLowerCase());
      _recentSearches.insert(0, s);
    }
    if (_recentSearches.length > 8) {
      _recentSearches.removeRange(8, _recentSearches.length);
    }

    final remoteCounts = remote['play_counts'] as Map<String, dynamic>?;
    if (remoteCounts != null) {
      remoteCounts.forEach((k, v) {
        final count = (v as num?)?.toInt() ?? 0;
        final cur = _playCounts[k] ?? 0;
        if (count > cur) _playCounts[k] = count;
      });
    }

    final remoteSec = (remote['total_listening_seconds'] as num?)?.toInt() ?? 0;
    if (remoteSec > _totalListeningSeconds) {
      _totalListeningSeconds = remoteSec;
    }

    if (_crossfadeSeconds == 0 && remote['crossfade_seconds'] is num) {
      _crossfadeSeconds =
          (remote['crossfade_seconds'] as num).toInt().clamp(0, 8);
    }

    final remoteTheme = remote['theme_name']?.toString();
    if ((_currentThemeName == null || _currentThemeName!.isEmpty) &&
        remoteTheme != null &&
        remoteTheme.isNotEmpty) {
      _currentThemeName = remoteTheme;
    }

    await _persist();
  }

  // --- Themes ---

  List<GradientTheme> getCustomThemes() => List.unmodifiable(_customThemes);

  String? get currentThemeName => _currentThemeName;

  String? get currentThemeId => _currentThemeId;

  Future<void> setCurrentTheme({String? id, required String name}) async {
    _currentThemeId = id;
    _currentThemeName = name;
    await _persist();
  }

  Future<GradientTheme> addCustomTheme(GradientTheme theme) async {
    final saved = theme.copyWith(
      id: theme.id ?? nextId('theme'),
      isPreset: false,
    );
    _customThemes.add(saved);
    await _persist();
    return saved;
  }

  Future<void> removeCustomThemeByIndex(int index) async {
    if (index >= 0 && index < _customThemes.length) {
      final removed = _customThemes.removeAt(index);
      if (removed.id != null && removed.id == _currentThemeId) {
        _currentThemeId = null;
        _currentThemeName = null;
      }
      await _persist();
    }
  }
}
