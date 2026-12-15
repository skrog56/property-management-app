import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:property_management_app/data/app_database.dart';
import 'package:property_management_app/data/boundary.dart';
import 'package:property_management_app/data/boundary_fit.dart';
import 'package:property_management_app/data/livestock_repository.dart';
import 'package:property_management_app/features/map/boundary_import.dart';
import 'package:property_management_app/features/map/map_services.dart';

import 'support.dart';

/// A square [size] degrees on a side, as GeoJSON positions, from [west],
/// [south].
List<List<double>> _square(double west, double south, [double size = 0.01]) => [
  [west, south],
  [west + size, south],
  [west + size, south + size],
  [west, south + size],
  [west, south],
];

Uint8List _json(Object value) => utf8.encode(jsonEncode(value));

Map<String, Object?> _feature(String? name, Map<String, Object?> geometry) => {
  'type': 'Feature',
  'properties': {'name': ?name},
  'geometry': geometry,
};

Map<String, Object?> _polygon(List<List<List<double>>> rings) => {
  'type': 'Polygon',
  'coordinates': rings,
};

const _kml = '''<?xml version="1.0" encoding="UTF-8"?>
<kml xmlns="http://www.opengis.net/kml/2.2">
  <Document>
    <name>Riverbend</name>
    <Placemark>
      <name>North Flat</name>
      <Polygon>
        <outerBoundaryIs><LinearRing><coordinates>
          148.60,-26.65,0 148.62,-26.65,0 148.62,-26.64,0 148.60,-26.64,0 148.60,-26.65,0
        </coordinates></LinearRing></outerBoundaryIs>
        <innerBoundaryIs><LinearRing><coordinates>
          148.605,-26.645 148.606,-26.645 148.606,-26.644 148.605,-26.645
        </coordinates></LinearRing></innerBoundaryIs>
      </Polygon>
    </Placemark>
    <Placemark>
      <name>Creek</name>
      <MultiGeometry>
        <Polygon><outerBoundaryIs><LinearRing><coordinates>
          148.60,-26.66 148.61,-26.66 148.61,-26.65 148.60,-26.66
        </coordinates></LinearRing></outerBoundaryIs></Polygon>
        <Polygon><outerBoundaryIs><LinearRing><coordinates>
          148.61,-26.66 148.62,-26.66 148.62,-26.65 148.61,-26.66
        </coordinates></LinearRing></outerBoundaryIs></Polygon>
      </MultiGeometry>
    </Placemark>
    <Placemark><name>A pin</name><Point><coordinates>148.6,-26.6</coordinates></Point></Placemark>
  </Document>
</kml>''';

void main() {
  group('Reading', () {
    test('GeoJSON: outer rings, parts and names', () {
      final file = readBoundaries(
        _json({
          'type': 'FeatureCollection',
          'features': [
            _feature(
              'North Flat',
              _polygon([
                _square(148.60, -26.65),
                _square(148.602, -26.648, 0.001),
              ]),
            ),
            _feature('Creek', {
              'type': 'MultiPolygon',
              'coordinates': [
                [_square(148.60, -26.66)],
                [_square(148.62, -26.66)],
              ],
            }),
            _feature(null, _polygon([_square(148.64, -26.66)])),
            _feature('A track', {
              'type': 'LineString',
              'coordinates': _square(148.6, -26.6),
            }),
          ],
        }),
      );

      expect(file.shapes.map((s) => s.name), [
        'North Flat',
        'Creek, part 1',
        'Creek, part 2',
        'Shape 4',
      ]);
      // The hole is dropped, not cut out.
      expect(file.shapes.first.boundary.corners, hasLength(4));
      expect(file.leftOut, 0);
    });

    test('GeoJSON: a bare geometry, and a ring that crosses itself', () {
      final bowTie = [
        [148.60, -26.65],
        [148.61, -26.64],
        [148.61, -26.65],
        [148.60, -26.64],
        [148.60, -26.65],
      ];
      final file = readBoundaries(
        _json({
          'type': 'MultiPolygon',
          'coordinates': [
            [_square(148.6, -26.6)],
            [bowTie],
          ],
        }),
      );

      expect(file.shapes, hasLength(1));
      expect(file.leftOut, 1);
    });

    test('refuses coordinates that are not degrees', () {
      expect(
        () => readBoundaries(
          _json(
            _polygon([
              [
                [500000.0, 7050000.0],
                [501000.0, 7050000.0],
                [501000.0, 7051000.0],
                [500000.0, 7050000.0],
              ],
            ]),
          ),
        ),
        throwsA(
          isA<ImportFailed>().having(
            (f) => f.reason,
            'reason',
            contains('WGS 84'),
          ),
        ),
      );
    });

    test('KML: placemarks by name, holes dropped, parts apart', () {
      final file = readBoundaries(utf8.encode(_kml));

      expect(file.shapes.map((s) => s.name), [
        'North Flat',
        'Creek, part 1',
        'Creek, part 2',
      ]);
      expect(
        file.shapes.first.boundary.corners,
        contains(const LatLng(-26.64, 148.62)),
      );
    });

    test('KMZ: the KML inside', () {
      final archive = Archive()
        ..addFile(ArchiveFile.bytes('files/readme.kml', utf8.encode('<x/>')))
        ..addFile(ArchiveFile.bytes('doc.kml', utf8.encode(_kml)));
      final file = readBoundaries(ZipEncoder().encodeBytes(archive));

      expect(file.shapes, hasLength(3));
    });

    for (final (what, bytes) in [
      ('text', utf8.encode('North Flat, 120 ha')),
      ('XML that is not KML', utf8.encode('<gpx></gpx>')),
      ('a zip without KML', ZipEncoder().encodeBytes(Archive())),
      ('broken JSON', utf8.encode('{"type": ')),
    ]) {
      test('refuses $what', () {
        expect(() => readBoundaries(bytes), throwsA(isA<ImportFailed>()));
      });
    }
  });

  group('Importing', () {
    late AppDatabase db;
    late LivestockRepository repo;
    late String property;
    late String northFlat;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      repo = LivestockRepository(db);
      property = await repo.createProperty('Riverbend Downs');
      northFlat = await repo.createPaddock(property, 'North Flat', hectares: 9);
      await repo.createPaddock(property, 'Creek', hectares: 4);
    });

    tearDown(() => db.close());

    Future<List<Paddock>> paddocks() => repo.paddocksIn(property);

    String location(GoRouter router) =>
        router.routerDelegate.currentConfiguration.uri.toString();

    Future<GoRouter> open(WidgetTester tester, Uint8List bytes) async {
      final router = await pumpRouted(
        tester,
        repository: repo,
        location: '/map',
        width: 1300,
        mapServices: MapServices(
          tiles: false,
          chooseFile: () async => (name: 'farm.geojson', bytes: bytes),
        ),
      );
      await tester.tap(find.byTooltip('Add'));
      await settle(tester);
      await tester.tap(find.text('Import from file…'));
      await settle(tester);
      expect(find.text('Choose a GeoJSON, KML or KMZ file'), findsOneWidget);
      await tester.tap(find.text('Choose file'));
      await drain(tester);
      return router;
    }

    Future<void> chooseProperty(WidgetTester tester) async {
      final field = find.widgetWithText(TextField, 'Property');
      await tester.tap(field);
      await drain(tester);
      await tester.enterText(field, 'river');
      await drain(tester);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await drain(tester);
    }

    testPage('puts each shape where its name says, in one go', (tester) async {
      final router = await open(
        tester,
        _json({
          'type': 'FeatureCollection',
          'features': [
            _feature('north  flat', _polygon([_square(148.60, -26.65)])),
            _feature(
              'Riverbend Downs',
              _polygon([_square(148.6, -26.66, 0.02)]),
            ),
            _feature('Dam Paddock', _polygon([_square(148.61, -26.66)])),
          ],
        }),
      );

      expect(find.text('farm.geojson'), findsOneWidget);
      expect(find.text('Choose the property they belong to'), findsOneWidget);
      await chooseProperty(tester);

      expect(find.text('North Flat, replacing its boundary'), findsNothing);
      expect(find.text('North Flat'), findsWidgets);
      expect(find.text('The boundary of Riverbend Downs'), findsOneWidget);
      expect(find.text('A new paddock, Dam Paddock'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Import'));
      await settle(tester);

      final after = await paddocks();
      expect(after.map((p) => p.name), containsAll(['Dam Paddock']));
      final north = after.firstWhere((p) => p.id == northFlat);
      expect(north.boundary, isNotNull);
      expect(north.hectares, closeTo(110, 2));
      final dam = after.firstWhere((p) => p.name == 'Dam Paddock');
      expect(Boundary.parse(dam.boundary), isNotNull);
      expect(dam.hectares, closeTo(110, 2));
      expect(after.firstWhere((p) => p.name == 'Creek').boundary, isNull);
      final properties = await repo.properties();
      expect(properties.single.boundary, isNotNull);

      expect(location(router), '/map');
      expect(find.text('Riverbend Downs'), findsWidgets);
    });

    testPage('two shapes for one paddock stop it', (tester) async {
      await open(
        tester,
        _json({
          'type': 'FeatureCollection',
          'features': [
            _feature('Creek', _polygon([_square(148.60, -26.65)])),
            _feature('creek', _polygon([_square(148.61, -26.65)])),
          ],
        }),
      );
      await chooseProperty(tester);

      expect(find.text('Two shapes go to Creek'), findsOneWidget);
      final pickers = find.widgetWithText(TextField, 'Goes to');
      for (final field in tester.widgetList<TextField>(pickers)) {
        expect(field.decoration!.error, isNotNull);
      }

      await tester.tap(find.byTooltip('Clear').last);
      await drain(tester);
      expect(find.text('Two shapes go to Creek'), findsNothing);

      await tester.tap(find.widgetWithText(FilledButton, 'Import'));
      await settle(tester);
      expect(
        (await paddocks()).where((p) => p.boundary != null).map((p) => p.name),
        ['Creek'],
      );
    });

    testPage('a paddock past the property asks to widen it first', (
      tester,
    ) async {
      final drawn = Boundary(
        _square(148.6, -26.66, 0.02).map((p) => LatLng(p[1], p[0])),
      );
      await repo.setPropertyBoundary(property, drawn);
      await open(
        tester,
        _json(_feature('Dam Paddock', _polygon([_square(148.615, -26.65)]))),
      );
      await chooseProperty(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Import'));
      await settle(tester);
      expect(
        find.text('Part of Dam Paddock is outside Riverbend Downs'),
        findsOneWidget,
      );
      await tester.tap(find.text('Go back'));
      await settle(tester);
      expect(
        (await paddocks()).map((p) => p.name),
        isNot(contains('Dam Paddock')),
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Import'));
      await settle(tester);
      await tester.tap(find.text('Widen and import'));
      await settle(tester);

      final dam = (await paddocks()).singleWhere(
        (p) => p.name == 'Dam Paddock',
      );
      final widened = (await repo.properties()).single.shape!;
      expect(dam.shape!.liesWithin(widened), isTrue);
      expect(drawn.liesWithin(widened), isTrue);
    });

    /// [geo] as a boundary, from GeoJSON positions.
    Boundary shapeOf(List<List<double>> geo) =>
        Boundary(geo.map((p) => LatLng(p[1], p[0])));

    testPage('a paddock over one drawn is trimmed off it if asked', (
      tester,
    ) async {
      final creek = shapeOf(_square(148.60, -26.66));
      final creekId = (await paddocks())
          .singleWhere((p) => p.name == 'Creek')
          .id;
      await repo.setPaddockBoundary(creekId, creek);
      await open(
        tester,
        _json(_feature('Dam Paddock', _polygon([_square(148.605, -26.66)]))),
      );
      await chooseProperty(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Import'));
      await settle(tester);
      expect(find.text('Part of Dam Paddock overlaps Creek'), findsOneWidget);
      await tester.tap(find.text('Go back'));
      await settle(tester);
      expect(
        (await paddocks()).map((p) => p.name),
        isNot(contains('Dam Paddock')),
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Import'));
      await settle(tester);
      await tester.tap(find.text('Trim to fit'));
      await settle(tester);

      final dam = (await paddocks()).singleWhere(
        (p) => p.name == 'Dam Paddock',
      );
      expect(dam.shape!.partsInside(creek), isEmpty);
      expect(dam.hectares, closeTo(55, 2));
    });

    testPage('of two shapes that overlap, the later is trimmed', (
      tester,
    ) async {
      await open(
        tester,
        _json({
          'type': 'FeatureCollection',
          'features': [
            _feature('Dam Paddock', _polygon([_square(148.60, -26.66)])),
            _feature('Lane', _polygon([_square(148.605, -26.66)])),
          ],
        }),
      );
      await chooseProperty(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Import'));
      await settle(tester);
      expect(find.text('Part of Lane overlaps Dam Paddock'), findsOneWidget);
      await tester.tap(find.text('Trim to fit'));
      await settle(tester);

      final after = await paddocks();
      final dam = after.singleWhere((p) => p.name == 'Dam Paddock').shape!;
      final lane = after.singleWhere((p) => p.name == 'Lane').shape!;
      expect(dam.hectares, closeTo(110, 2));
      expect(lane.partsInside(dam), isEmpty);
    });

    testPage('a property over another is trimmed off it if asked', (
      tester,
    ) async {
      final glenmore = shapeOf(_square(148.61, -26.66, 0.02));
      await repo.setPropertyBoundary(
        await repo.createProperty('Glenmore'),
        glenmore,
      );
      await open(
        tester,
        _json(
          _feature('Riverbend Downs', _polygon([_square(148.6, -26.66, 0.02)])),
        ),
      );
      await chooseProperty(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Import'));
      await settle(tester);
      expect(
        find.text('Part of Riverbend Downs overlaps Glenmore'),
        findsOneWidget,
      );
      await tester.tap(find.text('Trim to fit'));
      await settle(tester);

      final riverbend = (await repo.properties())
          .singleWhere((p) => p.id == property)
          .shape!;
      expect(riverbend.partsInside(glenmore), isEmpty);
    });

    testPage('says what is wrong with a file it cannot read', (tester) async {
      await open(tester, utf8.encode('North Flat, 120 ha'));

      expect(
        find.text('This isn’t a GeoJSON, KML or KMZ file.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Import'))
            .onPressed,
        isNull,
      );
    });
  });
}
