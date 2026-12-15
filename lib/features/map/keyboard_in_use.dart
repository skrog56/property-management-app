import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Whether the keyboard was used last, rather than a pointer, anywhere in the
/// app. Unlike [FocusManager.highlightMode], a mouse counts as a pointer.
class KeyboardInUse extends ValueNotifier<bool> {
  KeyboardInUse() : super(false) {
    HardwareKeyboard.instance.addHandler(_key);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_pointer);
  }

  bool _key(KeyEvent event) {
    if (event is KeyDownEvent) value = true;
    return false;
  }

  void _pointer(PointerEvent event) {
    if (event is PointerDownEvent) value = false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_key);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_pointer);
    super.dispose();
  }
}
