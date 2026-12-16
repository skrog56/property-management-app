import 'package:flutter/material.dart';

/// A ring while focused, for a button whose own focus highlight is too faint
/// to find, as on the controls over the map.
WidgetStateBorderSide focusRing(ColorScheme colors) =>
    WidgetStateBorderSide.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? BorderSide(color: colors.primary, width: 2)
          : BorderSide.none,
    );

/// Rings [child] while it has the focus, for a list row or a card, whose
/// own focus highlight is as faint as a button's and which no theme can
/// ring. Only the row's own focus counts, not a button's within it.
class Ringed extends StatefulWidget {
  const Ringed({super.key, this.shape = card, required this.child});

  /// A list tile's square edge.
  static const OutlinedBorder tile = RoundedRectangleBorder();

  /// A Material 3 card's edge.
  static const OutlinedBorder card = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(12)),
  );

  /// The edge the ring follows, the same as the row's own.
  final OutlinedBorder shape;

  final Widget child;

  @override
  State<Ringed> createState() => _RingedState();
}

class _RingedState extends State<Ringed> {
  // The row's own node is the one directly beneath this; a button within
  // the row is further down. The row's onFocusChange can't tell them apart.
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
    final focused = FocusManager.instance.primaryFocus?.parent == _around;
    if (focused != _focused) setState(() => _focused = focused);
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: ShapeDecoration(
      shape: widget.shape.copyWith(
        side: focusRing(
          Theme.of(context).colorScheme,
        ).resolve({if (_focused) WidgetState.focused}),
      ),
    ),
    child: Focus(focusNode: _around, child: widget.child),
  );
}
