import 'package:flutter/material.dart';

import '../shell/focus_ring.dart';

/// Paddock green. A single seed colour generates the full Material 3 palette
/// for both brightnesses, so the pilot demonstrates that one theme definition
/// renders coherently on all six targets rather than being tuned per platform.
const Color seedColour = Color(0xFF4C6B2F);

ThemeData buildTheme(Brightness brightness) {
  final colors = ColorScheme.fromSeed(
    seedColor: seedColour,
    brightness: brightness,
  );
  // Material's own focus highlight on a button is a faint wash.
  final ring = ButtonStyle(side: focusRing(colors));
  return ThemeData(
    colorScheme: colors,
    // Tightens control spacing on desktop while leaving touch targets alone on
    // mobile. One of the few places where per-platform adaptation is desirable.
    visualDensity: VisualDensity.adaptivePlatformDensity,
    inputDecorationTheme: const InputDecorationThemeData(
      border: OutlineInputBorder(),
    ),
    iconButtonTheme: IconButtonThemeData(style: ring),
    textButtonTheme: TextButtonThemeData(style: ring),
    filledButtonTheme: FilledButtonThemeData(style: ring),
    elevatedButtonTheme: ElevatedButtonThemeData(style: ring),
    // Material's outline, its focused one as wide as the ring.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        side: WidgetStateBorderSide.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? BorderSide(color: colors.onSurface.withValues(alpha: 0.12))
              : states.contains(WidgetState.focused)
              ? BorderSide(color: colors.primary, width: 2)
              : BorderSide(color: colors.outline),
        ),
      ),
    ),
    // Centred on the edge, reaching in the 1 px a chip's own outline does,
    // which its size allows for. Left null otherwise, for each kind of
    // chip's own outline.
    chipTheme: ChipThemeData(
      side: WidgetStateBorderSide.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? BorderSide(
                color: colors.primary,
                width: 2,
                strokeAlign: BorderSide.strokeAlignCenter,
              )
            : null,
      ),
    ),
    // A pill when labelled, and a circle when square, ringed when focused.
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      shape: WidgetStateOutlinedBorder.resolveWith(
        (states) => StadiumBorder(side: focusRing(colors).resolve(states)!),
      ),
    ),
  );
}
