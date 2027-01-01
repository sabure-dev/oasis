import 'dart:js_interop';

@JS('window')
external _Window get _window;

extension type _Window(JSObject _) implements JSObject {
  external _Location get location;
  external _History get history;
}

extension type _Location(JSObject _) implements JSObject {
  external set href(JSString url);
  external JSString get pathname;
  external JSString get search;
}

extension type _History(JSObject _) implements JSObject {
  external void replaceState(JSAny? data, JSString unused, JSString url);
}

Future<void> openExternalUrl(String url) async {
  _window.location.href = url.toJS;
}

void clearUrlFragment() {
  try {
    final clean = '${_window.location.pathname.toDart}${_window.location.search.toDart}';
    _window.history.replaceState(null, ''.toJS, clean.toJS);
  } catch (_) {}
}
