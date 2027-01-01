import 'dart:js_interop';

@JS('caches')
external _CacheStorage? get _caches;

extension type _CacheStorage(JSObject _) implements JSObject {
  external JSPromise<_Cache> open(JSString cacheName);
  external JSPromise<JSBoolean> delete(JSString cacheName);
}

extension type _Cache(JSObject _) implements JSObject {
  external JSPromise<JSAny?> add(JSString url);
  external JSPromise<JSAny?> match(JSString url);
  external JSPromise<JSBoolean> delete(JSString url);
  external JSPromise<JSArray<JSAny>> keys();
}

const _cacheName = 'oasis-audio-v1';

bool get supportsWebAudioCache => _caches != null;

Future<bool> cacheAudioUrl(String url) async {
  final storage = _caches;
  if (storage == null || url.isEmpty) return false;
  try {
    final cache = await storage.open(_cacheName.toJS).toDart;
    await cache.add(url.toJS).toDart;
    return true;
  } catch (_) {
    return false;
  }
}

Future<bool> isAudioCached(String url) async {
  final storage = _caches;
  if (storage == null || url.isEmpty) return false;
  try {
    final cache = await storage.open(_cacheName.toJS).toDart;
    final matched = await cache.match(url.toJS).toDart;
    return matched != null;
  } catch (_) {
    return false;
  }
}

Future<bool> removeCachedAudio(String url) async {
  final storage = _caches;
  if (storage == null || url.isEmpty) return false;
  try {
    final cache = await storage.open(_cacheName.toJS).toDart;
    final ok = await cache.delete(url.toJS).toDart;
    return ok.toDart;
  } catch (_) {
    return false;
  }
}

Future<int> countCachedAudio() async {
  final storage = _caches;
  if (storage == null) return 0;
  try {
    final cache = await storage.open(_cacheName.toJS).toDart;
    final keys = await cache.keys().toDart;
    return keys.length;
  } catch (_) {
    return 0;
  }
}

Future<void> clearCachedAudio() async {
  final storage = _caches;
  if (storage == null) return;
  try {
    await storage.delete(_cacheName.toJS).toDart;
  } catch (_) {}
}
