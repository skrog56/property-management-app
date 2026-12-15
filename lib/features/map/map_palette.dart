import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'farm_map.dart';
import 'map_tiles.dart';

/// What is chosen is amber, which nothing else on the map is: the shape being
/// drawn and its frame are the tertiary colour, a fault the error colour and
/// the device's place blue. Deeper over streets, where a pale one is lost
/// among the roads.
const chosenOverImagery = Color(0xFFFFC107);
const chosenOverStreets = Color(0xFFB07800);

/// The shapes' colours, light over imagery and dark over streets, from the
/// scheme's fixed colours, which stay the same in a dark theme as the
/// background does.
class MapPalette {
  MapPalette(ThemeData theme, MapBase base)
    : background = base.isDark
          // Until the imagery arrives, or without a connection, light shapes
          // need something dark behind them.
          ? const Color(0xFF2E322C)
          : theme.colorScheme.surfaceContainerHighest,
      line = base.isDark
          ? theme.colorScheme.primaryFixed
          : theme.colorScheme.onPrimaryFixedVariant,
      chosenLine = base.isDark ? chosenOverImagery : chosenOverStreets,
      guideLine = base.isDark
          ? Colors.white.withValues(alpha: 0.55)
          : Colors.black.withValues(alpha: 0.45),
      fill = theme.colorScheme.primaryFixed,
      litLine = base.isDark ? Colors.white : Colors.black,
      scaleStyle = theme.textTheme.labelMedium!.copyWith(
        color: base.isDark ? Colors.white : Colors.black,
        shadows: [
          Shadow(
            color: base.isDark ? Colors.black : Colors.white,
            blurRadius: 3,
          ),
        ],
      ),
      // The layer paints its labels itself, so nothing is inherited.
      labelStyle = theme.textTheme.labelLarge!.copyWith(
        color: base.isDark ? Colors.white : theme.colorScheme.onPrimaryFixed,
        height: 1.2,
        shadows: [
          Shadow(
            color: base.isDark ? Colors.black : Colors.white,
            blurRadius: 3,
          ),
        ],
      );

  final Color background;
  final Color line;
  final Color chosenLine;

  /// What a click would choose: not amber, which is only what is chosen.
  final Color litLine;

  /// Every shape beside the one being drawn, in grey, so only that one is in
  /// colour. The property a paddock is drawn within is drawn in [litLine],
  /// thicker.
  final Color guideLine;
  final Color fill;
  final TextStyle scaleStyle;
  final TextStyle labelStyle;

  /// A paddock's label while a tap would choose its property first.
  late final TextStyle faintLabelStyle = labelStyle.copyWith(
    color: labelStyle.color!.withValues(alpha: 0.45),
    shadows: [
      for (final shadow in labelStyle.shadows!)
        Shadow(
          color: shadow.color.withValues(alpha: 0.3),
          blurRadius: shadow.blurRadius,
        ),
    ],
  );

  Polygon<MapItem> property(
    List<LatLng> corners, {
    required MapItem item,
    required bool chosen,
    bool guide = false,
    bool bound = false,
  }) => Polygon(
    points: corners,
    color: guide
        ? Colors.transparent
        : chosen
        ? chosenLine.withValues(alpha: 0.12)
        : fill.withValues(alpha: 0.06),
    borderColor: guide
        ? (bound ? litLine : guideLine)
        : (chosen ? chosenLine : line),
    borderStrokeWidth: guide ? (bound ? 3 : 1.5) : (chosen ? 4 : 3),
    pattern: StrokePattern.dashed(segments: const [12, 8]),
    hitValue: item,
  );

  /// The shape a click would choose, lit over the rest, dashed as a
  /// property is.
  Polygon lit(List<LatLng> corners, {required bool property}) => Polygon(
    points: corners,
    color: litLine.withValues(alpha: 0.15),
    borderColor: litLine,
    borderStrokeWidth: 3,
    pattern: property
        ? StrokePattern.dashed(segments: const [12, 8])
        : const StrokePattern.solid(),
  );

  Polygon<MapItem> paddock(
    List<LatLng> corners, {
    required MapItem item,
    required bool chosen,
    required Color? fill,
    required String? label,
    bool faint = false,
    bool guide = false,
  }) => Polygon(
    points: corners,
    color: guide
        ? Colors.transparent
        : chosen
        ? chosenLine.withValues(alpha: 0.3)
        : fill ?? Colors.transparent,
    borderColor: guide ? guideLine : (chosen ? chosenLine : line),
    borderStrokeWidth: guide ? 1.5 : (chosen ? 4 : 2),
    label: guide ? null : label,
    labelStyle: faint ? faintLabelStyle : labelStyle,
    labelPlacementCalculator: const PolygonLabelPlacementCalculator.polylabel(),
    hitValue: item,
  );
}
