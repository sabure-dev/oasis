import 'dart:js_interop';

@JS('window.localStorage')
external _Storage? get _localStorage;

extension type _Storage(JSObject _) implements JSObject {
  external JSString? getItem(JSString key);
  external void setItem(JSString key, JSString value);
}

final Map<String, String> _memoryFallback = {};

Future<String?> readStoreString(String key) async {
  try {
    final storage = _localStorage;
    if (storage != null) {
      return storage.getItem(key.toJS)?.toDart;
    }
  } catch (_) {}
  return _memoryFallback[key];
}

Future<void> writeStoreString(String key, String value) async {
  try {
    final storage = _localStorage;
    if (storage != null) {
      storage.setItem(key.toJS, value.toJS);
      return;
    }
  } catch (_) {}
  _memoryFallback[key] = value;
}

Future<bool> localFileExists(String path) async => false;

Future<int> localFileLength(String path) async => 0;

Future<void> deleteLocalFile(String path) async {}

Future<String?> getDownloadDirectoryPath() async => null;

bool get isAndroidPlatform => false;
