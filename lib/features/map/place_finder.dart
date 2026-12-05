import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' show LatLngBounds;
import 'package:url_launcher/url_launcher.dart';

import '../../shell/pill_controls.dart';
import 'place_search.dart';

/// A search for a town or road, floated over the map, that moves the map to
/// what it finds. It searches when asked, never as it is typed.
class PlaceFinder extends StatefulWidget {
  const PlaceFinder({
    super.key,
    required this.search,
    required this.near,
    required this.onFound,
  });

  final PlaceSearch search;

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
            hintText: 'Find a place',
            // Results stand for what was searched, not what is typed since.
            onChanged: (_) {
              if (_outcome is! _Searching) setState(() => _outcome = null);
            },
            onSubmitted: _submit,
          ),
        ),
        if (_outcome case final outcome?)
          Card(
            margin: const EdgeInsets.only(top: 8),
            clipBehavior: Clip.antiAlias,
            child: switch (outcome) {
              _Searching() => const Padding(
                padding: EdgeInsets.all(16),
                child: LinearProgressIndicator(),
              ),
              _Failed() => Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'The place search couldn’t be reached. Check the '
                  'connection and try again.',
                  style: muted,
                ),
              ),
              _Found(:final query, places: []) => Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Nothing found for “$query”.', style: muted),
              ),
              _Found(:final places) => ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: [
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
                        onPressed: () => launchUrl(widget.search.creditLink),
                        child: Text(
                          widget.search.credit,
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            },
          ),
      ],
    );
  }
}
