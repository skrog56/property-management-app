import 'dart:math' as math;

import 'package:latlong2/latlong.dart';
import 'package:polybool/polybool.dart' as pb;

import 'boundary.dart';

/// How a paddock sits in its property: whether it lies within, and the
/// property widened to take it in.
extension BoundaryFit on Boundary {
  /// The parts of this boundary outside [other]. A corner within a few
  /// centimetres of [other]'s edge is on it, so one snapped there and both
  /// rounded when stored still fit.
  List<List<LatLng>> partsOutside(Boundary other) {
    final plane = _Plane(other.corners.first);
    final rest = plane
        .polygon(corners)
        .difference(plane.polygon(other.corners));
    return [
      for (final region in rest.regions)
        if (plane.squareMetres(region) >= _speck) plane.ring(region),
    ];
  }

  bool liesWithin(Boundary other) => partsOutside(other).isEmpty;

  /// The parts of this boundary inside [other]: none where they only share
  /// an edge, to within a few centimetres.
  List<List<LatLng>> partsInside(Boundary other) {
    final plane = _Plane(other.corners.first);
    final shared = plane
        .polygon(corners)
        .intersect(plane.polygon(other.corners));
    return [
      for (final region in shared.regions)
        if (plane.squareMetres(region) >= _speck) plane.ring(region),
    ];
  }

  /// This boundary with [others] cut out of it. Null where what is left
  /// isn't one piece without holes, as one inside it would leave.
  Boundary? trimmedBy(Iterable<Boundary> others) {
    final plane = _Plane(corners.first);
    var rest = plane.polygon(corners);
    for (final other in others) {
      rest = rest.difference(plane.polygon(other.corners));
    }
    final regions = [
      for (final region in rest.regions)
        if (plane.squareMetres(region) >= _speck) region,
    ];
    if (regions.length != 1) return null;
    final ring = plane.ring(regions.single);
    return Boundary.faultIn(ring) == null ? Boundary(ring) : null;
  }

  /// This boundary widened to take in all of [others], and any gap they
  /// enclose with it. Null where one doesn't meet it, which would leave it
  /// in two parts.
  Boundary? takingIn(Iterable<Boundary> others) {
    final plane = _Plane(corners.first);
    var whole = plane.polygon(corners);
    for (final other in others) {
      whole = whole.union(plane.polygon(other.corners));
    }
    final regions = [...whole.regions]
      ..sort((a, b) => plane.squareMetres(b).compareTo(plane.squareMetres(a)));
    if (regions.isEmpty) return null;
    final outer = plane.ring(regions.first);
    final outerShape = pb.Polygon(regions: [regions.first]);
    for (final region in regions.skip(1)) {
      // A hole is inside the outer ring and is filled; anything else is apart.
      final apart = pb.Polygon(regions: [region]).difference(outerShape);
      if (apart.regions.any((r) => plane.squareMetres(r) >= _speck)) {
        return null;
      }
    }
    return Boundary.faultIn(outer) == null ? Boundary(outer) : null;
  }
}

/// Square metres too small to be anything but drawing and rounding.
const _speck = 1.0;

/// The ground near [origin] as a plane in metres, near enough flat across a
/// property, scaled so polybool's fixed tolerance of 1e-10 is 5 cm.
class _Plane {
  _Plane(LatLng origin)
    : _latitude = origin.latitude,
      _longitude = origin.longitude,
      _cos = math.cos(origin.latitude * math.pi / 180);

  final double _latitude;
  final double _longitude;
  final double _cos;

  static const _metresPerDegree = math.pi / 180 * 6371007.2;
  static const _scale = 2e-9;

  pb.Coordinate _to(LatLng at) => pb.Coordinate(
    (at.longitude - _longitude) * _cos * _metresPerDegree * _scale,
    (at.latitude - _latitude) * _metresPerDegree * _scale,
  );

  LatLng _from(pb.Coordinate at) => LatLng(
    _latitude + at.y / _scale / _metresPerDegree,
    _longitude + at.x / _scale / _metresPerDegree / _cos,
  );

  pb.Polygon polygon(List<LatLng> ring) =>
      pb.Polygon(regions: [ring.map(_to).toList()]);

  List<LatLng> ring(List<pb.Coordinate> region) => region.map(_from).toList();

  double squareMetres(List<pb.Coordinate> region) {
    var sum = 0.0;
    for (var i = 0; i < region.length; i++) {
      final a = region[i];
      final b = region[(i + 1) % region.length];
      sum += a.x * b.y - b.x * a.y;
    }
    return (sum / 2).abs() / (_scale * _scale);
  }
}
