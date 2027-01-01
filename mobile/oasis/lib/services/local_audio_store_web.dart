import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

@JS('indexedDB')
external _IDBFactory get _indexedDB;

@JS('URL')
external _Url get _url;

@JS('Blob')
extension type _Blob._(JSObject _) implements JSObject {
  external factory _Blob(JSArray<JSAny> parts, _BlobOptions options);
}

extension type _BlobOptions._(JSObject _) implements JSObject {
  external factory _BlobOptions({JSString type});
}

extension type _Url(JSObject _) implements JSObject {
  external JSString createObjectURL(_Blob blob);
  external void revokeObjectURL(JSString url);
}

extension type _IDBFactory(JSObject _) implements JSObject {
  external _IDBOpenRequest open(JSString name, int version);
}

extension type _IDBOpenRequest(JSObject _) implements JSObject {
  external set onupgradeneeded(JSFunction? cb);
  external set onsuccess(JSFunction? cb);
  external set onerror(JSFunction? cb);
  external _IDBDatabase get result;
}

extension type _IDBDatabase(JSObject _) implements JSObject {
  external _IDBObjectStore createObjectStore(JSString name);
  external _IDBTransaction transaction(JSString storeName, JSString mode);
  external void close();
}

extension type _IDBTransaction(JSObject _) implements JSObject {
  external _IDBObjectStore objectStore(JSString name);
  external set oncomplete(JSFunction? cb);
  external set onerror(JSFunction? cb);
}

extension type _IDBObjectStore(JSObject _) implements JSObject {
  external _IDBRequest put(JSAny value, JSString key);
  external _IDBRequest get(JSString key);
  external _IDBRequest delete(JSString key);
}

extension type _IDBRequest(JSObject _) implements JSObject {
  external set onsuccess(JSFunction? cb);
  external set onerror(JSFunction? cb);
  external JSAny? get result;
}

const _dbName = 'oasis_local_audio_v1';
const _storeName = 'files';

final Map<String, String> _blobUrlCache = {};

String _guessMime(String filename) {
  final lower = filename.toLowerCase();
  if (lower.endsWith('.flac')) return 'audio/flac';
  if (lower.endsWith('.wav')) return 'audio/wav';
  if (lower.endsWith('.ogg') || lower.endsWith('.opus')) return 'audio/ogg';
  if (lower.endsWith('.m4a') || lower.endsWith('.aac')) return 'audio/mp4';
  if (lower.endsWith('.webm')) return 'audio/webm';
  return 'audio/mpeg';
}

Future<_IDBDatabase> _openDb() {
  final completer = Completer<_IDBDatabase>();
  final req = _indexedDB.open(_dbName.toJS, 1);
  req.onupgradeneeded = ((JSAny? _) {
    try {
      req.result.createObjectStore(_storeName.toJS);
    } catch (_) {}
  }).toJS;
  req.onsuccess = ((JSAny? _) {
    if (!completer.isCompleted) completer.complete(req.result);
  }).toJS;
  req.onerror = ((JSAny? _) {
    if (!completer.isCompleted) {
      completer.completeError(Exception('IndexedDB open failed'));
    }
  }).toJS;
  return completer.future;
}

/// Stores raw audio bytes strictly inside the user's browser IndexedDB.
/// Never uploads anything to the server. Returns a playable `blob:` URL.
Future<String> saveLocalAudioBytes({
  required String id,
  required Uint8List bytes,
  required String filename,
}) async {
  final db = await _openDb();
  final mime = _guessMime(filename);
  final blob = _Blob(<JSAny>[bytes.toJS].toJS, _BlobOptions(type: mime.toJS));

  final completer = Completer<void>();
  final tx = db.transaction(_storeName.toJS, 'readwrite'.toJS);
  tx.objectStore(_storeName.toJS).put(blob, id.toJS);
  tx.oncomplete = ((JSAny? _) {
    db.close();
    if (!completer.isCompleted) completer.complete();
  }).toJS;
  tx.onerror = ((JSAny? _) {
    db.close();
    if (!completer.isCompleted) {
      completer.completeError(Exception('Failed to store local audio'));
    }
  }).toJS;
  await completer.future;

  final oldUrl = _blobUrlCache.remove(id);
  if (oldUrl != null) {
    try {
      _url.revokeObjectURL(oldUrl.toJS);
    } catch (_) {}
  }
  final blobUrl = _url.createObjectURL(blob).toDart;
  _blobUrlCache[id] = blobUrl;
  return blobUrl;
}

/// Resolves a playable `blob:` URL from IndexedDB (survives browser refreshes!).
Future<String?> resolveLocalAudioUrl(String id, {String? fallbackPath}) async {
  final cached = _blobUrlCache[id];
  if (cached != null && cached.isNotEmpty) return cached;

  final db = await _openDb();
  final completer = Completer<JSAny?>();
  final tx = db.transaction(_storeName.toJS, 'readonly'.toJS);
  final req = tx.objectStore(_storeName.toJS).get(id.toJS);
  req.onsuccess = ((JSAny? _) {
    db.close();
    if (!completer.isCompleted) completer.complete(req.result);
  }).toJS;
  req.onerror = ((JSAny? _) {
    db.close();
    if (!completer.isCompleted) completer.complete(null);
  }).toJS;
  final raw = await completer.future;
  if (raw == null) return null;

  final blob = raw as _Blob;
  final blobUrl = _url.createObjectURL(blob).toDart;
  _blobUrlCache[id] = blobUrl;
  return blobUrl;
}

Future<void> deleteLocalAudio(String id, {String? fallbackPath}) async {
  final cached = _blobUrlCache.remove(id);
  if (cached != null) {
    try {
      _url.revokeObjectURL(cached.toJS);
    } catch (_) {}
  }
  final db = await _openDb();
  final completer = Completer<void>();
  final tx = db.transaction(_storeName.toJS, 'readwrite'.toJS);
  tx.objectStore(_storeName.toJS).delete(id.toJS);
  tx.oncomplete = ((JSAny? _) {
    db.close();
    if (!completer.isCompleted) completer.complete();
  }).toJS;
  tx.onerror = ((JSAny? _) {
    db.close();
    if (!completer.isCompleted) completer.complete();
  }).toJS;
  await completer.future;
}
