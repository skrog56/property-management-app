import 'package:flutter/material.dart';

import 'breakpoints.dart';
import 'focus_order.dart';
import 'focus_ring.dart';

/// A navigation target in the app shell.
@immutable
class AppDestination {
  const AppDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.secondary = false,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// Behind More in the bottom bar, which has too little width for every
  /// destination's label. The rails list it with the rest.
  final bool secondary;
}

/// Scaffold that swaps its navigation affordance based on window width alone.
///
/// The same widget tree serves a phone, a tablet, a desktop window and a
/// browser tab — resize a desktop window across 600 dp and 840 dp and the
/// navigation visibly changes, which is the cheapest way to demonstrate that
/// responsiveness is real rather than asserted.
class AdaptiveScaffold extends StatelessWidget {
  const AdaptiveScaffold({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.body,
    this.appBar,
    this.title,
    this.fullScreen = false,
  });

  final List<AppDestination> destinations;

  /// Null on a page whose destination is not shown, reached by a link.
  final int? selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget body;

  /// The page's bar, beside the rail. Null for a destination whose body draws
  /// its own.
  final PreferredSizeWidget? appBar;

  /// The app's name, in a header across the rail layouts. Phones go without:
  /// the page's own bar already holds the top of a small screen.
  final String? title;

  /// Puts the navigation and header away, leaving [body] the whole window.
  /// [body] keeps its place, so the page beneath keeps its state.
  final bool fullScreen;

  @override
  Widget build(BuildContext context) {
    // Tab finishes each region before the next, in [FocusRegion]'s order.
    return RevealingTraversal(
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: LayoutBuilder(
          builder: (context, constraints) =>
              _layout(WindowSizeClass.fromWidth(constraints.maxWidth)),
        ),
      ),
    );
  }

  static Widget _region(FocusOrder order, Widget child) => FocusTraversalOrder(
    order: order,
    child: FocusTraversalGroup(child: child),
  );

  /// The page goes as it is built, its bar first wherever the bar is.
  static Widget _page(Widget child) => FocusTraversalOrder(
    order: FocusRegion.page,
    child: FocusTraversalGroup(
      policy: OrderedTraversalPolicy(secondary: TreeOrderTraversalPolicy()),
      child: child,
    ),
  );

  Widget _layout(WindowSizeClass sizeClass) {
    if (sizeClass.usesBottomBar) {
      return Scaffold(
        appBar: fullScreen ? null : appBar,
        body: _page(body),
        bottomNavigationBar: fullScreen
            ? null
            : _region(
                FocusRegion.bottomBar,
                _BottomBar(
                  destinations: destinations,
                  selectedIndex: selectedIndex,
                  onDestinationSelected: onDestinationSelected,
                ),
              ),
      );
    }

    final appTitle = title;
    return _SkipToContent(
      shown: !fullScreen,
      builder: (content) => Scaffold(
        appBar: appTitle == null || fullScreen ? null : _Header(appTitle),
        body: Row(
          children: [
            if (fullScreen)
              const SizedBox.shrink()
            else if (sizeClass.usesExtendedRail)
              _region(
                FocusRegion.navigation,
                ExtendedRail(
                  destinations: destinations,
                  selectedIndex: selectedIndex,
                  onDestinationSelected: onDestinationSelected,
                ),
              )
            else
              _region(
                FocusRegion.navigation,
                NavigationRail(
                  selectedIndex: selectedIndex,
                  onDestinationSelected: onDestinationSelected,
                  labelType: NavigationRailLabelType.all,
                  // A landscape phone is wide enough for the rail and too
                  // short to show every destination.
                  scrollable: true,
                  destinations: [
                    for (final d in destinations)
                      NavigationRailDestination(
                        icon: Icon(d.icon),
                        selectedIcon: Icon(d.selectedIcon),
                        label: Text(d.label),
                      ),
                  ],
                ),
              ),
            if (!fullScreen) const VerticalDivider(width: 1, thickness: 1),
            // The bar sits beside the rail, over the content only, matching
            // pages that draw their own. Keyed, so the rail going leaves it
            // where it is.
            Expanded(
              key: const ValueKey('page'),
              child: _page(
                appBar == null || fullScreen
                    ? Focus(
                        focusNode: content,
                        includeSemantics: false,
                        child: body,
                      )
                    : Scaffold(
                        appBar: appBar,
                        body: Focus(
                          focusNode: content,
                          includeSemantics: false,
                          child: body,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A link Tab reaches first, past the rail and the page's trail to the page
/// itself. It is out of sight until it has the focus, as a web page's is.
class _SkipToContent extends StatefulWidget {
  const _SkipToContent({required this.shown, required this.builder});

  final bool shown;

  /// Given the node to put around the page, which the link skips into.
  final Widget Function(FocusNode content) builder;

  @override
  State<_SkipToContent> createState() => _SkipToContentState();
}

class _SkipToContentState extends State<_SkipToContent> {
  final _content = FocusNode(
    debugLabel: 'Content',
    skipTraversal: true,
    canRequestFocus: false,
  );
  var _focused = false;

  @override
  void dispose() {
    _content.dispose();
    super.dispose();
  }

  void _skip() {
    final first = firstStopIn(_content);
    if (first == null) {
      FocusManager.instance.primaryFocus?.nextFocus();
      return;
    }
    first.requestFocus();
    revealFocus();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.builder(_content),
        if (widget.shown)
          Positioned(
            left: 8,
            top: 8,
            child: FocusTraversalOrder(
              order: FocusRegion.skip,
              child: Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onFocusChange: (focused) => setState(() => _focused = focused),
                child: IgnorePointer(
                  ignoring: !_focused,
                  child: Opacity(
                    opacity: _focused ? 1 : 0,
                    alwaysIncludeSemantics: true,
                    child: FilledButton(
                      onPressed: _skip,
                      child: const Text('Skip to content'),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  final List<AppDestination> destinations;
  final int? selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final primary = [
      for (final (i, d) in destinations.indexed)
        if (!d.secondary) i,
    ];
    final secondary = [
      for (final (i, d) in destinations.indexed)
        if (d.secondary) i,
    ];
    // A page without a destination of its own marks More, as one behind it
    // does.
    final slot = primary.indexWhere((i) => i == selectedIndex);

    return NavigationBar(
      selectedIndex: slot == -1 ? primary.length : slot,
      onDestinationSelected: (slot) => slot < primary.length
          ? onDestinationSelected(primary[slot])
          : _showMore(context, secondary),
      // One line, so a label still too wide for its share of the bar
      // truncates rather than breaking mid-word. This replaces the default
      // style, whose colours it repeats.
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => theme.textTheme.labelMedium?.copyWith(
          overflow: TextOverflow.ellipsis,
          color: states.contains(WidgetState.selected)
              ? colors.onSurface
              : colors.onSurfaceVariant,
        ),
      ),
      destinations: [
        for (final i in primary)
          Ringed(
            child: NavigationDestination(
              icon: Icon(destinations[i].icon),
              selectedIcon: Icon(destinations[i].selectedIcon),
              label: destinations[i].label,
            ),
          ),
        if (secondary.isNotEmpty)
          const Ringed(
            child: NavigationDestination(
              icon: Icon(Icons.more_horiz),
              label: 'More',
            ),
          ),
      ],
    );
  }

  Future<void> _showMore(BuildContext context, List<int> secondary) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final i in secondary)
              Ringed(
                shape: Ringed.tile,
                child: ListTile(
                  leading: Icon(
                    i == selectedIndex
                        ? destinations[i].selectedIcon
                        : destinations[i].icon,
                  ),
                  title: Text(destinations[i].label),
                  selected: i == selectedIndex,
                  onTap: () {
                    Navigator.pop(sheet);
                    onDestinationSelected(i);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A rail with labels beside the icons, where the indicator and hover cover
/// the whole destination. `NavigationRail(extended: true)` keeps both to the
/// icon, and has no setting to widen them.
class ExtendedRail extends StatelessWidget {
  const ExtendedRail({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  final List<AppDestination> destinations;
  final int? selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SizedBox(
        width: 256,
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            for (final (i, d) in destinations.indexed)
              _ExtendedRailDestination(
                destination: d,
                selected: i == selectedIndex,
                onTap: () => onDestinationSelected(i),
              ),
          ],
        ),
      ),
    );
  }
}

class _ExtendedRailDestination extends StatelessWidget {
  const _ExtendedRailDestination({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final AppDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = selected
        ? colors.onSecondaryContainer
        : colors.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Semantics(
        selected: selected,
        child: Material(
          color: selected ? colors.secondaryContainer : Colors.transparent,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: Ringed(
            shape: const StadiumBorder(),
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                height: 56,
                child: Row(
                  children: [
                    const SizedBox(width: 16),
                    Icon(
                      selected ? destination.selectedIcon : destination.icon,
                      color: foreground,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        destination.label,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: foreground,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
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

class _Header extends StatelessWidget implements PreferredSizeWidget {
  const _Header(this.title);

  final String title;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 1);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AppBar(
      automaticallyImplyLeading: false,
      backgroundColor: theme.colorScheme.surfaceContainer,
      scrolledUnderElevation: 0,
      title: Text(title),
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1, thickness: 1),
      ),
    );
  }
}
