import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:property_management_app/data/boundary.dart';
import 'package:property_management_app/features/map/boundary_editor.dart';
import 'package:property_management_app/features/map/camera_glide.dart';

void main() {
  const crs = Epsg3857();
  const roma = LatLng(-26.57, 148.79), perth = LatLng(-31.95, 115.86);

  test('a flight starts and ends where it is asked to', () {
    final path = FlightPath(
      (center: roma, zoom: 15),
      (center: perth, zoom: 16),
      crs: crs,
      extent: 1000,
    );

    expect(path.at(0), (center: roma, zoom: 15.0));
    expect(path.at(1), (center: perth, zoom: 16.0));
    final near = path.at(0.999);
    expect(near.center.latitude, closeTo(perth.latitude, 0.01));
    expect(near.zoom, closeTo(16, 0.05));
  });

  test('a long way is crossed zoomed out', () {
    final path = FlightPath(
      (center: roma, zoom: 15),
      (center: perth, zoom: 15),
      crs: crs,
      extent: 1000,
    );

    final middle = path.at(0.5);
    expect(middle.zoom, lessThan(8));
    // Halfway there, give or take the projection.
    expect(
      middle.center.longitude,
      closeTo((roma.longitude + perth.longitude) / 2, 1),
    );
    expect(path.duration, const Duration(milliseconds: 800));
  });

  test('zooming in place stays in place, and is quick', () {
    final path = FlightPath(
      (center: roma, zoom: 10),
      (center: roma, zoom: 12),
      crs: crs,
      extent: 1000,
    );

    final middle = path.at(0.5);
    expect(middle.center.latitude, closeTo(roma.latitude, 1e-9));
    expect(middle.zoom, closeTo(11, 1e-9));
    expect(path.duration.inMilliseconds, inInclusiveRange(250, 800));
  });

  test(
    'lengths are measured on the sphere areas are, and said as fences are',
    () {
      // A degree of latitude on the authalic sphere.
      expect(
        Boundary.metresBetween(const LatLng(-27, 148), const LatLng(-26, 148)),
        closeTo(111195, 1),
      );
      expect(
        Boundary.perimeterOf(const [LatLng(0, 0), LatLng(0, 1), LatLng(1, 1)]),
        closeTo(111195 * (2 + 1.41421), 300),
      );

      expect(formatLength(843.4), '843 m');
      expect(formatLength(1423), '1.42 km');
      expect(formatLength(12345), '12.3 km');
    },
  );
}
