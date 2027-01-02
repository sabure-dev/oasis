import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

@JS('document')
external _Document get _document;

@JS('URL')
external _Url get _url;

@JS('FileReader')
extension type _FileReader._(JSObject _) implements JSObject {
  external factory _FileReader();
  external set onload(JSFunction? value);
  external set onerror(JSFunction? value);
  external JSAny? get result;
  external void readAsDataURL(_Blob file);
}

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
  external set width(int value);
  external set height(int value);
  external _FileList? get files;
  external void addEventListener(JSString type, JSFunction listener);
  external void click();
  external _CanvasContext2D? getContext(JSString contextId);
  external JSString toDataURL(JSString mimeType, JSNumber quality);
}

extension type _CanvasContext2D(JSObject _) implements JSObject {
  external void drawImage(
    JSAny image,
    num dx,
    num dy,
    num dWidth,
    num dHeight,
  );
}

@JS('Image')
extension type _HtmlImage._(JSObject _) implements JSObject {
  external factory _HtmlImage();
  external set src(JSString value);
  external set onload(JSFunction? value);
  external set onerror(JSFunction? value);
  external int get naturalWidth;
  external int get naturalHeight;
}

extension type _FileList(JSObject _) implements JSObject {
  external int get length;
  external _Blob? item(int index);
}

bool get supportsLocalImagePicker => true;

bool get supportsAudioExport => false;

Future<String?> saveAudioFileToDevice({
  required String sourcePath,
  required String filename,
}) async =>
    null;

/// Picks an image file on Web, resizes to max 512px JPEG via `<canvas>`, and
/// returns a compact `data:image/jpeg;base64,...` URI ready for LocalStore.
Future<String?> pickCoverImageAsDataUri() {
  final completer = Completer<String?>();
  final input = _document.createElement('input'.toJS);
  input.type = 'file'.toJS;
  input.accept = 'image/*'.toJS;

  var done = false;
  void finish(String? value) {
    if (done) return;
    done = true;
    completer.complete(value);
  }

  input.addEventListener(
    'change'.toJS,
    ((JSAny? _) {
      final file = input.files?.item(0);
      if (file == null) {
        finish(null);
        return;
      }
      final reader = _FileReader();
      reader.onload = ((JSAny? _) {
        final raw = reader.result?.dartify()?.toString();
        if (raw == null || raw.isEmpty) {
          finish(null);
          return;
        }
        final img = _HtmlImage();
        img.onload = ((JSAny? _) {
          try {
            const maxDim = 512;
            var w = img.naturalWidth;
            var h = img.naturalHeight;
            if (w <= 0 || h <= 0) {
              finish(raw);
              return;
            }
            if (w > maxDim || h > maxDim) {
              if (w >= h) {
                h = (h * maxDim / w).round();
                w = maxDim;
              } else {
                w = (w * maxDim / h).round();
                h = maxDim;
              }
            }
            final canvas = _document.createElement('canvas'.toJS);
            canvas.width = w;
            canvas.height = h;
            final ctx = canvas.getContext('2d'.toJS);
            if (ctx == null) {
              finish(raw);
              return;
            }
            ctx.drawImage(img, 0, 0, w, h);
            finish(canvas.toDataURL('image/jpeg'.toJS, 0.84.toJS).toDart);
          } catch (_) {
            finish(raw);
          }
        }).toJS;
        img.onerror = ((JSAny? _) => finish(null)).toJS;
        img.src = raw.toJS;
      }).toJS;
      reader.onerror = ((JSAny? _) => finish(null)).toJS;
      reader.readAsDataURL(file);
    }).toJS,
  );

  input.addEventListener('cancel'.toJS, ((JSAny? _) => finish(null)).toJS);
  input.click();
  return completer.future;
}

/// Triggers a PNG download in the browser.
Future<String?> savePngBytes(String filename, Uint8List bytes) async {
  final blob = _Blob(
    <JSAny>[bytes.toJS].toJS,
    _BlobOptions(type: 'image/png'.toJS),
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
  return filename;
}
