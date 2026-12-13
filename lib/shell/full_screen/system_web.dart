import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';

@JS('document')
external _Document get _document;

extension type _Document(JSObject _) implements JSObject {
  external JSObject? get fullscreenElement;
  external JSObject get documentElement;
  external JSPromise<JSAny?> exitFullscreen();
  external void addEventListener(String type, JSFunction listener);
}

/// Takes the browser full screen, or out of it. A browser without the
/// Fullscreen API, as Safari on an iPhone, keeps its bars.
void showSystemFullScreen(bool on) {
  final page = _document.documentElement;
  if (on) {
    if (_document.fullscreenElement != null || !page.has('requestFullscreen')) {
      return;
    }
    // Refused without a user's tap, which the control always is.
    page
        .callMethod<JSPromise<JSAny?>>('requestFullscreen'.toJS)
        .toDart
        .ignore();
  } else if (_document.fullscreenElement != null) {
    _document.exitFullscreen().toDart.ignore();
  }
}

/// Calls [left] when the browser leaves full screen by itself, as its own
/// Esc does before the app sees the key.
void onSystemFullScreenLeft(VoidCallback left) {
  _document.addEventListener(
    'fullscreenchange',
    ((JSAny _) {
      if (_document.fullscreenElement == null) left();
    }).toJS,
  );
}
