import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:oasis/services/auth_token_storage.dart';
import 'package:oasis/models/auth_models.dart';
import 'package:oasis/models/track.dart';
import 'package:oasis/models/user.dart';
import 'package:oasis/services/storage_backend.dart';

class SessionExpiredException implements Exception {
  final String message;
  const SessionExpiredException([this.message = 'Session expired']);

  @override
  String toString() => message;
}

class ApiService {
  ApiService._internal() {
    _dio = Dio(
      BaseOptions(
        baseUrl: _resolveBaseUrl(),
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 15),
        headers: const {'Content-Type': 'application/json'},
      ),
    );

    _refreshDio = Dio(
      BaseOptions(
        baseUrl: _resolveBaseUrl(),
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 10),
        headers: const {'Content-Type': 'application/json'},
      ),
    );

    _dio.interceptors.add(
      QueuedInterceptorsWrapper(
        onRequest: (options, handler) async {
          if (options.extra['skipAuth'] != true) {
            final token = await _storage.read(key: 'access_token');
            if (token != null && token.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          final statusCode = error.response?.statusCode;
          final isAuthSkipped = error.requestOptions.extra['skipAuth'] == true;
          final alreadyRetried = error.requestOptions.extra['retried'] == true;

          if (statusCode == 401 && !isAuthSkipped && !alreadyRetried) {
            final refreshed = await _refreshAccessToken();
            if (refreshed) {
              final token = await _storage.read(key: 'access_token');
              final retryOptions = error.requestOptions;
              retryOptions.extra['retried'] = true;
              if (token != null) {
                retryOptions.headers['Authorization'] = 'Bearer $token';
              }
              try {
                final response = await _dio.fetch(retryOptions);
                return handler.resolve(response);
              } on DioException catch (retryError) {
                return handler.next(retryError);
              }
            }
          }
          // Soft auto-retry for transient Render cold-start / 502-504 responses on idempotent GETs.
          final method = error.requestOptions.method.toUpperCase();
          final isTransientStatus =
              statusCode == 502 || statusCode == 503 || statusCode == 504;
          final isTransientNet =
              error.type == DioExceptionType.connectionTimeout ||
              error.type == DioExceptionType.connectionError;
          final coldRetries =
              (error.requestOptions.extra['coldRetries'] as int?) ?? 0;
          if (method == 'GET' &&
              (isTransientStatus || isTransientNet) &&
              coldRetries < 2) {
            final opts = error.requestOptions;
            opts.extra['coldRetries'] = coldRetries + 1;
            await Future<void>.delayed(
              Duration(milliseconds: 1500 * (coldRetries + 1)),
            );
            try {
              final response = await _dio.fetch(opts);
              return handler.resolve(response);
            } on DioException catch (retryError) {
              return handler.next(retryError);
            }
          }

          handler.next(error);
        },
      ),
    );
  }

  static final ApiService instance = ApiService._internal();
  factory ApiService() => instance;

  static const String _envBaseUrl = String.fromEnvironment('BACKEND_URL');
  final AuthTokenStorage _storage = AuthTokenStorage.instance;
  late final Dio _dio;
  late final Dio _refreshDio;

  static String get baseUrl => _resolveBaseUrl();

  /// Rewrites archive.org cover URLs through our backend CORS-enabled proxy
  /// so Flutter Web (CanvasKit) can render images and extract palettes cleanly.
  /// Resolves an album cover URL through our CORS/resize proxy.
  /// Pass [width] (160 / 360 / 800) for thumbnails; omit for full resolution.
  /// Includes `v=2` to bypass stale 24h browser caches of old `__ia_thumb.jpg` images.
  static String resolveCoverUrl(String url, {int? width}) {
    if (url.isEmpty) return '';
    const prefix = 'https://archive.org/services/img/';
    String out = url;
    if (url.startsWith(prefix)) {
      final id = url.substring(prefix.length);
      if (id.isNotEmpty) {
        out = '${_resolveBaseUrl()}/music/cover/$id';
      }
    }
    if (out.contains('/music/cover/')) {
      final params = <String>['v=2'];
      if (width != null) params.add('w=$width');
      final sep = out.contains('?') ? '&' : '?';
      out = '$out$sep${params.join('&')}';
    }
    return out;
  }

  /// Resolves relative backend stream URLs (e.g. uploaded tracks) to full URLs.
  static String resolveStreamUrl(String url) {
    if (url.isEmpty) return '';
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    final base = _resolveBaseUrl();
    final uri = Uri.tryParse(base);
    if (uri != null && url.startsWith('/')) {
      return '${uri.scheme}://${uri.authority}$url';
    }
    return url;
  }

  static String _resolveBaseUrl() {
    if (_envBaseUrl.isNotEmpty) return _envBaseUrl;
    if (!kIsWeb && isAndroidPlatform) {
      return 'http://10.0.2.2:8000/api/v1';
    }
    return 'http://localhost:8000/api/v1';
  }

  String _extractError(DioException e, String fallback) {
    final data = e.response?.data;
    if (data is Map && data['detail'] != null) {
      return data['detail'].toString();
    }
    if (data is String && data.isNotEmpty && data.length < 200) {
      return data;
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return 'Connection timed out';
    }
    if (e.type == DioExceptionType.connectionError) {
      return 'Cannot reach server';
    }
    return fallback;
  }

  Future<void> _saveCredentials(AuthResponse authData) async {
    await _storage.write(key: 'access_token', value: authData.accessToken);
    if (authData.refreshToken != null) {
      await _storage.write(key: 'refresh_token', value: authData.refreshToken!);
    }
  }

  Future<bool> _refreshAccessToken() async {
    final refreshToken = await _storage.read(key: 'refresh_token');
    if (refreshToken == null || refreshToken.isEmpty) return false;

    try {
      final response = await _refreshDio.post(
        '/auth/refresh',
        data: {'refresh_token': refreshToken},
      );
      if (response.statusCode == 200 && response.data is Map) {
        final newTokens =
            AuthResponse.fromJson(Map<String, dynamic>.from(response.data));
        await _saveCredentials(newTokens);
        return true;
      }
    } catch (e) {
      debugPrint('Token refresh failed: $e');
    }
    await _storage.deleteAll();
    return false;
  }

  // --- Auth Methods ---

  Future<AuthResponse> login(String email, String password) async {
    try {
      final response = await _dio.post(
        '/auth/login',
        data: {'email': email, 'password': password},
        options: Options(extra: {'skipAuth': true}),
      );
      final authData =
          AuthResponse.fromJson(Map<String, dynamic>.from(response.data));
      await _saveCredentials(authData);
      return authData;
    } on DioException catch (e) {
      throw Exception(_extractError(e, 'Login failed'));
    }
  }

  Future<AuthResponse> register(
    String username,
    String email,
    String password,
  ) async {
    try {
      final response = await _dio.post(
        '/auth/register',
        data: {'username': username, 'email': email, 'password': password},
        options: Options(extra: {'skipAuth': true}),
      );
      final authData =
          AuthResponse.fromJson(Map<String, dynamic>.from(response.data));
      await _saveCredentials(authData);
      return authData;
    } on DioException catch (e) {
      throw Exception(_extractError(e, 'Registration failed'));
    }
  }

  Future<void> logout() async {
    try {
      final token = await _storage.read(key: 'access_token');
      if (token != null && token.isNotEmpty) {
        await _dio.post(
          '/auth/logout',
          options: Options(extra: {'retried': true}),
        );
      }
    } catch (_) {
      // Best-effort backend logout; always wipe local tokens below.
    } finally {
      await _storage.deleteAll();
    }
  }

  Future<void> deleteAccount() async {
    try {
      await _dio.delete('/auth/me');
    } on DioException catch (e) {
      throw Exception(_extractError(e, 'Failed to delete account'));
    }
    await _storage.deleteAll();
  }

  Future<User> getUserProfile() async {
    try {
      final response = await _dio.get('/auth/me');
      return User.fromJson(Map<String, dynamic>.from(response.data));
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        throw const SessionExpiredException();
      }
      throw Exception(_extractError(e, 'Failed to load profile'));
    }
  }

  Future<void> requestVerification() async {
    try {
      await _dio.post('/auth/verify/request');
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        throw const SessionExpiredException();
      }
      throw Exception(_extractError(e, 'Failed to send verification code'));
    }
  }

  Future<void> confirmVerification(String code) async {
    try {
      await _dio.post('/auth/verify/confirm', data: {'code': code});
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        throw const SessionExpiredException();
      }
      throw Exception(_extractError(e, 'Verification failed'));
    }
  }

  Future<void> forgotPassword(String email) async {
    try {
      await _dio.post(
        '/auth/forgot-password',
        data: {'email': email},
        options: Options(extra: {'skipAuth': true}),
      );
    } on DioException catch (e) {
      throw Exception(_extractError(e, 'Failed to send reset code'));
    }
  }

  Future<void> resetPassword(
    String email,
    String code,
    String newPassword,
  ) async {
    try {
      await _dio.post(
        '/auth/reset-password',
        data: {'email': email, 'code': code, 'new_password': newPassword},
        options: Options(extra: {'skipAuth': true}),
      );
    } on DioException catch (e) {
      throw Exception(_extractError(e, 'Failed to reset password'));
    }
  }

  // --- Modern Passwordless & OAuth Methods ---

  Future<void> saveExternalTokens({
    required String accessToken,
    String? refreshToken,
  }) async {
    await _storage.write(key: 'access_token', value: accessToken);
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await _storage.write(key: 'refresh_token', value: refreshToken);
    }
  }

  Future<Map<String, dynamic>> getAuthProviders() async {
    try {
      final response = await _dio.get(
        '/auth/providers',
        options: Options(
          extra: {'skipAuth': true},
          sendTimeout: const Duration(seconds: 25),
          receiveTimeout: const Duration(seconds: 25),
        ),
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      debugPrint('getAuthProviders error: $e');
      return const {
        'google': false,
        'github': false,
        'magic_link': true,
        'qr': true,
        'unreachable': true,
      };
    }
  }

  Future<Map<String, dynamic>> requestMagicLink(
    String email, {
    bool mobile = !kIsWeb,
  }) async {
    try {
      final response = await _dio.post(
        '/auth/magic-link/request',
        data: {'email': email.trim(), 'mobile': mobile},
        options: Options(extra: {'skipAuth': true}),
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      throw Exception(_extractError(e, 'Failed to send sign-in link'));
    }
  }

  Future<AuthResponse> verifyMagicLink(String token) async {
    try {
      final response = await _dio.post(
        '/auth/magic-link/verify',
        data: {'token': token.trim()},
        options: Options(extra: {'skipAuth': true}),
      );
      final authData =
          AuthResponse.fromJson(Map<String, dynamic>.from(response.data));
      await _saveCredentials(authData);
      return authData;
    } on DioException catch (e) {
      throw Exception(_extractError(e, 'Invalid or expired sign-in link'));
    }
  }

  Future<Map<String, dynamic>> startQrLogin() async {
    try {
      final response = await _dio.post(
        '/auth/qr/start',
        options: Options(extra: {'skipAuth': true}),
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      throw Exception(_extractError(e, 'Failed to start QR login'));
    }
  }

  Future<Map<String, dynamic>> pollQrLogin(String code) async {
    try {
      final response = await _dio.get(
        '/auth/qr/poll/$code',
        options: Options(extra: {'skipAuth': true}),
      );
      final data = Map<String, dynamic>.from(response.data as Map);
      if (data['status'] == 'approved' && data['access_token'] is String) {
        await saveExternalTokens(
          accessToken: data['access_token'] as String,
          refreshToken: data['refresh_token'] as String?,
        );
      }
      return data;
    } on DioException {
      return const {'status': 'pending'};
    } catch (e) {
      return {'status': 'error', 'message': e.toString()};
    }
  }

  Future<void> approveQrLogin(String code) async {
    try {
      await _dio.post(
        '/auth/qr/approve',
        data: {'code': code.trim()},
      );
    } on DioException catch (e) {
      throw Exception(_extractError(e, 'Failed to approve device sign-in'));
    }
  }

  Future<String> getOAuthStartUrl(
    String provider, {
    bool mobile = !kIsWeb,
  }) async {
    try {
      final response = await _dio.get(
        '/auth/oauth/$provider/start',
        queryParameters: {'mobile': mobile},
        options: Options(extra: {'skipAuth': true}),
      );
      final data = Map<String, dynamic>.from(response.data as Map);
      return (data['url'] ?? '').toString();
    } on DioException catch (e) {
      throw Exception(_extractError(e, 'OAuth provider is not configured'));
    }
  }

  // --- Music Methods (Internet Archive) ---

  Future<List<Track>> search(
    String query, {
    int offset = 0,
    int limit = 20,
    bool musicOnly = true,
    String sort = 'downloads desc',
  }) async {
    try {
      final response = await _dio.get(
        '/music/search',
        queryParameters: {
          'query': query,
          'offset': offset,
          'limit': limit,
          'music_only': musicOnly,
          'sort': sort,
        },
      );
      final list = response.data as List<dynamic>;
      return list
          .map((item) => Track.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        throw const SessionExpiredException();
      }
      throw Exception(_extractError(e, 'Search failed'));
    }
  }

  Future<List<Track>> getItemTracks(String identifier) async {
    try {
      final encodedId = Uri.encodeComponent(identifier);
      final response = await _dio.get('/music/items/$encodedId/tracks');
      final list = response.data as List<dynamic>;
      return list
          .map((item) => Track.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        throw const SessionExpiredException();
      }
      throw Exception(_extractError(e, 'Failed to load item tracks'));
    }
  }

  Future<String> getStreamUrl(String trackId) async {
    try {
      final encodedId = Uri.encodeComponent(trackId);
      final response = await _dio.get('/music/stream/$encodedId');
      final data = Map<String, dynamic>.from(response.data as Map);
      final url = data['url']?.toString();
      if (url == null || url.isEmpty) {
        throw Exception('Stream URL is empty');
      }
      return url;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        throw const SessionExpiredException();
      }
      throw Exception(_extractError(e, 'Failed to load stream URL'));
    }
  }

  Future<void> downloadFile(
    String url,
    String savePath, {
    void Function(int received, int total)? onProgress,
  }) async {
    await _refreshDio.download(
      url,
      savePath,
      options: Options(
        responseType: ResponseType.bytes,
        followRedirects: true,
        receiveTimeout: const Duration(minutes: 5),
      ),
      onReceiveProgress: onProgress,
    );
  }

  // --- Playlists ---

  Future<List<Map<String, dynamic>>> fetchPlaylistsRaw() async {
    try {
      final response = await _dio.get('/music/playlists');
      final list = response.data as List<dynamic>;
      return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        throw const SessionExpiredException();
      }
      throw Exception(_extractError(e, 'Failed to fetch playlists'));
    }
  }

  Future<int> createPlaylist(String name) async {
    try {
      final response = await _dio.post(
        '/music/playlists',
        data: {'name': name},
      );
      final body = Map<String, dynamic>.from(response.data as Map);
      return (body['id'] as num).toInt();
    } on DioException catch (e) {
      throw Exception(_extractError(e, 'Failed to create playlist'));
    }
  }

  Future<void> deletePlaylist(int remoteId) async {
    try {
      await _dio.delete('/music/playlists/$remoteId');
    } on DioException catch (e) {
      if (e.response?.statusCode != 404) {
        throw Exception(_extractError(e, 'Failed to delete playlist'));
      }
    }
  }

  Future<void> addTrackToPlaylist(int playlistRemoteId, Track track) async {
    try {
      await _dio.post(
        '/music/playlists/$playlistRemoteId/tracks',
        data: track.toApiJson(),
      );
    } on DioException catch (e) {
      throw Exception(_extractError(e, 'Failed to add track to playlist'));
    }
  }

  Future<void> removeTrackFromPlaylist(
    int playlistRemoteId,
    String trackId,
  ) async {
    try {
      final encodedTrackId = Uri.encodeComponent(trackId);
      await _dio.delete(
        '/music/playlists/$playlistRemoteId/tracks/$encodedTrackId',
      );
    } on DioException catch (e) {
      if (e.response?.statusCode != 404) {
        throw Exception(_extractError(e, 'Failed to remove track'));
      }
    }
  }

  Future<Map<String, dynamic>> getSyncState() async {
    try {
      final response = await _dio.get('/music/sync-state');
      final data = Map<String, dynamic>.from(response.data as Map);
      final payload = data['payload'];
      return payload is Map ? Map<String, dynamic>.from(payload) : {};
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        throw const SessionExpiredException();
      }
      throw Exception(_extractError(e, 'Failed to fetch sync state'));
    }
  }

  Future<void> putSyncState(Map<String, dynamic> payload) async {
    try {
      await _dio.put('/music/sync-state', data: {'payload': payload});
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        throw const SessionExpiredException();
      }
      throw Exception(_extractError(e, 'Failed to upload sync state'));
    }
  }

  // --- User Audio Uploads ---

  Future<List<Track>> getUploadedTracks() async {
    try {
      final response = await _dio.get(
        '/music/uploads',
        options: Options(extra: {'skipAuth': true}),
      );
      final list = response.data as List<dynamic>;
      return list.map((e) {
        final json = Map<String, dynamic>.from(e as Map);
        final rawStream = (json['streamUrl'] ?? '').toString();
        json['streamUrl'] = resolveStreamUrl(rawStream);
        return Track.fromJson(json);
      }).toList();
    } on DioException catch (e) {
      throw Exception(_extractError(e, 'Failed to load uploaded tracks'));
    }
  }

  Future<Track> uploadAudioTrack({
    required Uint8List bytes,
    required String filename,
    String? title,
    String? artist,
    int duration = 0,
  }) async {
    try {
      final form = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: filename),
        if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
        if (artist != null && artist.trim().isNotEmpty) 'artist': artist.trim(),
        'duration': duration,
      });
      final response = await _dio.post(
        '/music/uploads',
        data: form,
        options: Options(
          contentType: 'multipart/form-data',
          sendTimeout: const Duration(minutes: 2),
          receiveTimeout: const Duration(minutes: 2),
          extra: {'skipAuth': true},
        ),
      );
      final json = Map<String, dynamic>.from(response.data as Map);
      final rawStream = (json['streamUrl'] ?? '').toString();
      json['streamUrl'] = resolveStreamUrl(rawStream);
      return Track.fromJson(json);
    } on DioException catch (e) {
      throw Exception(_extractError(e, 'Upload failed'));
    }
  }

  Future<Track> updateUploadedTrack({
    required String trackId,
    required String title,
    required String artist,
    required String album,
  }) async {
    final uploadId = trackId.startsWith('upload:')
        ? trackId.substring('upload:'.length)
        : trackId;
    try {
      final response = await _dio.patch(
        '/music/uploads/$uploadId',
        data: {
          'title': title.trim(),
          'artist': artist.trim(),
          'album': album.trim(),
        },
        options: Options(extra: {'skipAuth': true}),
      );
      final json = Map<String, dynamic>.from(response.data as Map);
      final rawStream = (json['streamUrl'] ?? '').toString();
      json['streamUrl'] = resolveStreamUrl(rawStream);
      return Track.fromJson(json);
    } on DioException catch (e) {
      throw Exception(_extractError(e, 'Failed to update track info'));
    }
  }

  Future<void> deleteUploadedTrack(String trackId) async {
    final uploadId = trackId.startsWith('upload:')
        ? trackId.substring('upload:'.length)
        : trackId;
    try {
      await _dio.delete(
        '/music/uploads/$uploadId',
        options: Options(extra: {'skipAuth': true}),
      );
    } on DioException catch (e) {
      if (e.response?.statusCode != 404) {
        throw Exception(_extractError(e, 'Failed to delete uploaded track'));
      }
    }
  }
}
