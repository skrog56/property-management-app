import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// A ring while focused, for a button whose own focus highlight is too faint
/// to find, as on the controls over the map.
WidgetStateBorderSide focusRing(ColorScheme colors) =>
    WidgetStateBorderSide.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? BorderSide(color: colors.primary, width: 2)
          : BorderSide.none,
    );

/// Rings [child] while it has the focus, for a list row, a card or a link,
/// whose own focus highlight is as faint as a button's and which no theme
/// can ring. Only the row's own focus counts, not a button's within it.
class Ringed extends StatelessWidget {
  const Ringed({
    super.key,
    this.shape = card,
    this.halo = false,
    this.fromAbove = false,
    required this.child,
  });

  /// A list tile's square edge.
  static const OutlinedBorder tile = RoundedRectangleBorder();

  /// A Material 3 card's edge.
  static const OutlinedBorder card = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(12)),
  );

  /// Around a link in a line of text, outside it, clear of its letters.
  static const OutlinedBorder link = RoundedRectangleBorder(
    side: BorderSide(strokeAlign: BorderSide.strokeAlignOutside),
    borderRadius: BorderRadius.all(Radius.circular(4)),
  );

  /// The edge the ring follows, the same as the row's own.
  final OutlinedBorder shape;

  /// Whether a band of the surface's colour runs inside the ring, for
  /// what is drawn over a picture, such as the map, that the ring alone
  /// may not stand out from.
  final bool halo;

  /// Whether [child] is inside what takes the focus rather than around it,
  /// as a tab is inside the ink a [TabBar] gives it, or a segment's label in
  /// its segment. The ring is drawn at the edge of what has the focus, in
  /// a [SegmentedButton] just inside its outline, rather than around
  /// [child].
  final bool fromAbove;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (fromAbove) {
      return OwnFocus(
        fromAbove: true,
        builder: (context, focused) => _EdgeRing(
          node: focused
              ? Focus.maybeOf(context, createDependency: false)
              : null,
          side: focusRing(colors).resolve({WidgetState.focused})!,
          shape: shape,
          bar: context
              .findAncestorStateOfType<State<SegmentedButton<Object?>>>()
              ?.context,
          // As SegmentedButton sizes its outline, which a tap target
          // taller than it is centred around.
          barHeight: 40 + theme.visualDensity.baseSizeAdjustment.dy,
          child: child,
        ),
      );
    }
    Decoration edge(BorderSide side) => ShapeDecoration(
      shape: shape.copyWith(
        side: side.copyWith(strokeAlign: shape.side.strokeAlign),
      ),
    );
    return OwnFocus(
      fromAbove: fromAbove,
      builder: (context, focused) => DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: edge(
          focusRing(colors).resolve({if (focused) WidgetState.focused})!,
        ),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: focused && halo
              ? edge(BorderSide(color: colors.surface, width: 4))
              : const BoxDecoration(),
          child: child,
        ),
      ),
    );
  }
}

/// Builds with whether the focus is the built row's own: the first node
/// beneath, not a button within the row, which a row's `onFocusChange`
/// can't tell apart. Or, [fromAbove], the node it is built within.
class OwnFocus extends StatefulWidget {
  const OwnFocus({super.key, this.fromAbove = false, required this.builder});

  final bool fromAbove;

  final Widget Function(BuildContext context, bool focused) builder;

  @override
  State<OwnFocus> createState() => _OwnFocusState();
}

class _OwnFocusState extends State<OwnFocus> {
  final _around = FocusNode(canRequestFocus: false, skipTraversal: true);
  var _focused = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_check);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_check);
    _around.dispose();
    super.dispose();
  }

  void _check() {
    final primary = FocusManager.instance.primaryFocus;
    final focused = widget.fromAbove
        ? primary != null &&
              primary == Focus.maybeOf(context, createDependency: false)
        : primary?.parent == _around;
    if (focused != _focused) setState(() => _focused = focused);
  }

  @override
  Widget build(BuildContext context) =>
      Focus(focusNode: _around, child: widget.builder(context, _focused));
}

/// Rings [node]'s rect, the edge of what [child] is inside, or within [bar]
/// the part of its outline that rect takes.
class _EdgeRing extends SingleChildRenderObjectWidget {
  const _EdgeRing({
    required this.node,
    required this.side,
    required this.shape,
    required this.bar,
    required this.barHeight,
    super.child,
  });

  final FocusNode? node;
  final BorderSide side;
  final OutlinedBorder shape;
  final BuildContext? bar;
  final double barHeight;

  @override
  _RenderEdgeRing createRenderObject(BuildContext context) =>
      _RenderEdgeRing(this);

  @override
  void updateRenderObject(BuildContext context, _RenderEdgeRing renderObject) {
    renderObject
      ..ring = this
      ..markNeedsPaint();
  }
}

class _RenderEdgeRing extends RenderProxyBox {
  _RenderEdgeRing(this.ring);

  _EdgeRing ring;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    final node = ring.node;
    if (node == null || node.context == null) return;
    Rect local(Rect global) => Rect.fromPoints(
      globalToLocal(global.topLeft),
      globalToLocal(global.bottomRight),
    ).shift(offset);
    final cell = local(node.rect);
    final canvas = context.canvas;

    final barBox = ring.bar?.findRenderObject();
    if (barBox is! RenderBox || !barBox.hasSize) {
      ring.shape.copyWith(side: ring.side).paint(canvas, cell);
      return;
    }
    final whole = local(barBox.localToGlobal(Offset.zero) & barBox.size);
    final outline = Rect.fromCenter(
      center: whole.center,
      width: whole.width,
      height: math.min(whole.height, ring.barHeight),
    );
    // The segments are clipped inside the 1 px outline, and the ring's
    // stroke is centred on its path, so the path runs 2 px in from the
    // outline and 1.5 px clear of each divider.
    final inset = 1 + ring.side.width / 2;
    canvas.drawPath(
      Path.combine(
        PathOperation.intersect,
        const StadiumBorder().getOuterPath(outline.deflate(inset)),
        Path()..addRect(
          Rect.fromLTRB(
            cell.left + inset - 0.5,
            outline.top,
            cell.right - inset + 0.5,
            outline.bottom,
          ),
        ),
      ),
      ring.side.toPaint(),
    );
  }
}
