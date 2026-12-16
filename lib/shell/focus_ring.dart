import 'package:flutter/material.dart';

/// A ring while focused, for a button whose own focus highlight is too faint
/// to find, as on the controls over the map.
WidgetStateBorderSide focusRing(ColorScheme colors) =>
    WidgetStateBorderSide.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? BorderSide(color: colors.primary, width: 2)
          : BorderSide.none,
    );
