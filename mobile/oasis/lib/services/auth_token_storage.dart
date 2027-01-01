import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:convert';

/// Cross-platform auth token storage.
///
/// Uses [FlutterSecureStorage] on Android, iOS, and Web.
/// On macOS, uses a private JSON file in Application Support because
/// ad-hoc signed `.dmg` builds (without an Apple Developer Team ID) cannot
/// access Apple's Data Protection Keychain (`errSecMissingEntitlement -34018`).
class AuthTokenStorage {
  AuthTokenStorage._();
  static final AuthTokenStorage instance = AuthTokenStorage._();

  final FlutterSecureStorage _secure = const FlutterSecureStorage();
  Map<String, String>? _macCache;
  bool get _useMacFile => !kIsWeb && Platform.isMacOS;

  Future<File> _macFile() async {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return File('${dir.path}/.oasis_auth.json');
  }

  Future<Map<String, String>> _loadMac() async {
    if (_macCache != null) return _macCache!;
    try {
      final f = await _macFile();
      if (await f.exists()) {
        final raw = await f.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _macCache = decoded.map(
            (k, v) => MapEntry(k.toString(), v?.toString() ?? ''),
          );
          return _macCache!;
        }
      }
    } catch (e) {
      debugPrint('macOS auth read warning: $e');
    }
    _macCache = <String, String>{};
    return _macCache!;
  }

  Future<void> _saveMac(Map<String, String> map) async {
    try {
      final f = await _macFile();
      await f.writeAsString(jsonEncode(map));
    } catch (e) {
      debugPrint('macOS auth write warning: $e');
    }
  }

  Future<String?> read({required String key}) async {
    if (_useMacFile) {
      final map = await _loadMac();
      return map[key];
    }
    return _secure.read(key: key);
  }

  Future<void> write({required String key, required String value}) async {
    if (_useMacFile) {
      final map = await _loadMac();
      map[key] = value;
      await _saveMac(map);
      return;
    }
    await _secure.write(key: key, value: value);
  }

  Future<void> delete({required String key}) async {
    if (_useMacFile) {
      final map = await _loadMac();
      map.remove(key);
      await _saveMac(map);
      return;
    }
    await _secure.delete(key: key);
  }

  Future<void> deleteAll() async {
    if (_useMacFile) {
      _macCache = <String, String>{};
      await _saveMac(_macCache!);
      return;
    }
    await _secure.deleteAll();
  }
}
