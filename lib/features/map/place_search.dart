import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart' show LatLngBounds;
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// A town, road or landmark found by name.
@immutable
class Place {
  const Place({required this.name, required this.detail, required this.bounds});

  final String name;

  /// Where it is, as the rest of its address.
  final String detail;
  final LatLngBounds bounds;
}

/// The search could not be reached, or refused.
class PlaceSearchFailed implements Exception {
  const PlaceSearchFailed();
}

abstract interface class PlaceSearch {
  /// Places matching [query], nearest [near] first where that helps.
  Future<List<Place>> find(String query, {LatLngBounds? near});

  /// Who the results come from, as their terms ask to be credited.
  String get credit;
  Uri get creditLink;
}

/// OpenStreetMap's Nominatim, whose policy allows an app at most one request
/// a second, never one per keystroke, with results kept rather than asked
/// for again.
class NominatimSearch implements PlaceSearch {
  NominatimSearch({
    http.Client? client,
    @visibleForTesting this.delay = Future<void>.delayed,
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final Future<void> Function(Duration) delay;
  final _found = <String, List<Place>>{};
  DateTime? _last;

  static const _spacing = Duration(seconds: 1);

  @override
  String get credit => 'Search by OpenStreetMap Nominatim';

  @override
  Uri get creditLink => Uri.parse('https://www.openstreetmap.org/copyright');

  @override
  Future<List<Place>> find(String query, {LatLngBounds? near}) async {
    final key = query.trim().toLowerCase();
    if (_found[key] case final places?) return places;

    if (_last case final last?) {
      final wait = _spacing - DateTime.now().difference(last);
      if (wait > Duration.zero) await delay(wait);
    }
    _last = DateTime.now();

    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'q': query.trim(),
      'format': 'jsonv2',
      'limit': '5',
      // The app is for Australian stations; the view is preferred within it.
      'countrycodes': 'au',
      if (near != null)
        'viewbox': [near.west, near.north, near.east, near.south].join(','),
    });
    final http.Response response;
    try {
      response = await _client.get(
        uri,
        // A browser refuses to set this, and names itself and the page.
        headers: kIsWeb
            ? null
            : {
                'User-Agent':
                    'PropertyManagementApp (com.skrog.propertyManagementApp)',
              },
      );
    } on Object {
      throw const PlaceSearchFailed();
    }
    if (response.statusCode != 200) throw const PlaceSearchFailed();

    final places = [
      for (final result in _results(response.body)) ?_place(result),
    ];
    return _found[key] = places;
  }

  static List<Object?> _results(String body) {
    try {
      return switch (jsonDecode(body)) {
        final List<Object?> list => list,
        _ => throw const PlaceSearchFailed(),
      };
    } on FormatException {
      throw const PlaceSearchFailed();
    }
  }

  static Place? _place(Object? result) {
    if (result case {
      'display_name': final String display,
      'boundingbox': [
        final String south,
        final String north,
        final String west,
        final String east,
      ],
    }) {
      final corners = [south, north, west, east].map(double.tryParse).toList();
      if (corners.contains(null)) return null;
      final name = switch (result['name']) {
        final String name when name.isNotEmpty => name,
        _ => display.split(',').first,
      };
      final rest = display.startsWith(name)
          ? display.substring(name.length).replaceFirst(RegExp(r'^,\s*'), '')
          : display;
      return Place(
        name: name,
        detail: rest,
        bounds: LatLngBounds(
          LatLng(corners[0]!, corners[2]!),
          LatLng(corners[1]!, corners[3]!),
        ),
      );
    }
    return null;
  }
}
