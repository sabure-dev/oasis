import 'dart:async';
import 'dart:convert';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:oasis/services/auth_token_storage.dart';
import 'package:oasis/models/user.dart';
import 'package:oasis/services/api_service.dart';
import 'package:oasis/services/browser_redirect.dart';

class AuthProvider extends ChangeNotifier {
  final ApiService _apiService = ApiService.instance;
  final AuthTokenStorage _storage = AuthTokenStorage.instance;

  bool _isAuthenticated = false;
  User? _currentUser;
  bool _isLoading = true;
  bool _isOffline = false;
  String? _authError;
  StreamSubscription<Uri>? _linkSub;
  AppLinks? _appLinks;

  bool get isAuthenticated => _isAuthenticated;
  User? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  bool get isOffline => _isOffline;
  String? get authError => _authError;

  void clearAuthError() {
    if (_authError == null) return;
    _authError = null;
    notifyListeners();
  }

  /// Allows entering the app with local library/downloads when backend is down.
  void continueOffline() {
    _isOffline = true;
    _isAuthenticated = true;
    _isLoading = false;
    notifyListeners();
  }

  AuthProvider() {
    _initDeepLinks();
    checkAuth();
  }

  void _initDeepLinks() {
    if (kIsWeb) return;
    try {
      _appLinks = AppLinks();
      _linkSub = _appLinks!.uriLinkStream.listen(_handleIncomingUri);
    } catch (e) {
      debugPrint('Deep link init error: $e');
    }
  }

  Future<bool> _handleIncomingUri(Uri uri) async {
    final frag = uri.fragment;
    final query = uri.query;
    final raw = frag.isNotEmpty ? frag : query;
    if (raw.isEmpty) return false;
    final params = Uri.splitQueryString(
      raw.startsWith('/') ? raw.substring(1) : raw,
    );
    final access = params['access_token'];
    final refresh = params['refresh_token'];
    final magicToken = params['magic_token'];

    if (access != null && access.isNotEmpty) {
      if (kIsWeb) clearUrlFragment();
      try {
        await _apiService.saveExternalTokens(
          accessToken: access,
          refreshToken: refresh,
        );
        _authError = null;
        _isAuthenticated = true;
        await _loadProfile();
        _isLoading = false;
        notifyListeners();
        return true;
      } catch (e) {
        _authError = e.toString().replaceFirst('Exception: ', '');
        debugPrint('OAuth token save failed: $e');
        notifyListeners();
        return false;
      }
    }
    if (magicToken != null && magicToken.isNotEmpty) {
      if (kIsWeb) clearUrlFragment();
      try {
        await _apiService.verifyMagicLink(magicToken);
        _authError = null;
        _isAuthenticated = true;
        await _loadProfile();
        _isLoading = false;
        notifyListeners();
        return true;
      } catch (e) {
        _authError = e.toString().replaceFirst('Exception: ', '');
        debugPrint('Magic link verify failed: $e');
        notifyListeners();
      }
    }
    return false;
  }

  @override
  void dispose() {
    _linkSub?.cancel();
    super.dispose();
  }

  Future<void> checkAuth() async {
    // Handle OAuth / Magic Link URL hash fragments on Flutter Web
    if (kIsWeb) {
      final handled = await _handleIncomingUri(Uri.base);
      if (handled) return;
    } else if (_appLinks != null) {
      try {
        final initial = await _appLinks!.getInitialLink();
        if (initial != null && await _handleIncomingUri(initial)) {
          return;
        }
      } catch (e) {
        debugPrint('Initial deep link check error: $e');
      }
    }

    final token = await _storage.read(key: 'access_token');
    if (token != null && token.isNotEmpty) {
      _isAuthenticated = true;
      await _loadProfile();
    } else {
      _isAuthenticated = false;
      _currentUser = null;
      _isOffline = false;
    }
    _isLoading = false;
    notifyListeners();
  }

  Future<void> _loadProfile() async {
    try {
      _currentUser = await _apiService.getUserProfile();
      _isOffline = false;
      await _saveUserToStorage(_currentUser!);
    } on SessionExpiredException {
      await logout();
    } catch (e) {
      debugPrint('Error loading profile: $e');
      final cached = await _loadUserFromStorage();
      if (cached != null) {
        _currentUser = cached;
        _isOffline = true;
      } else {
        _isOffline = true;
        _currentUser = null;
      }
    }
  }

  Future<void> _saveUserToStorage(User user) async {
    try {
      await _storage.write(
        key: 'user_profile',
        value: jsonEncode(user.toJson()),
      );
    } catch (e) {
      debugPrint('Cache save error: $e');
    }
  }

  Future<User?> _loadUserFromStorage() async {
    try {
      final jsonStr = await _storage.read(key: 'user_profile');
      if (jsonStr != null) {
        return User.fromJson(jsonDecode(jsonStr) as Map<String, dynamic>);
      }
    } catch (e) {
      debugPrint('Cache load error: $e');
    }
    return null;
  }

  Future<void> performSafeCall(Future<void> Function() apiCall) async {
    try {
      await apiCall();
    } on SessionExpiredException {
      await logout();
    }
  }

  Future<void> login(String email, String password) async {
    await _apiService.login(email, password);
    _isAuthenticated = true;
    await _loadProfile();
    notifyListeners();
  }

  Future<void> verifyMagicLink(String token) async {
    await _apiService.verifyMagicLink(token);
    _isAuthenticated = true;
    await _loadProfile();
    notifyListeners();
  }

  Future<void> completeQrSignIn() async {
    _isAuthenticated = true;
    await _loadProfile();
    notifyListeners();
  }

  Future<void> register(String username, String email, String password) async {
    await _apiService.register(username, email, password);
    _isAuthenticated = true;
    await _loadProfile();
    notifyListeners();
  }

  Future<void> logout() async {
    await _apiService.logout();
    _isAuthenticated = false;
    _currentUser = null;
    _isOffline = false;
    notifyListeners();
  }

  Future<void> deleteAccount() async {
    await _apiService.deleteAccount();
    _isAuthenticated = false;
    _currentUser = null;
    _isOffline = false;
    notifyListeners();
  }
}
