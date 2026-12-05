import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:property_management_app/data/app_database.dart';
import 'package:property_management_app/data/boundary.dart';
import 'package:property_management_app/data/livestock_repository.dart';
import 'package:property_management_app/data/tables.dart';
import 'package:property_management_app/features/map/farm_map.dart';
import 'package:property_management_app/features/map/map_panel.dart';
import 'package:property_management_app/features/map/map_tiles.dart';
import 'package:property_management_app/features/properties/paths.dart';

import 'support.dart';

const _south = -26.66, _west = 148.60;

/// [height] by [width] degrees, its south-west corner [south] and [west]
/// degrees from the property's.
Boundary _rectangle(double south, double west, double height, double width) =>
    Boundary([
      LatLng(_south + south, _west + west),
      LatLng(_south + south, _west + west + width),
      LatLng(_south + south + height, _west + west + width),
      LatLng(_south + south + height, _west + west),
    ]);

/// The middle of a rectangle as [_rectangle] makes it.
LatLng _middle(double south, double west, double height, double width) =>
    LatLng(_south + south + height / 2, _west + west + width / 2);

void main() {
  late AppDatabase db;
  late LivestockRepository repo;
  late String property;
  late String northFlat;
  late String houseYards;

  // The property is two hundredths of a degree square. North Flat covers its
  // north half and Creek the south-west quarter, which leaves its south-east
  // quarter showing only the property.
  final northFlatMiddle = _middle(0.01, 0, 0.01, 0.02);
  final propertyOnly = _middle(0, 0.01, 0.01, 0.01);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = LivestockRepository(db);
    await seedBeefTemplate(db);

    property = await repo.createProperty('Riverbend Downs', pic: 'QABC1234');
    await repo.setPropertyBoundary(property, _rectangle(0, 0, 0.02, 0.02));
    northFlat = await repo.createPaddock(
      property,
      'North Flat',
      boundary: _rectangle(0.01, 0, 0.01, 0.02),
    );
    await repo.createPaddock(
      property,
      'Creek',
      boundary: _rectangle(0, 0, 0.01, 0.01),
    );
    houseYards = await repo.createPaddock(property, 'House Yards', hectares: 5);
    await repo.record(
      kind: MovementKind.intake,
      head: 40,
      toPaddockId: northFlat,
      toClassId: 'calves',
    );
  });

  tearDown(() => db.close());

  /// Where [at] is on the screen.
  Offset onScreen(WidgetTester tester, LatLng at) {
    final layer = find.byType(PolygonLayer<MapItem>);
    final camera = MapCamera.of(tester.element(layer));
    return tester.getTopLeft(find.byType(FlutterMap)) +
        camera.latLngToScreenOffset(at);
  }

  /// Inside the map's south-west corner, where the camera's margin leaves no
  /// shape.
  Offset offEveryShape(WidgetTester tester) =>
      tester.getBottomLeft(find.byType(FlutterMap)) + const Offset(12, -12);

  String location(GoRouter router) =>
      router.routerDelegate.currentConfiguration.uri.toString();

  testPage("a phone's bar has Map, with Tags behind More", (tester) async {
    await pumpRouted(tester, repository: repo, location: '/', width: 360);

    final bar = find.byType(NavigationBar);
    expect(
      [
        for (final d in tester.widget<NavigationBar>(bar).destinations)
          (d as NavigationDestination).label,
      ],
      ['Home', 'Properties', 'Map', 'Activity', 'More'],
    );

    await tester.tap(find.text('More'));
    await settle(tester);
    expect(find.text('Tags'), findsOneWidget);
  });

  testPage('lists everything beside the map, and says what is undrawn', (
    tester,
  ) async {
    await pumpRouted(tester, repository: repo, location: '/map', width: 1300);

    final index = find.byType(MapDetails);
    for (final name in ['Riverbend Downs', 'North Flat', 'Creek']) {
      expect(
        find.descendant(of: index, matching: find.text(name)),
        findsOneWidget,
      );
    }
    final yards = find.ancestor(
      of: find.text('House Yards'),
      matching: find.byType(ListTile),
    );
    expect(
      find.descendant(of: yards, matching: find.text('Not drawn')),
      findsOneWidget,
    );
    expect(find.text('Not drawn'), findsOneWidget);

    await tester.tap(find.text('House Yards'));
    await settle(tester);
    expect(find.textContaining('Not on the map yet'), findsOneWidget);
  });

  for (final width in [360.0, 800.0, 1300.0]) {
    testPage('a tap on a paddock chooses it at $width dp', (tester) async {
      final router = await pumpRouted(
        tester,
        repository: repo,
        location: '/map',
        width: width,
      );

      await tester.tapAt(onScreen(tester, northFlatMiddle));
      await settle(tester);

      expect(location(router), '/map?paddock=$northFlat');
      expect(find.text('Open paddock'), findsOneWidget);
      expect(find.textContaining('40 head'), findsWidgets);
      expect(find.text('Calves (Beef) · under 6 months'), findsOneWidget);
      // The trail extends to it.
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('North Flat'),
        ),
        findsOneWidget,
      );
    });
  }

  testPage('a tap on the property alone chooses the property', (tester) async {
    final router = await pumpRouted(
      tester,
      repository: repo,
      location: '/map',
      width: 1300,
    );

    await tester.tapAt(onScreen(tester, propertyOnly));
    await settle(tester);

    expect(location(router), '/map?property=$property');
    expect(find.text('Open property'), findsOneWidget);
    expect(find.text('PIC QABC1234'), findsOneWidget);
  });

  testPage('a tap off every shape chooses nothing', (tester) async {
    final router = await pumpRouted(
      tester,
      repository: repo,
      location: '/map?paddock=$northFlat',
      width: 360,
    );
    expect(find.text('Open paddock'), findsOneWidget);

    await tester.tapAt(offEveryShape(tester));
    await settle(tester);

    expect(location(router), '/map');
    expect(find.text('Open paddock'), findsNothing);
  });

  testPage('a mouse over a paddock shows what it holds', (tester) async {
    await pumpRouted(tester, repository: repo, location: '/map', width: 1300);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(onScreen(tester, northFlatMiddle));
    await tester.pump();

    final card = find.byType(HoverCard);
    expect(card, findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.text('North Flat')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('40 Calves (Beef) · under 6 months')),
      findsOneWidget,
    );

    await mouse.moveTo(offEveryShape(tester));
    await tester.pump();
    expect(card, findsNothing);
  });

  testPage('a link chooses its paddock, which opens its page', (tester) async {
    final router = await pumpRouted(
      tester,
      repository: repo,
      location: '/map?paddock=$northFlat',
      width: 1300,
    );

    expect(find.text('Open paddock'), findsOneWidget);
    await tester.tap(find.text('Open paddock'));
    await settle(tester);

    expect(location(router), paddockPath(property, northFlat));
  });

  testPage('a drawn paddock offers Show on map, and an undrawn one not', (
    tester,
  ) async {
    final router = await pumpRouted(
      tester,
      repository: repo,
      location: paddockPath(property, houseYards),
    );
    expect(find.text('Show on map'), findsNothing);

    router.go(paddockPath(property, northFlat));
    await settle(tester);
    await tester.tap(find.text('Show on map'));
    await settle(tester);

    expect(location(router), '/map?paddock=$northFlat');
  });

  testPage('a property with shapes offers Show on map', (tester) async {
    final router = await pumpRouted(
      tester,
      repository: repo,
      location: propertyPath(property),
    );

    await tester.tap(find.byTooltip('Show on map'));
    await settle(tester);

    expect(location(router), '/map?property=$property');
  });

  testPage('switches to streets, and keeps it', (tester) async {
    await pumpRouted(tester, repository: repo, location: '/map', width: 1300);
    expect(MapBase.of(repo.settings), MapBase.satellite);

    await tester.tap(find.byTooltip('Show streets'));
    await settle(tester);

    expect(MapBase.of(repo.settings), MapBase.streets);
    expect(find.byTooltip('Show satellite'), findsOneWidget);
  });

  testPage('removing a boundary keeps the area', (tester) async {
    final before = await repo.paddocksIn(property);
    final hectares = before.firstWhere((p) => p.id == northFlat).hectares;

    await pumpRouted(
      tester,
      repository: repo,
      location: '/map?paddock=$northFlat',
      width: 1300,
    );

    await tester.tap(find.byTooltip('More'));
    await settle(tester);
    await tester.tap(find.text('Remove boundary'));
    await settle(tester);
    expect(find.text('Remove the boundary of North Flat?'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await settle(tester);

    final after = (await repo.paddocksIn(
      property,
    )).firstWhere((p) => p.id == northFlat);
    expect(after.boundary, isNull);
    expect(after.hectares, hectares);
    expect(find.textContaining('Not on the map yet'), findsOneWidget);
  });
}
