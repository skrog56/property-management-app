import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../data/app_settings.dart';
import '../../data/boundary.dart';
import 'boundary_draft.dart';
import 'map_tiles.dart';

/// The layers that show [draft] on the map and move its corners: its shape,
/// a handle on each corner, and between each two a smaller one that drags a
/// new corner out of the edge, light over imagery and dark over streets.
List<Widget> draftLayers(
  BoundaryDraft draft,
  ColorScheme colors,
  MapBase base,
) {
  final corners = draft.corners;
  final line = draft.fault == RingFault.edgesCross
      ? colors.error
      : base.isDark
      ? colors.tertiaryFixed
      : colors.onTertiaryFixedVariant;
  final edges = corners.length < 3 ? corners.length - 1 : corners.length;

  return [
    if (corners.length >= 3)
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
        ],
      )
    else if (corners.length == 2)
      PolylineLayer(
        polylines: [Polyline(points: corners, color: line, strokeWidth: 3)],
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

LatLng _between(LatLng a, LatLng b) =>
    LatLng((a.latitude + b.latitude) / 2, (a.longitude + b.longitude) / 2);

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
  ) => start.camera.screenOffsetToLatLng(start.handle + shift);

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

/// The tools for drawing [draft], with its area as it stands, beside the map
/// or under it.
class DrawPanel extends StatelessWidget {
  const DrawPanel({
    super.key,
    required this.draft,
    required this.name,
    required this.unit,
    required this.onCancel,
    required this.onSave,
    this.hectaresNow,
  });

  final BoundaryDraft draft;

  /// Whose boundary it is.
  final String name;
  final AreaUnit unit;

  /// A paddock's area as it stands, which saving replaces. A property has
  /// none of its own.
  final double? hectaresNow;
  final VoidCallback onCancel;

  /// Null while saving.
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) {
        final blocker = draftBlocker(draft);
        final area = unit.format(draft.hectares);

        // Only what is above the buttons scrolls, so Save stays in reach in a
        // short card under a phone's map.
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                children: [
                  Text('Boundary of $name', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(
                    'Tap the map to add a corner after the chosen one. Drag a '
                    'corner to move it, or the dot between two to add one.',
                    style: muted,
                  ),
                  if (draft.corners.length >= 3) ...[
                    const SizedBox(height: 12),
                    Text(switch (hectaresNow) {
                      final now?
                          when blocker == null && unit.format(now) != area =>
                        'Saving sets its area to $area '
                            '(now ${unit.format(now)})',
                      _ => 'Area $area',
                    }, style: theme.textTheme.titleMedium),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 4,
                    children: [
                      TextButton.icon(
                        onPressed: draft.canUndo ? draft.undo : null,
                        icon: const Icon(Icons.undo),
                        label: const Text('Undo'),
                      ),
                      TextButton.icon(
                        onPressed: draft.selected == null
                            ? null
                            : draft.removeSelected,
                        icon: const Icon(Icons.remove_circle_outline),
                        label: const Text('Delete corner'),
                      ),
                      TextButton.icon(
                        onPressed: draft.corners.isEmpty ? null : draft.clear,
                        icon: const Icon(Icons.clear_all),
                        label: const Text('Clear'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (blocker != null) ...[
                    Text(blocker, textAlign: TextAlign.end, style: muted),
                    const SizedBox(height: 12),
                  ],
                  OverflowBar(
                    alignment: MainAxisAlignment.end,
                    overflowAlignment: OverflowBarAlignment.end,
                    spacing: 8,
                    overflowSpacing: 8,
                    children: [
                      TextButton(
                        onPressed: onCancel,
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: blocker == null ? onSave : null,
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
