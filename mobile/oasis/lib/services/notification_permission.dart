import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const MethodChannel _notifChannel =
    MethodChannel('com.oasis.music/notifications');

bool _permissionPrompted = false;

/// Requests Android 13+ (API 33+) POST_NOTIFICATIONS runtime permission once
/// per session so the media playback notification card can appear in the shade.
Future<bool> requestNotificationPermissionIfNeeded({bool force = false}) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;
  if (_permissionPrompted && !force) return true;
  _permissionPrompted = true;
  try {
    final granted = await _notifChannel.invokeMethod<bool>('requestPermission');
    return granted ?? false;
  } catch (_) {
    return false;
  }
}
