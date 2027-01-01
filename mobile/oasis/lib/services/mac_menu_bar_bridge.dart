import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const MethodChannel _menuBarChannel = MethodChannel('com.oasis.music/menubar');

bool get _isMacOs =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

void registerMacMenuBarHandlers({
  required VoidCallback onPlayPause,
  required VoidCallback onPrevious,
  required VoidCallback onNext,
  required VoidCallback onToggleFavorite,
}) {
  if (!_isMacOs) return;
  _menuBarChannel.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'playPause':
        onPlayPause();
      case 'previous':
        onPrevious();
      case 'next':
        onNext();
      case 'toggleFavorite':
        onToggleFavorite();
    }
    return null;
  });
}

Future<void> updateMacMenuBarState({
  required String title,
  required String artist,
  required bool isPlaying,
  required bool isFavorite,
}) async {
  if (!_isMacOs) return;
  try {
    await _menuBarChannel.invokeMethod<void>('updateState', {
      'title': title,
      'artist': artist,
      'isPlaying': isPlaying,
      'isFavorite': isFavorite,
    });
  } catch (_) {}
}
