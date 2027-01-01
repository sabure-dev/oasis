import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'audio_picker_types.dart';

@JS('document')
external _Document get _document;

extension type _Document(JSObject _) implements JSObject {
  external _InputElement createElement(JSString tag);
}

extension type _InputElement(JSObject _) implements JSObject {
  external set type(JSString value);
  external set accept(JSString value);
  external set multiple(bool value);
  external _FileList? get files;
  external void addEventListener(JSString type, JSFunction listener);
  external void click();
}

extension type _FileList(JSObject _) implements JSObject {
  external int get length;
  external _File? item(int index);
}

extension type _File(JSObject _) implements JSObject {
  external JSString get name;
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

bool get supportsAudioFilePicker => true;

/// Zero-dependency web audio file picker using standard HTML `<input type="file">`.
Future<List<PickedAudioFile>> pickAudioFiles() {
  final completer = Completer<List<PickedAudioFile>>();
  final input = _document.createElement('input'.toJS);
  input.type = 'file'.toJS;
  input.accept = 'audio/*,.mp3,.m4a,.wav,.ogg,.flac,.opus,.aac,.webm'.toJS;
  input.multiple = true;

  var completed = false;
  void finish(List<PickedAudioFile> files) {
    if (completed) return;
    completed = true;
    completer.complete(files);
  }

  input.addEventListener(
    'change'.toJS,
    ((JSAny? _) async {
      try {
        final list = input.files;
        if (list == null || list.length == 0) {
          finish(const []);
          return;
        }
        final result = <PickedAudioFile>[];
        for (var i = 0; i < list.length; i++) {
          final file = list.item(i);
          if (file == null) continue;
          final buffer = await file.arrayBuffer().toDart;
          final bytes = Uint8List.view(buffer.toDart);
          result.add(PickedAudioFile(name: file.name.toDart, bytes: bytes));
        }
        finish(result);
      } catch (_) {
        finish(const []);
      }
    }).toJS,
  );

  input.addEventListener(
    'cancel'.toJS,
    ((JSAny? _) => finish(const [])).toJS,
  );

  input.click();
  return completer.future;
}
