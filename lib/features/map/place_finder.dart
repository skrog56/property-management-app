import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' show LatLngBounds;
import 'package:url_launcher/url_launcher.dart';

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
  final _focus = FocusNode();
  _Outcome? _outcome;

  @override
  void initState() {
    super.initState();
    // The farm's own places show only while the field has the focus.
    _focus.addListener(() => setState(() {}));
  }

  static const _ownShown = 6;

  List<OwnPlace> _ownMatches() {
    if (!_focus.hasFocus) return const [];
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
    _focus.unfocus();
    place.onChoose();
  }

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit(String query) async {
    if (query.trim().isEmpty || _outcome is _Searching) return;
    setState(() => _outcome = const _Searching());
    _Outcome outcome;
    try {
      outcome = _Found(
        query.trim(),
        await widget.search.find(query, near: widget.near()),
      );
    } on PlaceSearchFailed {
      outcome = const _Failed();
    }
    if (mounted && _outcome is _Searching) setState(() => _outcome = outcome);
  }

  void _choose(Place place) {
    setState(() => _outcome = null);
    _focus.unfocus();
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

    return Column(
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
            }),
            onSubmitted: _submit,
          ),
        ),
        if (own.isNotEmpty || outcome != null)
          // Part of the field, as a press outside it takes its focus on the
          // web and the desktop, which would put the farm's own results
          // away before a click on one landed.
          TextFieldTapRegion(
            child: Card(
              margin: const EdgeInsets.only(top: 8),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: [
                    for (final place in own)
                      ListTile(
                        leading: Icon(place.icon),
                        title: Text(place.name),
                        subtitle: Text(
                          place.detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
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
                        for (final place in places)
                          ListTile(
                            leading: const Icon(Icons.place_outlined),
                            title: Text(place.name),
                            subtitle: Text(
                              place.detail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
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
  }
}
