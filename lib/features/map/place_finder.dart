import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart' show LatLngBounds;
import 'package:url_launcher/url_launcher.dart';

import '../../shell/focus_ring.dart';
import '../../shell/pill_controls.dart';
import 'place_search.dart';

/// One of the farm's own properties and paddocks, which the search finds as
/// it is typed.
typedef OwnPlace = ({
  String name,
  String detail,
  IconData icon,
  String? alsoFoundBy,
  VoidCallback onChoose,
});

/// A search floated over the map for the farm's own properties and paddocks,
/// narrowed as it is typed, and for a town or road, searched only when
/// asked. Either moves the map to what is chosen.
class PlaceFinder extends StatefulWidget {
  const PlaceFinder({
    super.key,
    required this.search,
    required this.near,
    required this.onFound,
    this.own = const [],
  });

  final PlaceSearch search;

  /// Found by every word typed, in any order, in a name or what else finds
  /// it.
  final List<OwnPlace> own;

  /// The view to prefer places within.
  final LatLngBounds Function() near;
  final ValueChanged<Place> onFound;

  @override
  State<PlaceFinder> createState() => _PlaceFinderState();
}

sealed class _Outcome {
  const _Outcome();
}

class _Searching extends _Outcome {
  const _Searching();
}

class _Found extends _Outcome {
  const _Found(this.query, this.places);

  final String query;
  final List<Place> places;
}

class _Failed extends _Outcome {
  const _Failed();
}

class _PlaceFinderState extends State<PlaceFinder> {
  final _query = TextEditingController();
  late final _focus = FocusNode(onKeyEvent: _key);

  /// The field and its results, so Tab can go from one to the other without
  /// putting the results away.
  final _area = FocusNode(
    debugLabel: 'Place finder',
    canRequestFocus: false,
    skipTraversal: true,
  );
  _Outcome? _outcome;

  /// The result the arrow keys are on, which Enter chooses, while the focus
  /// stays in the field.
  int? _active;
  final _activeKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    // The farm's own places show only while the finder has the focus.
    _area.addListener(
      () => setState(() {
        if (!_area.hasFocus) _active = null;
      }),
    );
  }

  static const _ownShown = 6;

  /// Every result shown, in order, as what choosing it does.
  List<VoidCallback> _choices() => [
    for (final place in _ownMatches()) () => _chooseOwn(place),
    if (_outcome case _Found(:final places))
      for (final place in places) () => _choose(place),
  ];

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final down = event.logicalKey == LogicalKeyboardKey.arrowDown;
    if (!down && event.logicalKey != LogicalKeyboardKey.arrowUp) {
      return KeyEventResult.ignored;
    }
    final count = _choices().length;
    if (count == 0) return KeyEventResult.ignored;
    final active = _active;
    setState(() {
      _active = down
          ? (active == null ? 0 : (active + 1).clamp(0, count - 1))
          : (active == null || active == 0 ? null : active - 1);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final shown = _activeKey.currentContext;
      if (shown == null || !shown.mounted) return;
      Scrollable.ensureVisible(
        shown,
        alignmentPolicy: down
            ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
            : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    });
    return KeyEventResult.handled;
  }

  List<OwnPlace> _ownMatches() {
    if (!_area.hasFocus) return const [];
    final terms = [
      for (final term in _query.text.toLowerCase().split(RegExp(r'\s+')))
        if (term.isNotEmpty) term,
    ];
    // Nothing typed yet, every one of them, to choose from as a list.
    if (terms.isEmpty) return widget.own;
    return [
      for (final place in widget.own)
        if (terms.every(
          '${place.name} ${place.alsoFoundBy ?? ''}'.toLowerCase().contains,
        ))
          place,
    ].take(_ownShown).toList();
  }

  void _chooseOwn(OwnPlace place) {
    setState(() => _outcome = null);
    _area.unfocus();
    place.onChoose();
  }

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    _area.dispose();
    super.dispose();
  }

  Future<void> _submit(String query) async {
    final choices = _choices();
    if (_active case final active? when active < choices.length) {
      choices[active]();
      return;
    }
    // The field gives up the focus on submit, which on a phone puts the
    // keyboard away from the results. From a hardware keyboard it keeps it,
    // for the arrow keys.
    final keys = HardwareKeyboard.instance;
    if (keys.isLogicalKeyPressed(LogicalKeyboardKey.enter) ||
        keys.isLogicalKeyPressed(LogicalKeyboardKey.numpadEnter)) {
      _focus.requestFocus();
    }
    if (query.trim().isEmpty || _outcome is _Searching) return;
    setState(() {
      _outcome = const _Searching();
      _active = null;
    });
    _Outcome outcome;
    try {
      outcome = _Found(
        query.trim(),
        await widget.search.find(query, near: widget.near()),
      );
    } on PlaceSearchFailed {
      outcome = const _Failed();
    }
    if (mounted && _outcome is _Searching) {
      setState(() {
        _outcome = outcome;
        _active = null;
      });
    }
  }

  void _choose(Place place) {
    setState(() => _outcome = null);
    _area.unfocus();
    widget.onFound(place);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final own = _ownMatches();
    final outcome = _outcome;
    final active = _active;

    /// Lit and announced as chosen while the arrow keys are on it.
    Widget result(
      int index, {
      required IconData icon,
      required String name,
      required String detail,
      required VoidCallback onTap,
    }) => Ringed(
      shape: Ringed.tile,
      child: ListTile(
        key: index == active ? _activeKey : null,
        selected: index == active,
        selectedTileColor: theme.colorScheme.secondaryContainer,
        selectedColor: theme.colorScheme.onSecondaryContainer,
        leading: Icon(icon),
        title: Text(name),
        subtitle: Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis),
        onTap: onTap,
      ),
    );

    final finder = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          shape: const StadiumBorder(),
          elevation: 2,
          color: theme.colorScheme.surfaceContainer,
          child: PillSearchField(
            controller: _query,
            focusNode: _focus,
            hintText: widget.own.isEmpty
                ? 'Find a place'
                : 'Find a paddock or place',
            // Results stand for what was searched, not what is typed since.
            onChanged: (_) => setState(() {
              if (_outcome is! _Searching) _outcome = null;
              _active = null;
            }),
            onSubmitted: _submit,
          ),
        ),
        if (own.isNotEmpty || outcome != null)
          // Part of the field, as a press outside it takes its focus on the
          // web and the desktop, which would put the farm's own results
          // away before a click on one landed.
          TextFieldTapRegion(
            // A click away from a result Tab reached puts the results away,
            // as one away from the field does.
            onTapOutside: (_) {
              if (_area.hasFocus && !_focus.hasFocus) _area.unfocus();
            },
            child: Card(
              margin: const EdgeInsets.only(top: 8),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: [
                    for (final (index, place) in own.indexed)
                      result(
                        index,
                        icon: place.icon,
                        name: place.name,
                        detail: place.detail,
                        onTap: () => _chooseOwn(place),
                      ),
                    if (own.isNotEmpty && outcome != null)
                      const Divider(height: 1),
                    ...switch (outcome) {
                      null => const <Widget>[],
                      _Searching() => const [
                        Padding(
                          padding: EdgeInsets.all(16),
                          child: LinearProgressIndicator(),
                        ),
                      ],
                      _Failed() => [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            'The place search couldn’t be reached. Check the '
                            'connection and try again.',
                            style: muted,
                          ),
                        ),
                      ],
                      _Found(:final query, places: []) => [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            'Nothing found for “$query”.',
                            style: muted,
                          ),
                        ),
                      ],
                      _Found(:final places) => [
                        for (final (index, place) in places.indexed)
                          result(
                            own.length + index,
                            icon: Icons.place_outlined,
                            name: place.name,
                            detail: place.detail,
                            onTap: () => _choose(place),
                          ),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: TextButton(
                            onPressed: () =>
                                launchUrl(widget.search.creditLink),
                            child: Text(
                              widget.search.credit,
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                        ),
                      ],
                    },
                  ],
                ),
              ),
            ),
          ),
      ],
    );
    // Tab goes through the field and its results before the map's controls
    // beside them.
    return FocusTraversalGroup(
      child: Focus(focusNode: _area, child: finder),
    );
  }
}
