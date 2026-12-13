import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:latlong2/latlong.dart';

import 'app_database.dart';

/// Why a ring of corners cannot be a [Boundary].
enum RingFault { tooFewCorners, edgesCross }

/// One outer ring on the ground in WGS 84, which is all a paddock or property
/// is drawn as: no holes, no separate parts.
@immutable
class Boundary {
  /// [corners] in order, open or closed. A corner repeating the one before it
  /// is dropped, as is a last corner repeating the first.
  Boundary(Iterable<LatLng> corners) : corners = _open(corners) {
    assert(faultIn(this.corners) == null, 'Not a boundary: $corners');
  }

  final List<LatLng> corners;

  /// Null for a ring that would make a boundary.
  static RingFault? faultIn(Iterable<LatLng> corners) {
    final ring = _open(corners);
    if (ring.length < 3) return RingFault.tooFewCorners;
    return _crosses(ring) ? RingFault.edgesCross : null;
  }

  /// Null for anything [toGeoJson] would not have written.
  static Boundary? parse(String? geoJson) {
    if (geoJson == null) return null;
    try {
      final geometry = jsonDecode(geoJson);
      if (geometry case {
        'type': 'Polygon',
        'coordinates': [final List<Object?> ring, ...],
      }) {
        final corners = [for (final position in ring) _position(position)];
        if (corners.contains(null) || faultIn(corners.nonNulls) != null) {
          return null;
        }
        return Boundary(corners.nonNulls);
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  static LatLng? _position(Object? position) {
    if (position case [final num lng, final num lat, ...]) {
      return latLngOrNull(lat.toDouble(), lng.toDouble());
    }
    return null;
  }

  /// A GeoJSON Polygon geometry: [longitude, latitude], the ring closed and
  /// counter-clockwise, as RFC 7946 asks.
  String toGeoJson() {
    final ring = _signedPlanarArea(corners) < 0
        ? corners.reversed.toList()
        : corners;
    double fixed(double degrees) => double.parse(degrees.toStringAsFixed(7));
    return jsonEncode({
      'type': 'Polygon',
      'coordinates': [
        [
          for (final c in [...ring, ring.first])
            [fixed(c.longitude), fixed(c.latitude)],
        ],
      ],
    });
  }

  /// The area enclosed, on a sphere the size of the WGS 84 ellipsoid's surface.
  /// Within a fraction of a percent of the ellipsoid's at a paddock's scale.
  double get hectares => areaOf(corners) / 10000;

  /// Square metres enclosed by [corners], which may not yet be a boundary.
  static double areaOf(List<LatLng> corners) {
    final n = corners.length;
    if (n < 3) return 0;
    var total = 0.0;
    for (var i = 0; i < n; i++) {
      final lower = corners[i];
      final middle = corners[(i + 1) % n];
      final upper = corners[(i + 2) % n];
      total +=
          (_radians(upper.longitude) - _radians(lower.longitude)) *
          math.sin(_radians(middle.latitude));
    }
    return (total * _radius * _radius / 2).abs();
  }

  /// Metres from [a] to [b] along the sphere [areaOf] measures on.
  static double metresBetween(LatLng a, LatLng b) {
    final dLat = _radians(b.latitude - a.latitude);
    final dLng = _radians(b.longitude - a.longitude);
    final h =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(_radians(a.latitude)) *
            math.cos(_radians(b.latitude)) *
            math.pow(math.sin(dLng / 2), 2);
    return 2 * _radius * math.asin(math.min(1, math.sqrt(h)));
  }

  /// Metres along [points], from the first to the last.
  static double lengthOf(List<LatLng> points) {
    var total = 0.0;
    for (var i = 1; i < points.length; i++) {
      total += metresBetween(points[i - 1], points[i]);
    }
    return total;
  }

  /// Metres around [corners], back to the first, which may not yet be a
  /// boundary.
  static double perimeterOf(List<LatLng> corners) => corners.length < 2
      ? 0
      : lengthOf(corners) + metresBetween(corners.last, corners.first);

  /// The authalic radius.
  static const _radius = 6371007.2;

  static double _radians(double degrees) => degrees * math.pi / 180;

  static List<LatLng> _open(Iterable<LatLng> corners) {
    final ring = <LatLng>[];
    for (final corner in corners) {
      if (ring.isEmpty || ring.last != corner) ring.add(corner);
    }
    if (ring.length > 1 && ring.last == ring.first) ring.removeLast();
    return List.unmodifiable(ring);
  }

  /// Positive when counter-clockwise, in a plane of longitude and latitude.
  static double _signedPlanarArea(List<LatLng> ring) {
    var sum = 0.0;
    for (var i = 0; i < ring.length; i++) {
      final a = ring[i];
      final b = ring[(i + 1) % ring.length];
      sum += a.longitude * b.latitude - b.longitude * a.latitude;
    }
    return sum / 2;
  }

  /// Whether two edges that share no corner touch. Planar: at a paddock's
  /// scale a degree of longitude and one of latitude are both nearly straight.
  static bool _crosses(List<LatLng> ring) {
    final n = ring.length;
    for (var i = 0; i < n; i++) {
      for (var j = i + 2; j < n; j++) {
        if (i == 0 && j == n - 1) continue;
        if (_touch(ring[i], ring[(i + 1) % n], ring[j], ring[(j + 1) % n])) {
          return true;
        }
      }
    }
    return false;
  }

  static bool _touch(LatLng p1, LatLng p2, LatLng q1, LatLng q2) {
    final d1 = _turn(q1, q2, p1);
    final d2 = _turn(q1, q2, p2);
    final d3 = _turn(p1, p2, q1);
    final d4 = _turn(p1, p2, q2);
    if (((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) &&
        ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0))) {
      return true;
    }
    return (d1 == 0 && _within(q1, q2, p1)) ||
        (d2 == 0 && _within(q1, q2, p2)) ||
        (d3 == 0 && _within(p1, p2, q1)) ||
        (d4 == 0 && _within(p1, p2, q2));
  }

  static double _turn(LatLng a, LatLng b, LatLng c) =>
      (b.longitude - a.longitude) * (c.latitude - a.latitude) -
      (b.latitude - a.latitude) * (c.longitude - a.longitude);

  /// Whether [c], on the line through [a] and [b], lies between them.
  static bool _within(LatLng a, LatLng b, LatLng c) =>
      math.min(a.longitude, b.longitude) <= c.longitude &&
      c.longitude <= math.max(a.longitude, b.longitude) &&
      math.min(a.latitude, b.latitude) <= c.latitude &&
      c.latitude <= math.max(a.latitude, b.latitude);

  @override
  bool operator ==(Object other) =>
      other is Boundary && listEquals(other.corners, corners);

  @override
  int get hashCode => Object.hashAll(corners);

  @override
  String toString() => 'Boundary($corners)';
}

/// Null for a position off the globe, which `LatLng` would only assert.
LatLng? latLngOrNull(double latitude, double longitude) =>
    latitude.isFinite &&
        longitude.isFinite &&
        latitude.abs() <= 90 &&
        longitude.abs() <= 180
    ? LatLng(latitude, longitude)
    : null;

extension PropertyShape on Property {
  Boundary? get shape => Boundary.parse(boundary);
}

extension PaddockShape on Paddock {
  Boundary? get shape => Boundary.parse(boundary);
}
