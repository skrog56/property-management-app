import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:property_management_app/data/app_database.dart';
import 'package:property_management_app/data/boundary.dart';
import 'package:property_management_app/data/boundary_fit.dart';
import 'package:property_management_app/data/livestock_repository.dart';
import 'package:property_management_app/features/developer/dev_data.dart';

/// A 0.01° square with its south-west corner at [south], [west].
List<LatLng> square(double south, double west, {double side = 0.01}) => [
  LatLng(south, west),
  LatLng(south, west + side),
  LatLng(south + side, west + side),
  LatLng(south + side, west),
];

void main() {
  // The sample farm's templates are read from the asset bundle.
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Boundary', () {
    test('writes GeoJSON closed, counter-clockwise, longitude first', () {
      final clockwise = square(-27, 150).reversed;
      final json = jsonDecode(Boundary(clockwise).toGeoJson());

      expect(json['type'], 'Polygon');
      final ring = json['coordinates'][0] as List;
      expect(ring, hasLength(5));
      expect(ring.first, ring.last);
      expect(ring.first, [150, -27]);
      expect(ring[1], [150.01, -27]);
    });

    test('reads back what it wrote, to seven places', () {
      final boundary = Boundary(square(-26.66, 148.6));
      final read = Boundary.parse(boundary.toGeoJson())!;

      expect(read.toGeoJson(), boundary.toGeoJson());
      for (final (i, corner) in read.corners.indexed) {
        expect(corner.latitude, closeTo(boundary.corners[i].latitude, 1e-7));
        expect(corner.longitude, closeTo(boundary.corners[i].longitude, 1e-7));
      }
    });

    test('reads nothing malformed', () {
      for (final text in [
        null,
        '',
        'not json',
        '{"type":"Point","coordinates":[150,-27]}',
        '{"type":"Polygon","coordinates":[]}',
        '{"type":"Polygon","coordinates":[[[150,-27],[150.01,-27],[150,-27]]]}',
        '{"type":"Polygon","coordinates":[[[150,-97],[150.01,-27],'
            '[150.01,-26.99],[150,-97]]]}',
        '{"type":"Polygon","coordinates":[[["150","-27"],[150.01,-27],'
            '[150.01,-26.99],["150","-27"]]]}',
      ]) {
        expect(Boundary.parse(text), isNull, reason: text);
      }
    });

    test('measures a square of 0.01° at 27° south as about 110 ha', () {
      expect(Boundary(square(-27, 150)).hectares, closeTo(110.17, 0.01));
    });

    test('measures the same either way round', () {
      expect(
        Boundary(square(-27, 150).reversed).hectares,
        closeTo(Boundary(square(-27, 150)).hectares, 1e-9),
      );
    });

    test('drops a corner repeated, and a ring closed by hand', () {
      final corners = square(-27, 150);
      final boundary = Boundary([
        corners[0],
        corners[0],
        ...corners.skip(1),
        corners[0],
      ]);
      expect(boundary.corners, corners);
    });

    test('names what keeps a ring from being a boundary', () {
      final [a, b, c, d] = square(-27, 150);
      expect(Boundary.faultIn([a, b]), RingFault.tooFewCorners);
      expect(Boundary.faultIn([a, b, b, a]), RingFault.tooFewCorners);
      expect(Boundary.faultIn([a, b, c]), isNull);
      expect(Boundary.faultIn([a, b, c, d]), isNull);
      // A bow tie: the edges a–c and d–b cross in the middle.
      expect(Boundary.faultIn([a, c, b, d]), RingFault.edgesCross);
    });

    test('catches a corner laid on an edge it does not share', () {
      final [a, b, c, _] = square(-27, 150);
      final onAB = LatLng(-27, 150.005);
      expect(Boundary.faultIn([a, b, c, onAB]), RingFault.edgesCross);
    });
  });

  group('drawing on the ledger', () {
    late AppDatabase db;
    late LivestockRepository repo;
    late String property;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      repo = LivestockRepository(db);
      property = await repo.createProperty('Riverbend Downs');
    });

    tearDown(() => db.close());

    Future<Paddock> paddock(String id) =>
        (db.select(db.paddocks)..where((p) => p.id.equals(id))).getSingle();

    test('a paddock takes its area from its boundary', () async {
      final north = await repo.createPaddock(
        property,
        'North Flat',
        hectares: 100,
      );
      final boundary = Boundary(square(-27, 150));
      await repo.setPaddockBoundary(north, boundary);

      final drawn = await paddock(north);
      expect(drawn.shape, boundary);
      expect(drawn.hectares, closeTo(110.17, 0.01));
    });

    test('rubbing a boundary out keeps the area', () async {
      final north = await repo.createPaddock(property, 'North Flat');
      await repo.setPaddockBoundary(north, Boundary(square(-27, 150)));
      await repo.setPaddockBoundary(north, null);

      final undrawn = await paddock(north);
      expect(undrawn.boundary, isNull);
      expect(undrawn.hectares, closeTo(110.17, 0.01));
    });

    test('a paddock can be created drawn', () async {
      final boundary = Boundary(square(-27, 150));
      final north = await repo.createPaddock(
        property,
        'North Flat',
        hectares: 5,
        boundary: boundary,
      );

      final created = await paddock(north);
      expect(created.shape, boundary);
      expect(created.hectares, closeTo(110.17, 0.01));
    });

    test('a property keeps its boundary', () async {
      final boundary = Boundary(square(-27, 150, side: 0.05));
      await repo.setPropertyBoundary(property, boundary);

      expect((await repo.properties()).single.shape, boundary);
    });

    test('the sample farm is drawn, all but House Yards', () async {
      await repo.seedTemplatesIfEmpty();
      await repo.seedSampleFarm();

      final drawn = (await repo.properties()).where((p) => p.shape != null);
      expect(
        drawn.map((p) => p.name),
        unorderedEquals(['Riverbend Downs', 'Glenmore Station']),
      );

      final paddocks = await db.select(db.paddocks).get();
      final undrawn = paddocks.where((p) => p.shape == null);
      expect(undrawn.map((p) => p.name), ['House Yards']);
      expect(undrawn.single.hectares, 5);

      // The shapes were sized to the areas the paddocks are created with.
      for (final (name, hectares) in [
        ('North Flat', 120),
        ('Creek Paddock', 80),
        ('Top Run', 300),
        ('Bottom Run', 250),
      ]) {
        final drawn = paddocks.singleWhere((p) => p.name == name);
        expect(drawn.hectares, closeTo(hectares, hectares / 100), reason: name);
      }

      // And each lies within its property.
      final properties = {for (final p in await repo.properties()) p.id: p};
      for (final paddock in paddocks.where((p) => p.shape != null)) {
        expect(
          paddock.shape!.liesWithin(properties[paddock.propertyId]!.shape!),
          isTrue,
          reason: paddock.name,
        );
      }
    });
  });

  group('Fitting a paddock in its property', () {
    final property = Boundary(square(-27, 150));

    test('one sharing its edges and corners lies within', () {
      expect(
        Boundary(square(-27, 150, side: 0.005)).liesWithin(property),
        isTrue,
      );
      expect(property.liesWithin(property), isTrue);
    });

    test(
      'a corner a few centimetres out, as rounding leaves it, is on the edge',
      () {
        // 1e-7° of longitude is about a centimetre.
        final paddock = Boundary(const [
          LatLng(-27, 150),
          LatLng(-27, 150.0100001),
          LatLng(-26.995, 150.0100001),
          LatLng(-26.995, 150),
        ]);
        expect(paddock.liesWithin(property), isTrue);
      },
    );

    test('says which part pokes out', () {
      // A fifth of it, the part east of 150.01, is past the property's edge.
      final paddock = Boundary(const [
        LatLng(-26.998, 150.002),
        LatLng(-26.998, 150.012),
        LatLng(-26.994, 150.012),
        LatLng(-26.994, 150.002),
      ]);
      final outside = paddock.partsOutside(property);

      expect(outside, hasLength(1));
      expect(
        Boundary.areaOf(outside.single),
        closeTo(Boundary.areaOf(paddock.corners) / 5, 1),
      );
      for (final corner in outside.single) {
        expect(corner.longitude, greaterThan(150.01 - 1e-9));
      }
    });

    test('widening the property takes it in, and keeps the rest', () {
      final paddock = Boundary(const [
        LatLng(-26.995, 150.005),
        LatLng(-26.995, 150.02),
        LatLng(-26.994, 150.005),
      ]);
      final widened = property.takingIn([paddock])!;

      expect(paddock.liesWithin(widened), isTrue);
      expect(property.liesWithin(widened), isTrue);
      expect(widened.hectares, greaterThan(property.hectares));
    });

    test('a gap left between them is filled', () {
      // A C whose arms reach back to the property around an empty bay.
      final c = Boundary(const [
        LatLng(-26.999, 150.009),
        LatLng(-26.999, 150.02),
        LatLng(-26.991, 150.02),
        LatLng(-26.991, 150.009),
        LatLng(-26.992, 150.009),
        LatLng(-26.992, 150.019),
        LatLng(-26.998, 150.019),
        LatLng(-26.998, 150.009),
      ]);
      final widened = property.takingIn([c])!;

      final bay = Boundary(const [
        LatLng(-26.997, 150.011),
        LatLng(-26.997, 150.018),
        LatLng(-26.993, 150.018),
        LatLng(-26.993, 150.011),
      ]);
      expect(bay.liesWithin(widened), isTrue);
    });

    test("one that doesn't meet it can't be taken in", () {
      expect(property.takingIn([Boundary(square(-27, 150.02))]), isNull);
    });
  });

  group('Paddocks beside each other', () {
    final west = Boundary(square(-27, 150));

    test('sharing a fence is no overlap', () {
      expect(Boundary(square(-27, 150.01)).partsInside(west), isEmpty);
      // Nor is a fence a few centimetres out, as rounding leaves it.
      expect(Boundary(square(-27, 150.0099999)).partsInside(west), isEmpty);
    });

    test('crossing one is, and trimming cuts it back to the fence', () {
      final over = Boundary(square(-27, 150.005));

      expect(over.partsInside(west), hasLength(1));
      final trimmed = over.trimmedBy([west])!;
      expect(trimmed.partsInside(west), isEmpty);
      expect(trimmed.hectares, closeTo(over.hectares / 2, 0.01));
    });

    test("can't be trimmed into pieces or around a hole", () {
      // A strip across the middle cuts it in two.
      final strip = Boundary([
        const LatLng(-27.001, 150.004),
        const LatLng(-27.001, 150.006),
        const LatLng(-26.989, 150.006),
        const LatLng(-26.989, 150.004),
      ]);
      expect(west.trimmedBy([strip]), isNull);
      // One wholly inside would leave a hole.
      expect(
        west.trimmedBy([Boundary(square(-26.996, 150.004, side: 0.002))]),
        isNull,
      );
    });
  });
}
