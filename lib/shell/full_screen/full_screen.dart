import 'package:flutter/widgets.dart';

import 'system.dart';

/// Whether the page shown has the whole screen: the shell's navigation put
/// away, and the browser's or phone's bars where they can be. A page offers
/// it, and the shell honours it only while that page is shown.
class FullScreen extends ChangeNotifier {
  FullScreen() {
    onSystemFullScreenLeft(() => _set(false, system: false));
  }

  bool _on = false;
  bool get on => _on;
  set on(bool value) => _set(value, system: true);

  void _set(bool value, {required bool system}) {
    if (value == _on) return;
    _on = value;
    if (system) showSystemFullScreen(value);
    notifyListeners();
  }
}

class FullScreenScope extends InheritedNotifier<FullScreen> {
  const FullScreenScope({
    super.key,
    required FullScreen super.notifier,
    required super.child,
  });

  /// Null outside the shell, where nothing can be put away.
  static FullScreen? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FullScreenScope>()?.notifier;
}
