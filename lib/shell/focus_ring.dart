import 'package:flutter/material.dart';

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
  const Ringed({super.key, this.shape = card, required this.child});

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

  final Widget child;

  @override
  Widget build(BuildContext context) => OwnFocus(
    builder: (context, focused) => DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: ShapeDecoration(
        shape: shape.copyWith(
          side: focusRing(Theme.of(context).colorScheme)
              .resolve({if (focused) WidgetState.focused})!
              .copyWith(strokeAlign: shape.side.strokeAlign),
        ),
      ),
      child: child,
    ),
  );
}

/// Builds with whether the focus is the built row's own: the first node
/// beneath, not a button within the row, which a row's `onFocusChange`
/// can't tell apart.
class OwnFocus extends StatefulWidget {
  const OwnFocus({super.key, required this.builder});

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
    final focused = FocusManager.instance.primaryFocus?.parent == _around;
    if (focused != _focused) setState(() => _focused = focused);
  }

  @override
  Widget build(BuildContext context) =>
      Focus(focusNode: _around, child: widget.builder(context, _focused));
}
