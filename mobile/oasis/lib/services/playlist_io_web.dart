import 'dart:async';
import 'dart:js_interop';

@JS('document')
external _Document get _document;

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

extension type _Document(JSObject _) implements JSObject {
  external _Element createElement(JSString tag);
}

extension type _Element(JSObject _) implements JSObject {
  external set href(JSString value);
  external set download(JSString value);
  external set type(JSString value);
  external set accept(JSString value);
  external _FileList? get files;
  external void addEventListener(JSString type, JSFunction listener);
  external void click();
}

extension type _FileList(JSObject _) implements JSObject {
  external int get length;
  external _File? item(int index);
}

extension type _File(JSObject _) implements JSObject {
  external JSPromise<JSString> text();
}

bool get supportsFileDownload => true;

Future<void> downloadTextFile(String filename, String content) async {
  final blob = _Blob(
    <JSAny>[content.toJS].toJS,
    _BlobOptions(type: 'application/json;charset=utf-8'.toJS),
  );
  final objectUrl = _url.createObjectURL(blob);
  final anchor = _document.createElement('a'.toJS);
  anchor.href = objectUrl;
  anchor.download = filename.toJS;
  anchor.click();
  Future<void>.delayed(
    const Duration(seconds: 2),
    () => _url.revokeObjectURL(objectUrl),
  );
}

Future<String?> pickJsonTextFile() {
  final completer = Completer<String?>();
  final input = _document.createElement('input'.toJS);
  input.type = 'file'.toJS;
  input.accept = '.json,application/json'.toJS;
  var done = false;
  void finish(String? value) {
    if (done) return;
    done = true;
    completer.complete(value);
  }

  input.addEventListener(
    'change'.toJS,
    ((JSAny? _) async {
      try {
        final file = input.files?.item(0);
        if (file == null) {
          finish(null);
          return;
        }
        final text = await file.text().toDart;
        finish(text.toDart);
      } catch (_) {
        finish(null);
      }
    }).toJS,
  );
  input.addEventListener(
    'cancel'.toJS,
    ((JSAny? _) => finish(null)).toJS,
  );
  input.click();
  return completer.future;
}
