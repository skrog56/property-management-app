import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../data/app_settings.dart';
import '../../data/boundary.dart';
import '../../data/boundary_fit.dart';
import '../../shell/focus_ring.dart';
import '../../shell/form_dialog.dart';
import 'boundary_draft.dart';
import 'map_tiles.dart';

/// The layers that show [draft] on the map and move its corners: its shape,
/// a handle on each corner, and between each two a smaller one that drags a
/// new corner out of the edge, light over imagery and dark over streets.
/// Not [closed], it is a line from the first corner to the last, as a
/// distance is measured. Closed, its area in [unit] sits inside it.
List<Widget> draftLayers(
  BoundaryDraft draft,
  ColorScheme colors,
  MapBase base, {
  bool closed = true,
  AreaUnit unit = AreaUnit.hectares,
}) {
  final corners = draft.corners;
  final line = closed && draft.fault == RingFault.edgesCross
      ? colors.error
      : base.isDark
      ? colors.tertiaryFixed
      : colors.onTertiaryFixedVariant;
  final edges = !closed || corners.length < 3
      ? corners.length - 1
      : corners.length;

  return [
    if (!closed && corners.length >= 2)
      PolylineLayer(
        polylines: [Polyline(points: corners, color: line, strokeWidth: 3)],
      )
    else if (corners.length >= 3)
      PolygonLayer(
        polygons: [
          Polygon(
            points: corners,
            color: colors.tertiaryFixed.withValues(
              alpha: base.isDark ? 0.3 : 0.5,
            ),
            borderColor: line,
            borderStrokeWidth: 3,
          ),
          for (final part in draft.strays.parts)
            Polygon(
              points: part,
              color: colors.error.withValues(alpha: 0.45),
              borderColor: colors.error,
              borderStrokeWidth: 2,
            ),
        ],
      )
    else if (corners.length == 2)
      PolylineLayer(
        polylines: [Polyline(points: corners, color: line, strokeWidth: 3)],
      ),
    ...?_areaLabel(draft, unit, base, closed: closed),
    MarkerLayer(
      markers: [
        for (var i = 0; i < edges; i++)
          Marker(
            key: ValueKey('length $i'),
            point: _between(corners[i], corners[(i + 1) % corners.length]),
            width: 120,
            height: 40,
            // Below the dot that splits the edge.
            alignment: Alignment.bottomCenter,
            child: _EdgeLength(
              from: corners[i],
              to: corners[(i + 1) % corners.length],
              dark: base.isDark,
            ),
          ),
      ],
    ),
    MarkerLayer(
      markers: [
        for (var i = 0; i < edges; i++)
          Marker(
            key: ValueKey('edge $i'),
            point: _between(corners[i], corners[(i + 1) % corners.length]),
            width: kMinInteractiveDimension,
            height: kMinInteractiveDimension,
            child: _Handle(
              draft: draft,
              index: i,
              splitsEdge: true,
              label: 'Drag to add a corner',
            ),
          ),
        for (final (i, corner) in corners.indexed)
          Marker(
            key: ValueKey('corner $i'),
            point: corner,
            width: kMinInteractiveDimension,
            height: kMinInteractiveDimension,
            child: _Handle(
              draft: draft,
              index: i,
              splitsEdge: false,
              label: 'Corner ${i + 1}',
            ),
          ),
      ],
    ),
  ];
}

/// Where the area reads: at the point deepest inside the shape, so a
/// paddock bent round a creek still holds it. Not for edges that cross,
/// which have no area to speak of.
List<Widget>? _areaLabel(
  BoundaryDraft draft,
  AreaUnit unit,
  MapBase base, {
  required bool closed,
}) {
  final corners = draft.corners;
  if (!closed || corners.length < 3 || draft.fault != null) return null;
  return [
    MarkerLayer(
      markers: [
        Marker(
          point: const PolygonLabelPlacementCalculator.polylabel()(
            Polygon(points: corners),
          ),
          width: 200,
          height: 40,
          child: _AreaLabel(
            corners: corners,
            text: unit.format(draft.hectares),
            dark: base.isDark,
          ),
        ),
      ],
    ),
  ];
}

/// The area so far, in a pill like the edges' lengths, once the shape is
/// big enough on the screen to hold it.
class _AreaLabel extends StatelessWidget {
  const _AreaLabel({
    required this.corners,
    required this.text,
    required this.dark,
  });

  final List<LatLng> corners;
  final String text;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final onScreen = [for (final c in corners) camera.latLngToScreenOffset(c)];
    final across = Rect.fromPoints(
      Offset(
        onScreen.map((o) => o.dx).reduce(math.min),
        onScreen.map((o) => o.dy).reduce(math.min),
      ),
      Offset(
        onScreen.map((o) => o.dx).reduce(math.max),
        onScreen.map((o) => o.dy).reduce(math.max),
      ),
    );
    if (across.width < 120 || across.height < 60) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    return IgnorePointer(
      child: Center(
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: (dark ? Colors.black : Colors.white).withValues(alpha: 0.75),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(
              text,
              style: theme.textTheme.titleSmall?.copyWith(
                color: dark ? Colors.white : Colors.black,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

LatLng _between(LatLng a, LatLng b) =>
    LatLng((a.latitude + b.latitude) / 2, (a.longitude + b.longitude) / 2);

/// [metres] as fencing is bought: whole metres, then kilometres.
String formatLength(double metres) => switch (metres) {
  < 1000 => '${metres.round()} m',
  < 10000 => '${(metres / 1000).toStringAsFixed(2)} km',
  _ => '${(metres / 1000).toStringAsFixed(1)} km',
};

/// [key] held with the platform's command key, as a tooltip names it. The
/// host's, in a browser too, which is the keyboard in use.
String shortcut(String key) => switch (defaultTargetPlatform) {
  TargetPlatform.macOS || TargetPlatform.iOS => '⌘$key',
  _ => 'Ctrl+$key',
};

/// An edge's length, once the edge is long enough on the screen to hold it.
class _EdgeLength extends StatelessWidget {
  const _EdgeLength({required this.from, required this.to, required this.dark});

  final LatLng from;
  final LatLng to;
  final bool dark;

  static const _shortest = 80.0;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final across =
        camera.latLngToScreenOffset(from) - camera.latLngToScreenOffset(to);
    if (across.distance < _shortest) return const SizedBox.shrink();

    final theme = Theme.of(context);
    return IgnorePointer(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: (dark ? Colors.black : Colors.white).withValues(alpha: 0.7),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Text(
              formatLength(Boundary.metresBetween(from, to)),
              style: theme.textTheme.labelMedium?.copyWith(
                color: dark ? Colors.white : Colors.black,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How near on the screen a corner of a guide draws a corner onto it, and
/// then an edge.
const _cornerReach = 18.0, _edgeReach = 14.0;

/// Where a corner put at [at] goes: onto a corner of [guides] within reach,
/// or else onto an edge, so that a paddock's fence follows its property's.
LatLng snapToGuides(List<List<LatLng>> guides, LatLng at, MapCamera camera) {
  final point = camera.latLngToScreenOffset(at);
  LatLng? nearest;
  var reach = _cornerReach;
  for (final ring in guides) {
    for (final corner in ring) {
      final distance = (camera.latLngToScreenOffset(corner) - point).distance;
      if (distance <= reach) (nearest, reach) = (corner, distance);
    }
  }
  if (nearest != null) return nearest;

  reach = _edgeReach;
  for (final ring in guides) {
    for (var i = 0; i < ring.length; i++) {
      final from = ring[i], to = ring[(i + 1) % ring.length];
      final a = camera.latLngToScreenOffset(from);
      final along = camera.latLngToScreenOffset(to) - a;
      final length = along.distanceSquared;
      if (length == 0) continue;
      final t =
          (((point - a).dx * along.dx + (point - a).dy * along.dy) / length)
              .clamp(0.0, 1.0);
      final distance = (a + along * t - point).distance;
      if (distance > reach) continue;
      // Along the edge as the boundary has it, straight in degrees, so the
      // corner sits on it exactly.
      nearest = LatLng(
        from.latitude + (to.latitude - from.latitude) * t,
        from.longitude + (to.longitude - from.longitude) * t,
      );
      reach = distance;
    }
  }
  return nearest ?? at;
}

/// Where the keys put a corner: the middle of what is seen of the map, the
/// [inset] at its foot being under a sheet.
LatLng aimOf(MapCamera camera, {double inset = 0}) =>
    camera.screenOffsetToLatLng(aimPointOf(camera, inset: inset));

/// Where on the map's screen [aimOf] is.
Offset aimPointOf(MapCamera camera, {double inset = 0}) =>
    Offset(camera.size.width / 2, (camera.size.height - inset) / 2);

/// A crosshair where the keys put a corner in [draft], a ring where it would
/// snap to, and dashed, the edges it would make. Not [closed], only the one
/// from the chosen corner. With no [draft], the crosshair alone, where the
/// keys choose what is under it.
class AimLayer extends StatelessWidget {
  const AimLayer({
    super.key,
    this.draft,
    required this.colors,
    required this.base,
    this.closed = true,
    this.inset = 0,
  });

  final BoundaryDraft? draft;
  final ColorScheme colors;
  final MapBase base;
  final bool closed;
  final double inset;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final aim = aimOf(camera, inset: inset);
    final draft = this.draft;
    final target = draft == null
        ? aim
        : snapToGuides(draft.guides, aim, camera);
    final corners = draft?.corners ?? const <LatLng>[];
    final from = draft?.selected ?? corners.length - 1;
    final line = base.isDark
        ? colors.tertiaryFixed
        : colors.onTertiaryFixedVariant;
    final onScreen = camera.latLngToScreenOffset(aim);
    final snapped = camera.latLngToScreenOffset(target);

    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (corners.isNotEmpty)
            PolylineLayer(
              polylines: [
                Polyline(
                  points: [
                    corners[from],
                    target,
                    if (closed && corners.length >= 2)
                      corners[(from + 1) % corners.length],
                  ],
                  color: line,
                  strokeWidth: 2,
                  pattern: StrokePattern.dashed(segments: const [8, 6]),
                ),
              ],
            ),
          if ((snapped - onScreen).distance >= 1)
            Positioned(
              left: snapped.dx - 9,
              top: snapped.dy - 9,
              width: 18,
              height: 18,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: line, width: 3),
                ),
              ),
            ),
          Positioned(
            left: onScreen.dx - 16,
            top: onScreen.dy - 16,
            width: 32,
            height: 32,
            child: const CustomPaint(painter: _Crosshair()),
          ),
        ],
      ),
    );
  }
}

/// Dark under light, to read over imagery and streets alike, open in the
/// middle so what it is on shows.
class _Crosshair extends CustomPainter {
  const _Crosshair();

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.center(Offset.zero);
    final reach = size.shortestSide / 2;
    const gap = 4.0;
    for (final (color, width) in [(Colors.black54, 4.0), (Colors.white, 2.0)]) {
      final paint = Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round;
      for (final towards in const [
        Offset(1, 0),
        Offset(-1, 0),
        Offset(0, 1),
        Offset(0, -1),
      ]) {
        canvas.drawLine(
          middle + towards * gap,
          middle + towards * reach,
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Crosshair oldDelegate) => false;
}

/// A corner, or the middle of an edge, which a tap chooses or splits and a
/// drag moves.
class _Handle extends StatefulWidget {
  const _Handle({
    required this.draft,
    required this.index,
    required this.splitsEdge,
    required this.label,
  });

  final BoundaryDraft draft;
  final int index;

  /// Sits mid-edge, after corner [index], and adds a corner there.
  final bool splitsEdge;
  final String label;

  @override
  State<_Handle> createState() => _HandleState();
}

class _HandleState extends State<_Handle> {
  /// Where the drag began, on the screen and on the map's.
  ({Offset pointer, Offset handle, MapCamera camera})? _start;

  /// The corner being dragged, once the pointer has moved.
  int? _dragging;

  BoundaryDraft get _draft => widget.draft;

  void _down(PointerDownEvent event) {
    final camera = MapCamera.of(context);
    final corners = _draft.corners;
    final at = widget.splitsEdge
        ? _between(
            corners[widget.index],
            corners[(widget.index + 1) % corners.length],
          )
        : corners[widget.index];
    _start = (
      pointer: event.position,
      handle: camera.latLngToScreenOffset(at),
      camera: camera,
    );
    _dragging = null;
  }

  void _move(PointerMoveEvent event) {
    final start = _start;
    if (start == null) return;
    final shift = event.position - start.pointer;
    if (_dragging == null) {
      if (shift.distance < 2) return;
      if (widget.splitsEdge) {
        _draft.insertAfter(widget.index, _at(start, shift));
        _dragging = widget.index + 1;
        return;
      }
      _draft.startMove(widget.index);
      _dragging = widget.index;
    }
    _draft.move(_dragging!, _at(start, shift));
  }

  LatLng _at(
    ({Offset pointer, Offset handle, MapCamera camera}) start,
    Offset shift,
  ) => snapToGuides(
    _draft.guides,
    start.camera.screenOffsetToLatLng(start.handle + shift),
    start.camera,
  );

  void _up(PointerUpEvent event) {
    final start = _start;
    if (start != null && _dragging == null) {
      if (widget.splitsEdge) {
        _draft.insertAfter(widget.index, _at(start, Offset.zero));
      } else {
        _draft.select(widget.index);
      }
    }
    _start = null;
    _dragging = null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final chosen = !widget.splitsEdge && _draft.selected == widget.index;
    final size = widget.splitsEdge ? 12.0 : (chosen ? 22.0 : 16.0);

    return Semantics(
      // Its own, or it is merged into the map's while the map has the focus.
      container: true,
      label: widget.label,
      button: true,
      // Claims the pointer at once, so the map neither pans under a drag nor
      // adds a corner for a tap.
      child: RawGestureDetector(
        gestures: {
          EagerGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                EagerGestureRecognizer.new,
                (_) {},
              ),
        },
        child: Listener(
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: (_) => _start = null,
          child: MouseRegion(
            cursor: SystemMouseCursors.move,
            child: Center(
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: chosen
                      ? colors.tertiary
                      : Colors.white.withValues(
                          alpha: widget.splitsEdge ? 0.7 : 1,
                        ),
                  border: Border.all(
                    color: colors.onTertiaryFixedVariant,
                    width: 2,
                  ),
                  boxShadow: const [
                    BoxShadow(color: Colors.black38, blurRadius: 3),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What stops [draft] being saved, said as the save button's blocker is.
String? draftBlocker(BoundaryDraft draft) => switch (draft.fault) {
  RingFault.tooFewCorners => 'Add at least three corners',
  RingFault.edgesCross => 'Two of its edges cross',
  null => null,
};

/// The names of the [others] that [boundary] overlaps.
List<String> overlapped(
  Boundary boundary,
  List<(String name, Boundary shape)> others,
) => [
  for (final (name, shape) in others)
    if (boundary.partsInside(shape).isNotEmpty) name,
];

/// "A", "A and B", "A, B and C".
String listed(List<String> names) => switch (names) {
  [] => '',
  [final only] => only,
  [...final rest, final last] => '${rest.join(', ')} and $last',
};

/// What lies where it shouldn't as [draft] stands, a line each: a paddock
/// outside [within], its property, or over its [neighbours], or the
/// paddocks of [held] outside a property. Names are in the order of the
/// draft's own lists.
String? strayNote(
  BoundaryDraft draft, {
  String? within,
  List<String> held = const [],
  List<String> neighbours = const [],
}) {
  final strays = draft.strays;
  if (strays.isEmpty) return null;
  return [
    if (strays.outside.isNotEmpty)
      'Part of it is outside ${within ?? 'its property'}',
    if (strays.held.isNotEmpty)
      'It leaves out part of ${listed([for (final i in strays.held) held[i]])}',
    if (strays.overlapped.isNotEmpty)
      'It overlaps '
          '${listed([for (final i in strays.overlapped) neighbours[i]])}',
  ].join('\n');
}

/// Asks to fit what is drawn to the rules: widen a property to take in what
/// lies outside it, or trim a paddock off its neighbours. Or to go back and
/// draw it again. Pops true to fit.
class WidenDialog extends StatelessWidget {
  const WidenDialog({
    super.key,
    required this.title,
    required this.message,
    required this.widenLabel,
    this.cannot,
    this.backLabel = 'Keep drawing',
  });

  final String title;
  final String message;
  final String widenLabel;
  final String backLabel;

  /// Why it can't be widened, when it can't.
  final String? cannot;

  @override
  Widget build(BuildContext context) => FormDialog(
    title: title,
    dismissLabel: backLabel,
    actionLabel: widenLabel,
    onAction: () => Navigator.of(context).pop(true),
    blocker: cannot,
    children: [Text(message)],
  );
}

/// Across the top of the map while [draft] is drawn, in the colour that
/// frames the map, so drawing can't be taken for browsing. It holds what
/// ends drawing: Cancel, and Save with whatever stops it.
class DrawBanner extends StatelessWidget {
  const DrawBanner({
    super.key,
    required this.draft,
    required this.title,
    required this.onCancel,
    required this.onSave,
  });

  final BoundaryDraft draft;

  /// What is drawn, as "Drawing North Flat".
  final String title;
  final VoidCallback onCancel;

  /// Null while saving.
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) {
        final blocker = draftBlocker(draft);
        return Material(
          color: colors.tertiary,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 8),
            child: Row(
              children: [
                Icon(Icons.draw_outlined, color: colors.onTertiary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: colors.onTertiary,
                        ),
                      ),
                      if (blocker != null)
                        Text(
                          blocker,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onTertiary.withValues(alpha: 0.85),
                          ),
                        ),
                    ],
                  ),
                ),
                Tooltip(
                  message: 'Esc',
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: colors.onTertiary,
                    ),
                    onPressed: onCancel,
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 4),
                Tooltip(
                  message: 'Enter',
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.onTertiary,
                      foregroundColor: colors.tertiary,
                      disabledBackgroundColor: colors.onTertiary.withValues(
                        alpha: 0.24,
                      ),
                      disabledForegroundColor: colors.onTertiary.withValues(
                        alpha: 0.7,
                      ),
                    ),
                    onPressed: blocker == null ? onSave : null,
                    child: const Text('Save'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The tools for drawing [draft], with its area as it stands, beside the map
/// or under it. Cancel and Save are on the [DrawBanner].
class DrawPanel extends StatelessWidget {
  const DrawPanel({
    super.key,
    required this.draft,
    required this.title,
    required this.unit,
    this.hectaresNow,
    this.within,
    this.held = const [],
    this.neighbours = const [],
    this.keyboard,
  });

  final BoundaryDraft draft;

  /// Whether the keyboard is in use, and its keys are said.
  final ValueListenable<bool>? keyboard;

  /// The property a paddock being drawn lies within, by name, a property's
  /// paddocks, in the order of [BoundaryDraft.holds], and a paddock's
  /// neighbours, in the order of [BoundaryDraft.neighbours].
  final String? within;
  final List<String> held;
  final List<String> neighbours;

  /// What is drawn, as "Boundary of North Flat".
  final String title;
  final AreaUnit unit;

  /// A paddock's area as it stands, which saving replaces. A property has
  /// none of its own.
  final double? hectaresNow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return ListenableBuilder(
      listenable: Listenable.merge([draft, keyboard]),
      builder: (context, _) {
        final area = unit.format(draft.hectares);
        final stray = strayNote(
          draft,
          within: within,
          held: held,
          neighbours: neighbours,
        );

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Tap the map to add a corner after the chosen one. Drag a '
              'corner to move it, or the dot between two to add one.',
              style: muted,
            ),
            if (keyboard?.value ?? false) ...[
              const SizedBox(height: 4),
              Text(
                'From the keyboard, the arrows move the map under the '
                'crosshair, by a little with Shift, and + and − zoom. Space '
                'adds a corner there, [ and ] choose the corner before or '
                'after, and M moves the chosen one to the crosshair.',
                style: muted,
              ),
            ],
            if (draft.corners.length >= 3) ...[
              const SizedBox(height: 12),
              Text(switch (hectaresNow) {
                final now?
                    when draft.fault == null && unit.format(now) != area =>
                  'Saving sets its area to $area (now ${unit.format(now)})',
                _ => 'Area $area',
              }, style: theme.textTheme.titleMedium),
            ],
            if (draft.corners.length >= 3)
              Text('Perimeter ${formatLength(draft.perimeter)}', style: muted),
            if (stray != null) ...[
              const SizedBox(height: 4),
              Text(
                stray,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 4,
              children: [
                Tooltip(
                  message: shortcut('Z'),
                  child: TextButton.icon(
                    onPressed: draft.canUndo ? draft.undo : null,
                    icon: const Icon(Icons.undo),
                    label: const Text('Undo'),
                  ),
                ),
                Tooltip(
                  message: 'Delete',
                  child: TextButton.icon(
                    onPressed: draft.selected == null
                        ? null
                        : draft.removeSelected,
                    icon: const Icon(Icons.remove_circle_outline),
                    label: const Text('Delete corner'),
                  ),
                ),
                TextButton.icon(
                  onPressed: draft.corners.isEmpty ? null : draft.clear,
                  icon: const Icon(Icons.clear_all),
                  label: const Text('Clear'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// What is measured, its distance or the area it closes, with the ways to
/// change and end it. Over the map, where Find a place sits otherwise.
class MeasurePanel extends StatelessWidget {
  const MeasurePanel({
    super.key,
    required this.draft,
    required this.area,
    required this.unit,
    required this.onArea,
    required this.onDone,
    this.keyboard = false,
  });

  final BoundaryDraft draft;

  /// Whether the keyboard is in use, and Space is said rather than a tap.
  final bool keyboard;

  /// Closing the points into a shape, rather than a line through them.
  final bool area;
  final AreaUnit unit;
  final ValueChanged<bool> onArea;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final corners = draft.corners;
    final reading = switch ((area, corners.length)) {
      (_, 0) when keyboard => 'Press Space to measure',
      (_, 0) => 'Tap the map to measure',
      (false, 1) when keyboard => 'Move, then press Space',
      (false, 1) => 'Tap another point',
      (false, _) => formatLength(Boundary.lengthOf(corners)),
      (true, < 3) when keyboard => 'Press Space at three points',
      (true, < 3) => 'Tap at least three points',
      (true, _) when draft.fault == RingFault.edgesCross =>
        'Two of its edges cross',
      (true, _) =>
        '${unit.format(draft.hectares)} · '
            'perimeter ${formatLength(draft.perimeter)}',
    };

    return Material(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: false,
                  label: Ringed(
                    fromAbove: true,
                    shape: Ringed.link,
                    child: Text('Distance'),
                  ),
                ),
                ButtonSegment(
                  value: true,
                  label: Ringed(
                    fromAbove: true,
                    shape: Ringed.link,
                    child: Text('Area'),
                  ),
                ),
              ],
              selected: {area},
              onSelectionChanged: (chosen) => onArea(chosen.single),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(reading, style: theme.textTheme.titleMedium),
              ),
            ),
            Wrap(
              children: [
                Tooltip(
                  message: shortcut('Z'),
                  child: TextButton.icon(
                    onPressed: draft.canUndo ? draft.undo : null,
                    icon: const Icon(Icons.undo),
                    label: const Text('Undo'),
                  ),
                ),
                TextButton.icon(
                  onPressed: corners.isEmpty ? null : draft.clear,
                  icon: const Icon(Icons.clear_all),
                  label: const Text('Clear'),
                ),
                Tooltip(
                  message: 'Esc',
                  child: TextButton(
                    onPressed: onDone,
                    child: const Text('Done'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
