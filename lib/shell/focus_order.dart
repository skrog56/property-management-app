import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Tab and Shift-Tab, each followed by the stop they reach scrolled into
/// view whichever side of the view it is on. Flutter's own scrolling goes
/// only the way Tab is going, so a stop it wraps round to from the bars, at
/// the top of a page scrolled down, would stay out of sight.
class RevealingTraversal extends StatelessWidget {
  const RevealingTraversal({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Actions(
    actions: {
      NextFocusIntent: _RevealingNext(),
      PreviousFocusIntent: _RevealingPrevious(),
    },
    child: child,
  );
}

class _RevealingNext extends NextFocusAction {
  @override
  bool invoke(NextFocusIntent intent) {
    final moved = super.invoke(intent);
    revealFocus();
    return moved;
  }
}

class _RevealingPrevious extends PreviousFocusAction {
  @override
  bool invoke(PreviousFocusIntent intent) {
    final moved = super.invoke(intent);
    revealFocus();
    return moved;
  }
}

/// Scrolls what has just been given the focus into view, whichever side of
/// the view it is on.
// The focus manager applies the move in a microtask of its own, queued
// before this one.
void revealFocus() => scheduleMicrotask(() {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null || !context.mounted) return;
  for (final policy in [
    ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
  ]) {
    Scrollable.ensureVisible(context, alignmentPolicy: policy);
  }
});

/// The app's actions: Flutter's, but Up and Down move through a menu, a
/// dropdown's list or a sheet in the browser too. There Flutter has them
/// scroll, as a web page's arrows do, so none answered them.
Map<Type, Action<Intent>> get appActions => {
  ...WidgetsApp.defaultActions,
  ScrollIntent: _MenuArrows(),
};

class _MenuArrows extends ContextAction<ScrollIntent> {
  final _scroll = ScrollAction();

  static TraversalDirection? _step(ScrollIntent intent, BuildContext? context) {
    final route = context == null ? null : ModalRoute.of(context);
    // A dialog is a PopupRoute too, but its arrows still scroll it.
    if (route is! PopupRoute || route is RawDialogRoute) return null;
    return switch (intent.direction) {
      AxisDirection.down => TraversalDirection.down,
      AxisDirection.up => TraversalDirection.up,
      _ => null,
    };
  }

  @override
  bool isEnabled(ScrollIntent intent, [BuildContext? context]) =>
      _step(intent, context) != null || _scroll.isEnabled(intent, context);

  @override
  void invoke(ScrollIntent intent, [BuildContext? context]) {
    switch (_step(intent, context)) {
      case final step?:
        FocusManager.instance.primaryFocus?.focusInDirection(step);
      case null:
        _scroll.invoke(intent, context);
    }
  }
}

/// Where each part of the window comes when Tab goes round it: the skip
/// link, the navigation, a page's bar, the page, then a phone's bottom bar.
abstract final class FocusRegion {
  static const skip = NumericFocusOrder(0);
  static const bar = NumericFocusOrder(1);
  static const navigation = NumericFocusOrder(2);
  static const page = NumericFocusOrder(3);
  static const bottomBar = NumericFocusOrder(4);
}

/// The first stop within [node], as built, leaving out a page not shown: a
/// covered route, or a destination's branch kept while another is open.
FocusNode? firstStopIn(FocusNode node) {
  bool shown(FocusNode stop) => switch (stop.context) {
    final context? => TickerMode.getValuesNotifier(context).value.enabled,
    null => false,
  };
  final stops = [
    for (final stop in node.traversalDescendants)
      if (stop is! FocusScopeNode && shown(stop)) stop,
  ];
  return TreeOrderTraversalPolicy().sortDescendants(stops, node).firstOrNull;
}

/// Orders a page's controls as they are built, a section, a column or a
/// pane at a time, rather than by where they sit on screen.
class TreeOrderTraversalPolicy extends FocusTraversalPolicy
    with DirectionalFocusTraversalPolicyMixin {
  TreeOrderTraversalPolicy({super.requestFocusCallback});

  @override
  Iterable<FocusNode> sortDescendants(
    Iterable<FocusNode> descendants,
    FocusNode currentNode,
  ) {
    final paths = <FocusNode, List<Element>>{};
    List<Element> pathOf(FocusNode node) => paths.putIfAbsent(node, () {
      final element = node.context as Element?;
      if (element == null) return const [];
      final path = <Element>[element];
      element.visitAncestorElements((ancestor) {
        path.add(ancestor);
        return true;
      });
      return path.reversed.toList();
    });

    final sorted = descendants.toList();
    mergeSort(
      sorted,
      compare: (a, b) {
        final pa = pathOf(a);
        final pb = pathOf(b);
        if (pa.isEmpty || pb.isEmpty) return pa.isEmpty ? 1 : -1;
        var i = 0;
        while (i < pa.length && i < pb.length && pa[i] == pb[i]) {
          i++;
        }
        // One holds the other: the outer comes first.
        if (i == pa.length || i == pb.length) return pa.length - pb.length;
        var order = 0;
        pa[i - 1].visitChildElements((child) {
          if (order != 0) return;
          if (child == pa[i]) order = -1;
          if (child == pb[i]) order = 1;
        });
        return order;
      },
    );
    return sorted;
  }
}
