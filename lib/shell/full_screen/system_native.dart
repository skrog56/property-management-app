import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Hides a phone's status and navigation bars, or shows them again. A
/// desktop window is left as it is: making it full screen takes a plugin.
void showSystemFullScreen(bool on) {
  // Platform, not layout: only these embedders answer the call, and the
  // rest throw for want of it.
  if (defaultTargetPlatform != TargetPlatform.android &&
      defaultTargetPlatform != TargetPlatform.iOS) {
    return;
  }
  SystemChrome.setEnabledSystemUIMode(
    on ? SystemUiMode.immersiveSticky : SystemUiMode.manual,
    overlays: on ? null : SystemUiOverlay.values,
  );
}

/// Calls [left] when the system leaves full screen by itself. Never, here:
/// a phone's bars come back over the app for a swipe and go again.
void onSystemFullScreenLeft(VoidCallback left) {}
