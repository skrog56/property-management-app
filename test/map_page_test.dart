import 'dart:math' as math;

import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' show Response;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:property_management_app/data/app_database.dart';
import 'package:property_management_app/data/app_settings.dart';
import 'package:property_management_app/data/boundary.dart';
import 'package:property_management_app/data/boundary_fit.dart';
import 'package:property_management_app/data/livestock_repository.dart';
import 'package:property_management_app/data/tables.dart';
import 'package:property_management_app/shell/form_dialog.dart';
import 'package:property_management_app/shell/trail_bar.dart';
import 'package:property_management_app/features/map/boundary_draft.dart';
import 'package:property_management_app/features/map/boundary_editor.dart';
import 'package:property_management_app/features/map/colour_by.dart';
import 'package:property_management_app/features/map/farm_map.dart';
import 'package:property_management_app/features/map/map_page.dart';
import 'package:property_management_app/features/map/map_panel.dart';
import 'package:property_management_app/features/map/map_services.dart';
import 'package:property_management_app/features/map/map_tiles.dart';
import 'package:property_management_app/features/map/paths.dart';
import 'package:property_management_app/features/map/place_finder.dart';
import 'package:property_management_app/features/map/place_search.dart';
import 'package:property_management_app/features/map/tile_client.dart';
import 'package:property_management_app/features/properties/paths.dart';
import 'package:property_management_app/shell/adaptive_scaffold.dart';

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
  late String creek;

  // The property is two hundredths of a degree square. North Flat covers its
  // north half and Creek the south-west quarter, which leaves its south-east
  // quarter showing only the property.
  final northFlatMiddle = _middle(0.01, 0, 0.01, 0.02);
  final propertyOnly = _middle(0, 0.01, 0.01, 0.01);
  final creekMiddle = _middle(0, 0, 0.01, 0.01);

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
    creek = await repo.createPaddock(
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

  /// What the map shows as chosen: the shape outlined thickest.
  MapItem? chosenOn(WidgetTester tester) => tester
      .widget<PolygonLayer<MapItem>>(find.byType(PolygonLayer<MapItem>))
      .polygons
      .where((p) => p.borderStrokeWidth == 4)
      .singleOrNull
      ?.hitValue;

  /// Inside the map's west edge, where the camera's margin leaves no shape,
  /// and above a sheet over the map.
  Offset offEveryShape(WidgetTester tester) => Offset(
    tester.getTopLeft(find.byType(FlutterMap)).dx + 12,
    tester.getCenter(find.byType(FlutterMap)).dy - 40,
  );

  String location(GoRouter router) =>
      router.routerDelegate.currentConfiguration.uri.toString();

  /// Chooses [label] from the map's Add menu.
  Future<void> add(WidgetTester tester, String label) async {
    await tester.tap(find.byTooltip('Add'));
    await drain(tester);
    await tester.tap(find.widgetWithText(MenuItemButton, label));
    await settle(tester);
  }

  testPage("a phone's bar has Map, with Tags behind More", (tester) async {
    await pumpRouted(tester, repository: repo, location: '/', width: 360);

    final bar = find.byType(NavigationBar);
    expect(
      [
        for (final d in tester.widgetList<NavigationDestination>(
          find.descendant(
            of: bar,
            matching: find.byType(NavigationDestination),
          ),
        ))
          d.label,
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
    testPage('a second tap on a paddock chooses it at $width dp', (
      tester,
    ) async {
      final router = await pumpRouted(
        tester,
        repository: repo,
        location: '/map',
        width: width,
      );

      // The first is its property's.
      await tester.tapAt(onScreen(tester, northFlatMiddle));
      await settle(tester);
      expect(chosenOn(tester), PropertyItem(property));
      await tester.tapAt(onScreen(tester, northFlatMiddle));
      await settle(tester);
      if (find.bySemanticsLabel('Resize details').evaluate().isNotEmpty) {
        // Its details start short in a sheet, and the whole map's height
        // a tap away.
        await tester.tap(find.bySemanticsLabel('Resize details'));
        await settle(tester);
      }

      expect(chosenOn(tester), PaddockItem(northFlat));
      expect(location(router), '/map');
      expect(find.text('Open paddock'), findsOneWidget);
      expect(find.textContaining('40 head'), findsWidgets);
      expect(find.text('Calves (Beef) · under 6 months'), findsOneWidget);
      // The map is one page, with no bar, whatever it shows.
      expect(find.byType(TrailBar), findsNothing);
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

    expect(chosenOn(tester), PropertyItem(property));
    expect(location(router), '/map');
    expect(find.text('Open property'), findsOneWidget);
    expect(find.text('PIC QABC1234'), findsOneWidget);
  });

  for (final width in [360.0, 1300.0]) {
    testPage('taps go from the property down to a paddock at $width dp', (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map',
        width: width,
      );

      // Its paddocks may cover it edge to edge, leaving nowhere else.
      await tester.tapAt(onScreen(tester, northFlatMiddle));
      await settle(tester);
      expect(chosenOn(tester), PropertyItem(property));

      await tester.tapAt(onScreen(tester, northFlatMiddle));
      await settle(tester);
      expect(chosenOn(tester), PaddockItem(northFlat));

      // Among paddocks, a tap on another takes it straight away.
      await tester.tapAt(onScreen(tester, creekMiddle));
      await settle(tester);
      expect(chosenOn(tester), PaddockItem(creek));

      // And from the top, back to the property.
      await tester.tapAt(onScreen(tester, creekMiddle));
      await settle(tester);
      expect(chosenOn(tester), PropertyItem(property));
    });
  }

  testPage('the card under the mouse is what a click would choose', (
    tester,
  ) async {
    await pumpRouted(tester, repository: repo, location: '/map', width: 1300);
    final card = find.byType(HoverCard);
    Finder inCard(String text) =>
        find.descendant(of: card, matching: find.text(text));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(onScreen(tester, northFlatMiddle));
    await tester.pump();
    // Over North Flat, a click takes its property first.
    expect(inCard('PIC QABC1234'), findsOneWidget);
    expect(inCard('North Flat'), findsNothing);

    await mouse.down(onScreen(tester, northFlatMiddle));
    await mouse.up();
    await settle(tester);
    expect(chosenOn(tester), PropertyItem(property));
    // The pointer hasn't moved, but the card has.
    expect(inCard('North Flat'), findsOneWidget);

    await mouse.down(onScreen(tester, northFlatMiddle));
    await mouse.up();
    await settle(tester);
    expect(chosenOn(tester), PaddockItem(northFlat));
    expect(inCard('PIC QABC1234'), findsOneWidget);
  });

  testPage('a paddock is labelled faintly until a tap would choose it', (
    tester,
  ) async {
    await pumpRouted(tester, repository: repo, location: '/map', width: 1300);
    double alphaOf(String id) => tester
        .widget<PolygonLayer<MapItem>>(find.byType(PolygonLayer<MapItem>))
        .polygons
        .singleWhere((p) => p.hitValue == PaddockItem(id))
        .labelStyle
        .color!
        .a;

    expect(alphaOf(northFlat), lessThan(1));

    // Its property chosen, its paddocks are a tap away.
    await tester.tapAt(onScreen(tester, northFlatMiddle));
    await settle(tester);
    expect(chosenOn(tester), PropertyItem(property));
    expect(alphaOf(northFlat), 1);
    expect(alphaOf(creek), 1);

    // And so is every paddock, once one is chosen.
    await tester.tapAt(onScreen(tester, northFlatMiddle));
    await settle(tester);
    expect(alphaOf(creek), 1);

    await tester.tapAt(offEveryShape(tester));
    await settle(tester);
    expect(alphaOf(northFlat), lessThan(1));
  });

  group('A double tap', () {
    MapCamera camera(WidgetTester tester) =>
        MapCamera.of(tester.element(find.byType(PolygonLayer<MapItem>)));

    Future<void> doubleTapAt(WidgetTester tester, LatLng at) async {
      await tester.tapAt(onScreen(tester, at));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(onScreen(tester, at));
      await settle(tester);
    }

    testPage('keeps what its first tap chose, and goes to it', (tester) async {
      // North Flat chosen and filling the map, so its property runs off it.
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat',
        width: 1300,
      );
      expect(
        camera(tester).visibleBounds.contains(LatLng(_south, _west)),
        isFalse,
      );

      // A tap there would choose the property, so the double tap does.
      await doubleTapAt(tester, northFlatMiddle);
      expect(chosenOn(tester), PropertyItem(property));
      final seen = camera(tester).visibleBounds;
      for (final corner in _rectangle(0, 0, 0.02, 0.02).corners) {
        expect(seen.contains(corner), isTrue);
      }
      final propertyZoom = camera(tester).zoom;
      expect(camera(tester).center.latitude, closeTo(_south + 0.01, 1e-3));

      // Now a tap there would choose the paddock under it.
      await doubleTapAt(tester, creekMiddle);
      expect(chosenOn(tester), PaddockItem(creek));
      expect(camera(tester).center.latitude, closeTo(_south + 0.005, 1e-3));
      expect(camera(tester).center.longitude, closeTo(_west + 0.005, 1e-3));
      expect(camera(tester).zoom, greaterThan(propertyZoom));
    });

    testPage('two taps apart still go a layer at a time, where they are', (
      tester,
    ) async {
      await pumpRouted(tester, repository: repo, location: '/map', width: 1300);
      final before = camera(tester);

      await tester.tapAt(onScreen(tester, creekMiddle));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tapAt(onScreen(tester, creekMiddle));
      await settle(tester);

      expect(chosenOn(tester), PaddockItem(creek));
      expect(camera(tester).center, before.center);
      expect(camera(tester).zoom, before.zoom);
    });

    testPage('on the property name goes to the property', (tester) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat',
        width: 1300,
      );
      final label = find.textContaining('Riverbend Downs').first;
      await tester.tap(label);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(label);
      await settle(tester);

      expect(chosenOn(tester), PropertyItem(property));
      expect(camera(tester).center.latitude, closeTo(_south + 0.01, 1e-3));
    });
  });

  testPage('the panel beside the map puts away, and stays away', (
    tester,
  ) async {
    await pumpRouted(
      tester,
      repository: repo,
      location: '/map?property=$property',
      width: 1300,
    );
    final mapWidth = tester.getSize(find.byType(FlutterMap)).width;
    expect(find.text('Open property').hitTestable(), findsOneWidget);

    await tester.tap(find.byTooltip('Hide panel'));
    await settle(tester);
    expect(tester.getSize(find.byType(FlutterMap)).width, mapWidth + 361);
    expect(find.text('Open property').hitTestable(), findsNothing);
    expect(repo.settings['map.panel'], 'hidden');
    // What is chosen stays chosen.
    expect(chosenOn(tester), PropertyItem(property));

    await tester.tap(find.byTooltip('Show panel'));
    await settle(tester);
    expect(tester.getSize(find.byType(FlutterMap)).width, mapWidth);
    expect(find.text('Open property').hitTestable(), findsOneWidget);
  });

  testPage('the room controls are a box of their own, above the rest', (
    tester,
  ) async {
    await pumpRouted(tester, repository: repo, location: '/map', width: 1300);
    // A group is a raised Material; each button's own is flat.
    Rect box(String tooltip) => tester.getRect(
      find.ancestor(
        of: find.byTooltip(tooltip),
        matching: find.byWidgetPredicate(
          (w) => w is Material && w.elevation == 2,
        ),
      ),
    );

    expect(box('Hide panel'), box('Full screen'));
    expect(box('Full screen').bottom, lessThan(box('Zoom in').top));
  });

  testPage('a narrow window has no panel to put away', (tester) async {
    await pumpRouted(tester, repository: repo, location: '/map', width: 360);
    expect(find.byTooltip('Hide panel'), findsNothing);
    expect(find.byTooltip('Show panel'), findsNothing);
  });

  testPage('a mouse lights what a click would choose', (tester) async {
    await pumpRouted(tester, repository: repo, location: '/map', width: 1300);
    final lit = find.byKey(const ValueKey('lit'));
    double? litSouth() => tester
        .widget<PolygonLayer>(lit)
        .polygons
        .single
        .points
        .map((p) => p.latitude)
        .reduce(math.min);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(onScreen(tester, northFlatMiddle));
    await tester.pump();
    // Over North Flat, the property is lit: its south edge, not the paddock's.
    expect(litSouth(), closeTo(_south, 1e-9));
    await mouse.down(onScreen(tester, northFlatMiddle));
    await mouse.up();
    await settle(tester);
    expect(chosenOn(tester), PropertyItem(property));
    // The property chosen, a click takes the paddock, so that is lit.
    expect(litSouth(), closeTo(_south + 0.01, 1e-9));
    // Not in amber, which is only what is chosen.
    expect(
      tester.widget<PolygonLayer>(lit).polygons.single.borderColor,
      isNot(
        tester
            .widget<PolylineLayer>(find.byType(PolylineLayer))
            .polylines
            .single
            .color,
      ),
    );

    await mouse.down(onScreen(tester, northFlatMiddle));
    await mouse.up();
    await settle(tester);
    expect(litSouth(), closeTo(_south, 1e-9));

    await mouse.moveTo(offEveryShape(tester));
    await tester.pump();
    expect(lit, findsNothing);
  });

  testPage('what is chosen is outlined in its own colour, over the rest', (
    tester,
  ) async {
    final router = await pumpRouted(
      tester,
      repository: repo,
      location: '/map?property=$property',
      width: 1300,
    );
    final drawing = Theme.of(
      tester.element(find.byType(FlutterMap)),
    ).colorScheme.tertiary;
    final outline = tester.widget<PolylineLayer>(find.byType(PolylineLayer));
    expect(outline.polylines.single.color, isNot(drawing));
    expect(outline.polylines.single.points, hasLength(5));

    // The outline over its paddocks still lets a tap through to them.
    await tester.tapAt(onScreen(tester, northFlatMiddle));
    await settle(tester);
    expect(chosenOn(tester), PaddockItem(northFlat));
    expect(location(router), '/map');
    final chosen = tester
        .widget<PolygonLayer<MapItem>>(find.byType(PolygonLayer<MapItem>))
        .polygons
        .singleWhere((p) => p.hitValue == PaddockItem(northFlat));
    expect(chosen.borderColor, outline.polylines.single.color);
  });

  testPage('a link in chooses, then leaves the URL plain', (tester) async {
    final router = await pumpRouted(
      tester,
      repository: repo,
      location: '/map?paddock=$northFlat',
      width: 1300,
    );

    expect(chosenOn(tester), PaddockItem(northFlat));
    expect(location(router), '/map');

    // Another link in, from another page, moves to what it names.
    router.go('/map?property=$property');
    await settle(tester);
    expect(chosenOn(tester), PropertyItem(property));
    expect(location(router), '/map');
  });

  testPage("back clears what is chosen before it leaves the map", (
    tester,
  ) async {
    await pumpRouted(tester, repository: repo, location: '/map', width: 360);
    await tester.tapAt(onScreen(tester, northFlatMiddle));
    await settle(tester);
    expect(chosenOn(tester), PropertyItem(property));

    await tester.binding.handlePopRoute();
    await settle(tester);

    expect(chosenOn(tester), isNull);
    expect(find.byType(MapPage), findsOneWidget);
  });

  for (final width in [360.0, 1300.0]) {
    testPage('no bar at $width dp: its actions are on the map', (tester) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map',
        width: width,
        mapServices: MapServices(tiles: false, chooseFile: () async => null),
      );

      expect(find.byType(TrailBar), findsNothing);
      expect(find.byTooltip('Add'), findsOneWidget);
      // Below the status bar, not under it.
      expect(
        tester.getTopLeft(find.byType(FlutterMap)).dy,
        greaterThanOrEqualTo(
          tester.view.padding.top / tester.view.devicePixelRatio,
        ),
      );

      // Put away while drawing.
      await add(tester, 'New paddock in Riverbend Downs');
      expect(find.text('Drawing a new paddock'), findsOneWidget);
      expect(find.byTooltip('Add'), findsNothing);
    });
  }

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

    expect(chosenOn(tester), isNull);
    expect(location(router), '/map');
    expect(find.text('Open paddock'), findsNothing);
  });

  testPage('a mouse over a paddock shows what it holds', (tester) async {
    // With its property chosen, so a click there would choose the paddock.
    await pumpRouted(
      tester,
      repository: repo,
      location: '/map?property=$property',
      width: 1300,
    );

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
      find.descendant(
        of: card,
        matching: find.text('40 Calves (Beef) · under 6 months'),
      ),
      findsOneWidget,
    );

    await mouse.moveTo(offEveryShape(tester));
    await tester.pump();
    expect(card, findsNothing);
  });

  group('The pin', () {
    final pin = find.byKey(const ValueKey('pin'));

    Future<TestGesture> mouseAt(WidgetTester tester, Offset at) async {
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(at);
      await tester.pump();
      return mouse;
    }

    /// Whether [card] sits just above [at], reaching down to it.
    void pointsAt(Rect card, Offset at) {
      expect(card.left, lessThan(at.dx));
      expect(card.right, greaterThan(at.dx));
      expect(card.bottom, lessThan(at.dy));
      expect(card.bottom, greaterThan(at.dy - 40));
    }

    testPage('stays on the paddock, not the pointer', (tester) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?property=$property',
        width: 1300,
      );
      final mouse = await mouseAt(
        tester,
        onScreen(tester, northFlatMiddle) + const Offset(-120, 20),
      );
      expect(
        find.descendant(of: pin, matching: find.text('North Flat')),
        findsOneWidget,
      );
      final first = tester.getRect(pin);
      pointsAt(first, onScreen(tester, northFlatMiddle));

      await mouse.moveTo(
        onScreen(tester, northFlatMiddle) + const Offset(150, 30),
      );
      await tester.pump();
      expect(tester.getRect(pin), first);
    });

    testPage('goes with the paddock as the map moves', (tester) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?property=$property',
        width: 1300,
      );
      await mouseAt(tester, onScreen(tester, northFlatMiddle));
      final first = tester.getRect(pin);

      await tester.dragFrom(
        onScreen(tester, propertyOnly),
        const Offset(-80, 60),
      );
      await settle(tester);

      expect(tester.getRect(pin), isNot(first));
      pointsAt(tester.getRect(pin), onScreen(tester, northFlatMiddle));
    });

    testPage('points at a property\'s name above it', (tester) async {
      await pumpRouted(tester, repository: repo, location: '/map', width: 1300);
      await mouseAt(tester, onScreen(tester, northFlatMiddle));
      expect(
        find.descendant(of: pin, matching: find.text('PIC QABC1234')),
        findsOneWidget,
      );

      final name = tester.getRect(
        find
            .ancestor(
              of: find.text('Riverbend Downs · 40 head'),
              matching: find.byType(Material),
            )
            .first,
      );
      final card = tester.getRect(pin);
      expect(card.left, lessThan(name.center.dx));
      expect(card.right, greaterThan(name.center.dx));
      // Too near the top for above, so below.
      expect(card.top, greaterThan(name.bottom));
      expect(card.top, lessThan(name.bottom + 20));
    });

    testPage('with the label out of sight, points at what is in sight', (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?property=$property',
        width: 1300,
      );
      final map = tester.getRect(find.byType(FlutterMap));
      // North Flat's middle off the west edge, its east end still in sight.
      await tester.dragFrom(
        onScreen(tester, propertyOnly),
        Offset(map.left - onScreen(tester, northFlatMiddle).dx - 100, 0),
      );
      await settle(tester);
      expect(map.contains(onScreen(tester, northFlatMiddle)), isFalse);

      final east = onScreen(tester, LatLng(_south + 0.015, _west + 0.019));
      expect(map.contains(east), isTrue);
      await mouseAt(tester, east);

      final card = tester.getRect(pin);
      expect(
        map.contains(card.topLeft) && map.contains(card.bottomRight),
        isTrue,
      );
      expect(card.right, lessThan(east.dx + 280));
    });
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

  for (final width in [360.0, 1300.0]) {
    testPage("a paddock's details record a movement from it at $width dp", (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat',
        width: width,
      );

      final record = find.widgetWithText(OutlinedButton, 'Record movement');
      await tester.ensureVisible(record);
      await tester.pump();
      await tester.tap(record);
      await settle(tester);

      final form = find.byType(FormDialog);
      expect(form, findsOneWidget);
      expect(
        find.descendant(of: form, matching: find.text('Record movement')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: form, matching: find.text('North Flat')),
        findsOneWidget,
      );
    });
  }

  testPage("a property's details have no movement to record", (tester) async {
    await pumpRouted(
      tester,
      repository: repo,
      location: '/map?property=$property',
      width: 1300,
    );
    expect(find.text('Open property'), findsOneWidget);
    expect(find.text('Record movement'), findsNothing);
  });

  group('Dragging a mob', () {
    final calves = find.text('Calves (Beef) · under 6 months');

    /// Drags North Flat's calves by [kind] to [to] on the map, checking what
    /// the card says on the way, and lets go.
    Future<void> dragCalves(
      WidgetTester tester,
      Offset to, {
      PointerDeviceKind kind = PointerDeviceKind.mouse,
      String? cardSays,
    }) async {
      final from = tester.getCenter(calves.first);
      final gesture = await tester.startGesture(from, kind: kind);
      if (kind != PointerDeviceKind.mouse) {
        await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      }
      await gesture.moveBy(const Offset(0, -4));
      // Long enough for a sheet to step out of the way.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      for (var i = 1; i <= 10; i++) {
        await gesture.moveTo(Offset.lerp(from, to, i / 10)!);
        await tester.pump();
      }
      if (cardSays != null) expect(find.text(cardSays), findsOneWidget);
      await gesture.up();
      await settle(tester);
    }

    testPage('onto another paddock opens its move, filled in', (tester) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat',
        width: 1300,
      );

      await dragCalves(
        tester,
        onScreen(tester, creekMiddle),
        cardSays: 'Move to Creek',
      );

      final form = find.byType(FormDialog);
      expect(form, findsOneWidget);
      Finder inForm(String text) =>
          find.descendant(of: form, matching: find.text(text));
      expect(inForm('North Flat'), findsOneWidget);
      expect(inForm('Creek'), findsOneWidget);
      expect(
        find.descendant(of: form, matching: find.textContaining('Calves')),
        findsWidgets,
      );
      expect(
        find.descendant(
          of: form,
          matching: find.widgetWithText(TextField, '40'),
        ),
        findsOneWidget,
      );
    });

    testPage('onto its own paddock, or off every paddock, opens nothing', (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat',
        width: 1300,
      );

      for (final to in [
        onScreen(tester, northFlatMiddle),
        onScreen(tester, propertyOnly),
      ]) {
        await dragCalves(
          tester,
          to,
          cardSays: 'Drop on another paddock in Riverbend Downs',
        );
        expect(find.byType(FormDialog), findsNothing);
      }
    });

    testPage("on a phone the sheet steps down to the map's paddocks", (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat',
        width: 360,
      );
      // The mobs are below the sheet's first stop, and above them the
      // sheet covers Creek.
      await tester.tap(find.bySemanticsLabel('Resize details'));
      await settle(tester);
      final creekAt = onScreen(tester, creekMiddle);

      await dragCalves(
        tester,
        creekAt,
        kind: PointerDeviceKind.touch,
        cardSays: 'Move to Creek',
      );

      final form = find.byType(FormDialog);
      expect(form, findsOneWidget);
      expect(
        find.descendant(of: form, matching: find.text('Creek')),
        findsOneWidget,
      );
    });

    testPage('on a phone the sheet comes back once the mob is let go', (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat',
        width: 360,
      );
      await tester.tap(find.bySemanticsLabel('Resize details'));
      await settle(tester);
      final raised = tester.getTopLeft(calves.first);

      await dragCalves(tester, offEveryShape(tester));

      expect(find.byType(FormDialog), findsNothing);
      expect(tester.getTopLeft(calves.first), raised);
    });

    testPage("a mob's Move… is the way there without dragging", (tester) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat',
        width: 1300,
      );

      // A button, so the keys reach it as they reach every other.
      final menu = find.byTooltip('Actions for Calves (Beef) · under 6 months');
      Focus.of(
        tester.element(
          find.descendant(of: menu, matching: find.byIcon(Icons.more_vert)),
        ),
      ).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      await tester.tap(find.text('Move…'));
      await settle(tester);

      final form = find.byType(FormDialog);
      expect(form, findsOneWidget);
      expect(
        find.descendant(of: form, matching: find.text('North Flat')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: form,
          matching: find.widgetWithText(TextField, '40'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: form, matching: find.text('Creek')),
        findsNothing,
      );
    });

    testPage('a swipe scrolls rather than drags; a long press drags', (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat',
        width: 1300,
      );

      final from = tester.getCenter(calves.first);
      final swipe = await tester.startGesture(from);
      await swipe.moveBy(const Offset(0, -60));
      await tester.pump();
      expect(find.textContaining('Drop on another paddock'), findsNothing);
      await swipe.up();
      await settle(tester);

      await dragCalves(
        tester,
        onScreen(tester, creekMiddle),
        kind: PointerDeviceKind.touch,
        cardSays: 'Move to Creek',
      );
      expect(find.byType(FormDialog), findsOneWidget);
    });
  });

  testPage('choosing something undrawn leaves the camera where it is', (
    tester,
  ) async {
    // A drawn property across the country, so everything spans Australia.
    final faraway = await repo.createProperty('Faraway');
    await repo.setPropertyBoundary(
      faraway,
      Boundary(const [
        LatLng(-31, 116),
        LatLng(-31, 116.01),
        LatLng(-30.99, 116),
      ]),
    );
    final bare = await repo.createProperty('Bare Hill');
    final router = await pumpRouted(
      tester,
      repository: repo,
      location: '/map?paddock=$northFlat',
      width: 1300,
    );
    MapCamera camera() =>
        MapCamera.of(tester.element(find.byType(PolygonLayer<MapItem>)));
    final before = camera();

    router.go(mapLocation(propertyId: bare));
    await settle(tester);
    expect(find.text('Bare Hill'), findsWidgets);
    expect(camera().center, before.center);
    expect(camera().zoom, before.zoom);

    // An undrawn paddock goes to its property, where it will be drawn.
    router.go(mapLocation(paddockId: houseYards));
    await settle(tester);
    expect(camera().center.latitude, closeTo(_south + 0.01, 0.001));
    expect(camera().center.longitude, closeTo(_west + 0.01, 0.001));
  });

  testPage('a drawn paddock offers Show on map, and an undrawn one Draw', (
    tester,
  ) async {
    final router = await pumpRouted(
      tester,
      repository: repo,
      location: paddockPath(property, houseYards),
    );
    expect(find.text('Show on map'), findsNothing);
    await tester.tap(find.text('Draw on map'));
    await settle(tester);
    expect(find.text('Drawing House Yards'), findsOneWidget);
    expect(location(router), '/map');

    router.go(paddockPath(property, northFlat));
    await settle(tester);
    await tester.tap(find.text('Show on map'));
    await settle(tester);

    expect(chosenOn(tester), PaddockItem(northFlat));
    expect(location(router), '/map');
  });

  testPage('a property with shapes offers Show on map', (tester) async {
    final router = await pumpRouted(
      tester,
      repository: repo,
      location: propertyPath(property),
    );

    await tester.tap(find.byTooltip('Show on map'));
    await settle(tester);

    expect(chosenOn(tester), PropertyItem(property));
    expect(location(router), '/map');
  });

  testPage('switches to streets from Layers, and keeps it', (tester) async {
    await pumpRouted(tester, repository: repo, location: '/map', width: 1300);
    expect(MapBase.of(repo.settings), MapBase.satellite);

    await tester.tap(find.byTooltip('Layers'));
    await settle(tester);
    await tester.tap(find.text('Streets'));
    await settle(tester);

    expect(MapBase.of(repo.settings), MapBase.streets);
  });

  testPage('place names over satellite can be turned off, and stay off', (
    tester,
  ) async {
    await pumpRouted(tester, repository: repo, location: '/map', width: 1300);

    await tester.tap(find.byTooltip('Layers'));
    await settle(tester);
    await tester.tap(find.text('Place names'));
    await settle(tester);

    expect(MapBase.placeNamesOf(repo.settings), isFalse);
    expect(MapBase.satellite.layers(placeNames: false), hasLength(1));
  });

  group('Full screen', () {
    /// The system UI modes asked for, in order.
    List<String> recordSystemUi(WidgetTester tester) {
      final modes = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          switch (call.method) {
            case 'SystemChrome.setEnabledSystemUIMode':
              modes.add(call.arguments as String);
            case 'SystemChrome.setEnabledSystemUIOverlays':
              modes.add('bars shown');
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      return modes;
    }

    for (final (width, navigation) in [
      (360.0, NavigationBar),
      (1300.0, NavigationRail),
    ]) {
      testPage('puts the navigation away at $width dp, keeping the map', (
        tester,
      ) async {
        final modes = recordSystemUi(tester);
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map?paddock=$northFlat',
          width: width,
        );
        final rail = width > 840
            ? find.text('Activity')
            : find.byType(navigation);
        expect(rail, findsWidgets);

        await tester.tap(find.byTooltip('Full screen'));
        await settle(tester);

        expect(rail, findsNothing);
        expect(chosenOn(tester), PaddockItem(northFlat));
        expect(modes, ['SystemUiMode.immersiveSticky']);
        // From the window's edge.
        expect(tester.getTopLeft(find.byType(FlutterMap)).dx, 0);

        await tester.tap(find.byTooltip('Exit full screen (Esc)'));
        await settle(tester);
        expect(rail, findsWidgets);
        expect(chosenOn(tester), PaddockItem(northFlat));
        expect(modes, ['SystemUiMode.immersiveSticky', 'bars shown']);
      });
    }

    testPage('Esc leaves it', (tester) async {
      recordSystemUi(tester);
      await pumpRouted(tester, repository: repo, location: '/map', width: 1300);
      await tester.tap(find.byTooltip('Full screen'));
      await settle(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);

      expect(find.byTooltip('Full screen'), findsOneWidget);
      expect(find.text('Activity'), findsOneWidget);
    });

    testPage('back clears what is chosen, then leaves it', (tester) async {
      recordSystemUi(tester);
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat',
        width: 360,
      );
      await tester.tap(find.byTooltip('Full screen'));
      await settle(tester);

      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(chosenOn(tester), isNull);
      expect(find.byType(NavigationBar), findsNothing);

      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(MapPage), findsOneWidget);
    });

    testPage('leaving the map by a link gives the screen back', (tester) async {
      final modes = recordSystemUi(tester);
      final router = await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat',
        width: 1300,
      );
      await tester.tap(find.byTooltip('Full screen'));
      await settle(tester);

      await tester.tap(find.text('Open paddock'));
      await settle(tester);

      expect(location(router), paddockPath(property, northFlat));
      expect(find.text('Activity'), findsOneWidget);
      expect(modes.last, 'bars shown');
    });
  });

  group('Colour by', () {
    Polygon<MapItem> shapeOf(WidgetTester tester, String paddock) => tester
        .widget<PolygonLayer<MapItem>>(find.byType(PolygonLayer<MapItem>))
        .polygons
        .singleWhere((p) => p.hitValue == PaddockItem(paddock));

    testPage('head, chosen under Layers, kept, with a legend', (tester) async {
      await pumpRouted(tester, repository: repo, location: '/map', width: 1300);
      expect(find.byType(MapLegend), findsNothing);
      final before = shapeOf(tester, northFlat).color;

      await tester.tap(find.byTooltip('Layers'));
      await settle(tester);
      await tester.tap(find.text('Head'));
      await settle(tester);

      expect(ColourBy.of(repo.settings), ColourBy.head);
      expect(find.byType(MapLegend), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(MapLegend),
          matching: find.text('31 to 40'),
        ),
        findsOneWidget,
      );
      expect(shapeOf(tester, northFlat).color, isNot(before));

      // A tap folds it to its title.
      await tester.tap(find.byType(MapLegend));
      await settle(tester);
      expect(find.text('31 to 40'), findsNothing);
      expect(find.text('Head'), findsOneWidget);
    });

    testPage("animal names each paddock's head by it", (tester) async {
      await ColourBy.animal.keep(repo.settings);
      await pumpRouted(tester, repository: repo, location: '/map', width: 1300);
      await settle(tester);

      expect(shapeOf(tester, northFlat).label, 'North Flat\n40 cattle');
      expect(
        find.descendant(
          of: find.byType(MapLegend),
          matching: find.text('Cattle'),
        ),
        findsOneWidget,
      );
    });

    testPage('the legend goes while a boundary is drawn', (tester) async {
      await ColourBy.head.keep(repo.settings);
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat&draw=1',
        width: 1300,
      );

      expect(find.byType(MapLegend), findsNothing);
    });
  });

  testPage('satellite has place names over it, and streets its own', (
    tester,
  ) async {
    expect(MapBase.satellite.layers(), hasLength(2));
    expect(MapBase.streets.layers(), hasLength(1));
  });

  testPage("says when the tile server can't be reached, until it can", (
    tester,
  ) async {
    final tiles = TileClient(MockClient((_) async => Response('', 200)));
    addTearDown(tiles.close);
    await pumpRouted(
      tester,
      repository: repo,
      location: '/map',
      width: 1300,
      mapServices: MapServices(tiles: false, tileClient: tiles),
    );
    const notice = 'Offline: showing imagery already seen';
    expect(find.text(notice), findsNothing);

    tiles.offline.value = true;
    await tester.pump();
    expect(find.text(notice), findsOneWidget);

    tiles.offline.value = false;
    await tester.pump();
    expect(find.text(notice), findsNothing);
  });

  group('On a phone', () {
    testPage("details sit in a sheet that keeps the map's credit clear", (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat',
        width: 360,
      );
      final sheet = find.byType(DraggableScrollableSheet);
      expect(sheet, findsOneWidget);
      double sheetTop() => tester
          .getTopLeft(
            find.descendant(of: sheet, matching: find.byType(Material)).first,
          )
          .dy;
      double scaleBottom() => tester.getBottomLeft(find.byType(Scalebar)).dy;

      final peek = sheetTop();
      expect(scaleBottom(), lessThanOrEqualTo(peek + 0.5));
      expect(find.text('North Flat'), findsWidgets);

      // A tap on its top goes up a step, to the map's whole height.
      await tester.tap(find.bySemanticsLabel('Resize details'));
      await settle(tester);
      expect(sheetTop(), lessThan(peek));
      expect(scaleBottom(), lessThanOrEqualTo(sheetTop() + 0.5));

      // And a drag down takes it to its heading alone.
      await tester.drag(
        find.bySemanticsLabel('Resize details'),
        const Offset(0, 1000),
      );
      await settle(tester);
      expect(sheetTop(), greaterThan(peek));
      final heading = tester.getRect(find.byType(DraggableScrollableSheet));
      for (final line in ['North Flat', 'Riverbend Downs']) {
        final shown = find.descendant(of: sheet, matching: find.text(line));
        expect(
          tester.getBottomLeft(shown).dy,
          lessThanOrEqualTo(heading.bottom),
          reason: '$line in the heading',
        );
      }
      final facts = find.descendant(
        of: sheet,
        matching: find.textContaining(' head'),
      );
      expect(
        tester.getBottomLeft(facts.first).dy,
        lessThanOrEqualTo(heading.bottom),
      );
    });

    testPage('the keys reach the sheet\'s top and step it', (tester) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat',
        width: 360,
      );
      double sheetTop() => tester
          .getTopLeft(
            find
                .descendant(
                  of: find.byType(DraggableScrollableSheet),
                  matching: find.byType(Material),
                )
                .first,
          )
          .dy;
      bool ringed() =>
          (tester
                      .widget<DecoratedBox>(
                        find.byKey(const ValueKey('grabber')),
                      )
                      .decoration
                  as BoxDecoration)
              .border !=
          null;

      expect(ringed(), isFalse);
      for (var i = 0; i < 30 && !ringed(); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(ringed(), isTrue);

      final start = sheetTop();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await settle(tester);
      final whole = sheetTop();
      expect(whole, lessThan(start));

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await settle(tester);
      expect(sheetTop(), closeTo(start, 1));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await settle(tester);
      final heading = sheetTop();
      expect(heading, greaterThan(start));
      // Already as low as it goes.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await settle(tester);
      expect(sheetTop(), closeTo(heading, 1));

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await settle(tester);
      expect(sheetTop(), closeTo(start, 1));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(sheetTop(), closeTo(whole, 1));
      expect(ringed(), isTrue);
    });

    testPage('a legend rides above the sheet', (tester) async {
      await ColourBy.rested.keep(repo.settings);
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat',
        width: 360,
      );

      expect(tester.takeException(), isNull);
      final sheetTop = tester
          .getTopLeft(
            find
                .descendant(
                  of: find.byType(DraggableScrollableSheet),
                  matching: find.byType(Material),
                )
                .first,
          )
          .dy;
      final legend = tester.getRect(find.byType(MapLegend));
      expect(legend.bottom, lessThanOrEqualTo(sheetTop));
      expect(
        legend.top,
        greaterThanOrEqualTo(tester.getTopLeft(find.byType(FlutterMap)).dy),
      );
    });

    testPage('nothing chosen, there is no sheet', (tester) async {
      await pumpRouted(tester, repository: repo, location: '/map', width: 360);

      expect(find.byType(DraggableScrollableSheet), findsNothing);
    });
  });

  group('Find a paddock or place', () {
    final field = find.widgetWithText(TextField, 'Find a paddock or place');

    testPage('finds the farm as it is typed, before any place is asked for', (
      tester,
    ) async {
      final places = _NoPlaces();
      final router = await pumpRouted(
        tester,
        repository: repo,
        location: '/map',
        width: 1300,
        mapServices: MapServices(tiles: false, places: places),
      );

      await tester.tap(field);
      await tester.enterText(field, 'flat north');
      await drain(tester);
      expect(places.asked, isEmpty);
      final result = find.ancestor(
        of: find.text('Riverbend Downs · 40 head'),
        matching: find.byType(ListTile),
      );
      expect(result, findsOneWidget);

      await tester.tap(result);
      await settle(tester);
      expect(chosenOn(tester), PaddockItem(northFlat));
      expect(location(router), '/map');
      // The property's label on the map reads the same; the result is gone.
      expect(result, findsNothing);
    });

    testPage('lists the whole farm before anything is typed', (tester) async {
      final places = _NoPlaces();
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map',
        width: 1300,
        mapServices: MapServices(tiles: false, places: places),
      );
      // The map's own label for the property reads the same as its paddock.
      Finder listed(String subtitle) => find.descendant(
        of: find.byType(PlaceFinder),
        matching: find.text(subtitle),
      );

      await tester.tap(field);
      await drain(tester);
      expect(places.asked, isEmpty);
      // Each property, then its paddocks.
      expect(listed('Property · PIC QABC1234'), findsOneWidget);
      expect(listed('Riverbend Downs · 40 head'), findsOneWidget);
      expect(listed('Riverbend Downs · 0 head'), findsNWidgets(2));
      expect(
        tester.getTopLeft(listed('Property · PIC QABC1234')).dy,
        lessThan(tester.getTopLeft(listed('Riverbend Downs · 40 head')).dy),
      );

      await tester.tap(listed('Riverbend Downs · 40 head'));
      await settle(tester);
      expect(chosenOn(tester), PaddockItem(northFlat));
      expect(listed('Property · PIC QABC1234'), findsNothing);
    });

    testPage('groups the thousands in every head count', (tester) async {
      await repo.record(
        kind: MovementKind.intake,
        head: 1960,
        toPaddockId: northFlat,
        toClassId: 'calves',
      );
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat',
        width: 1300,
        mapServices: MapServices(tiles: false, places: _NoPlaces()),
      );

      // The panel's figures and its mob, and the label on the map.
      expect(find.textContaining('2,000 head'), findsWidgets);
      expect(
        find.descendant(
          of: find.byType(MapDetails),
          matching: find.text('2,000'),
        ),
        findsOneWidget,
      );
      await tester.tap(field);
      await drain(tester);
      expect(
        find.descendant(
          of: find.byType(PlaceFinder),
          matching: find.text('Riverbend Downs · 2,000 head'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('2000'), findsNothing);
    });

    testPage('a click on one of the farm takes it, though it moves the focus', (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map',
        width: 1300,
        mapServices: MapServices(tiles: false, places: _NoPlaces()),
      );
      await tester.tap(field);
      await tester.enterText(field, 'cre');
      await drain(tester);

      // A press outside the field takes its focus, on the web and the
      // desktop, and a frame passes before the click lands.
      final click = await tester.startGesture(
        tester.getCenter(
          find.descendant(
            of: find.byType(PlaceFinder),
            matching: find.text('Creek'),
          ),
        ),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(milliseconds: 80));
      await click.up();
      await settle(tester);
      expect(chosenOn(tester), PaddockItem(creek));
    });

    testPage('Tab reaches the farm in the results, and Enter takes it', (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map',
        width: 1300,
        mapServices: MapServices(tiles: false, places: _NoPlaces()),
      );
      final result = find.descendant(
        of: find.byType(PlaceFinder),
        matching: find.text('Creek'),
      );
      await tester.tap(field);
      await tester.enterText(field, 'cre');
      await drain(tester);
      expect(result, findsOneWidget);

      // Past the field's clear button, and the results stay.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await drain(tester);
      expect(result, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await drain(tester);
      expect(Focus.of(tester.element(result)).hasPrimaryFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(chosenOn(tester), PaddockItem(creek));
      expect(result, findsNothing);
    });

    testPage('the arrow keys go through the results for Enter to take', (
      tester,
    ) async {
      final places = _OnePlace();
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map',
        width: 1300,
        mapServices: MapServices(tiles: false, places: places),
      );
      bool lit(String name) => tester
          .widget<ListTile>(
            find.ancestor(
              of: find.descendant(
                of: find.byType(PlaceFinder),
                matching: find.text(name),
              ),
              matching: find.byType(ListTile),
            ),
          )
          .selected;

      await tester.tap(field);
      await tester.enterText(field, 'cre');
      await drain(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await drain(tester);
      expect(lit('Creek'), isTrue);

      // Up from the first is back to what is typed, which Enter searches.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await drain(tester);
      expect(lit('Creek'), isFalse);
      // Enter from a keyboard leaves the focus, and the farm, where they are.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await drain(tester);
      expect(places.asked, ['cre']);
      expect(lit('Creek'), isFalse);
      expect(lit('Wagga Wagga'), isFalse);

      // Past the farm to the place found, and no further.
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      }
      await drain(tester);
      expect(lit('Creek'), isFalse);
      expect(lit('Wagga Wagga'), isTrue);

      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      expect(places.asked, ['cre']);
      expect(find.text('Wagga Wagga'), findsNothing);
    });

    testPage('finds a property by its PIC', (tester) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map',
        width: 1300,
        mapServices: MapServices(tiles: false, places: _NoPlaces()),
      );

      await tester.tap(field);
      await tester.enterText(field, 'qabc');
      await drain(tester);

      expect(find.text('Property · PIC QABC1234'), findsOneWidget);
    });
  });

  group('Camera', () {
    MapCamera camera(WidgetTester tester) =>
        MapCamera.of(tester.element(find.byType(PolygonLayer<MapItem>)));

    testPage('the arrows step the map, a little with Shift, and + and − zoom', (
      tester,
    ) async {
      await pumpRouted(tester, repository: repo, location: '/map', width: 1300);
      final start = camera(tester);
      final middle = start.latLngToScreenOffset(start.center);
      // Where what was in the middle has gone.
      Offset gone() =>
          camera(tester).latLngToScreenOffset(start.center) - middle;

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await settle(tester);
      expect(gone().dx, closeTo(-64, 0.5));
      expect(gone().dy, closeTo(0, 0.5));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await settle(tester);
      expect(gone().dy, closeTo(-4, 0.5));

      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
      await settle(tester);
      expect(camera(tester).zoom, closeTo(start.zoom + 1, 1e-9));
      await tester.sendKeyEvent(LogicalKeyboardKey.minus);
      await settle(tester);
      expect(camera(tester).zoom, closeTo(start.zoom, 1e-9));
    });

    testPage("the map's buttons are ringed while they have the focus", (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map',
        width: 1300,
        mapServices: MapServices(tiles: false, places: _NoPlaces()),
      );

      /// The outline of the button [tip] names.
      BorderSide outline(String tip) =>
          (tester
                      .widget<Material>(
                        find
                            .ancestor(
                              of: find.byTooltip(tip),
                              matching: find.byType(Material),
                            )
                            .first,
                      )
                      .shape!
                  as OutlinedBorder)
              .side;

      expect(outline('Zoom in'), BorderSide.none);
      for (var i = 0; i < 10 && outline('Zoom in') == BorderSide.none; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(outline('Zoom in').width, 2);
      expect(outline('Zoom out'), BorderSide.none);
      expect(outline('Add'), BorderSide.none);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(outline('Zoom in'), BorderSide.none);
      expect(outline('Zoom out').width, 2);
    });

    testPage('drawing or measuring leaves the camera where it is', (
      tester,
    ) async {
      await pumpRouted(tester, repository: repo, location: '/map', width: 1300);
      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await settle(tester);
      final before = camera(tester);

      await tester.tap(find.byTooltip('Measure'));
      await settle(tester);
      expect(camera(tester).zoom, closeTo(before.zoom, 1e-9));
      expect(camera(tester).center, before.center);

      await tester.tap(find.byTooltip('Stop measuring'));
      await settle(tester);
      expect(camera(tester).zoom, closeTo(before.zoom, 1e-9));
      expect(camera(tester).center, before.center);

      await add(tester, 'New property');
      expect(camera(tester).zoom, closeTo(before.zoom, 1e-9));
      expect(camera(tester).center, before.center);
    });

    testPage('the map shows its focus once a key moves it, not a click', (
      tester,
    ) async {
      await pumpRouted(tester, repository: repo, location: '/map', width: 1300);
      final ring = find.byKey(const ValueKey('map focus'));
      expect(ring, findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await settle(tester);
      expect(ring, findsOneWidget);

      await tester.tapAt(offEveryShape(tester));
      await drain(tester);
      expect(ring, findsNothing);
    });

    testPage("the map's keys are left to a field being typed in", (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map',
        width: 1300,
        mapServices: MapServices(tiles: false, places: _NoPlaces()),
      );
      await tester.tap(
        find.widgetWithText(TextField, 'Find a paddock or place'),
      );
      await drain(tester);
      final start = camera(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await settle(tester);
      expect(camera(tester).zoom, start.zoom);
      expect(camera(tester).center, start.center);
    });

    // Where Tab goes from the map, round to it again: each place named once
    // however many stops it holds, in the order they're reached.
    Future<List<String>> tabCycle(WidgetTester tester) async {
      final map = tester.getRect(find.byType(FlutterMap));
      String place() {
        final focused = FocusManager.instance.primaryFocus!;
        if (find
            .descendant(
              of: find.byElementPredicate((e) => e == focused.context),
              matching: find.text('Skip to content'),
            )
            .evaluate()
            .isNotEmpty) {
          return 'skip';
        }
        final at = focused.rect;
        if (at.right <= map.left) return 'rail';
        if (at.left >= map.right) return 'panel';
        if (at.bottom <= map.top) return 'banner';
        return 'map';
      }

      expect(place(), 'map');
      final cycle = ['map'];
      for (var i = 0; i < 60; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        if (FocusManager.instance.primaryFocus!.debugLabel == 'Map') {
          return cycle;
        }
        if (cycle.last != place()) cycle.add(place());
      }
      fail('Tab never came back to the map');
    }

    testPage('Tab goes through what is on the map before the panel', (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?property=$property',
        width: 1300,
        mapServices: MapServices(tiles: false, places: _NoPlaces()),
      );
      expect(await tabCycle(tester), ['map', 'panel', 'skip', 'rail']);
    });

    testPage('Tab goes through the banner, map and panel while drawing', (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat&draw=1',
        width: 1300,
      );
      await drain(tester);
      expect(await tabCycle(tester), [
        'map',
        'panel',
        'skip',
        'rail',
        'banner',
      ]);
    });

    testPage('zooms glide, and quick presses add up', (tester) async {
      await pumpRouted(tester, repository: repo, location: '/map', width: 1300);
      final start = camera(tester).zoom;

      await tester.tap(find.byTooltip('Zoom in'));
      // The glide's first frame, then a while into it.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final partway = camera(tester).zoom;
      expect(partway, greaterThan(start));
      expect(partway, lessThan(start + 1));

      await tester.tap(find.byTooltip('Zoom in'));
      await settle(tester);
      expect(camera(tester).zoom, closeTo(start + 2, 1e-9));
    });

    testPage('a drag takes over from a glide', (tester) async {
      await pumpRouted(tester, repository: repo, location: '/map', width: 1300);
      final start = camera(tester).zoom;

      await tester.tap(find.byTooltip('Zoom in'));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.drag(find.byType(FlutterMap), const Offset(80, 0));
      await settle(tester);

      expect(camera(tester).zoom, lessThan(start + 1));
    });

    testPage('cuts instead of gliding when the platform asks for less motion', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await pumpRouted(tester, repository: repo, location: '/map', width: 1300);
      final start = camera(tester).zoom;

      await tester.tap(find.byTooltip('Zoom in'));
      await tester.pump();

      expect(camera(tester).zoom, closeTo(start + 1, 1e-9));
    });

    testPage('shows a scale', (tester) async {
      await pumpRouted(tester, repository: repo, location: '/map', width: 1300);

      expect(find.byType(Scalebar), findsOneWidget);
    });

    testPage("a paddock's label drops its head, then its name, as it shrinks", (
      tester,
    ) async {
      // A strip four times as wide as it is tall, so there is a zoom where
      // its name fits and a second line doesn't.
      final lane = await repo.createPaddock(
        property,
        'Lane',
        boundary: _rectangle(0.002, 0.01, 0.002, 0.009),
      );
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$lane',
        width: 1300,
      );
      final controller = MapController.of(
        tester.element(find.byType(PolygonLayer<MapItem>)),
      );
      String? label() => tester
          .widget<PolygonLayer<MapItem>>(find.byType(PolygonLayer<MapItem>))
          .polygons
          .singleWhere((p) => p.hitValue == PaddockItem(lane))
          .label;

      expect(label(), 'Lane\n0 head');
      final seen = <String?>[];
      for (var zoom = camera(tester).zoom; zoom > 8; zoom -= 0.25) {
        controller.move(camera(tester).center, zoom);
        await tester.pump();
        if (seen.isEmpty || seen.last != label()) seen.add(label());
      }

      expect(seen, ['Lane\n0 head', 'Lane', null]);
    });
  });

  group('Choosing from the keys', () {
    Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await settle(tester);
    }

    MapCamera camera(WidgetTester tester) =>
        MapCamera.of(tester.element(find.byType(PolygonLayer<MapItem>)));

    final pin = find.byKey(const ValueKey('pin'));

    testPage('] and [ step through every shape, each brought under the '
        'crosshair', (tester) async {
      await pumpRouted(tester, repository: repo, location: '/map', width: 1300);

      // Each property, then its drawn paddocks: House Yards has no shape.
      final seen = <MapItem?>[];
      for (var i = 0; i < 4; i++) {
        await press(tester, LogicalKeyboardKey.bracketRight);
        seen.add(chosenOn(tester));
      }
      expect(seen, [
        PropertyItem(property),
        PaddockItem(creek),
        PaddockItem(northFlat),
        PropertyItem(property),
      ]);

      await press(tester, LogicalKeyboardKey.bracketLeft);
      expect(chosenOn(tester), PaddockItem(northFlat));
      // On a chosen paddock, Space would take its property, as a click
      // would, and the card says so.
      expect(
        find.descendant(of: pin, matching: find.text('Riverbend Downs')),
        findsOneWidget,
      );
    });

    for (final width in [360.0, 1300.0]) {
      testPage('Space and Enter choose under the crosshair as a tap would at '
          '$width dp', (tester) async {
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map',
          width: width,
        );
        await press(tester, LogicalKeyboardKey.bracketRight);
        await press(tester, LogicalKeyboardKey.bracketRight);
        expect(chosenOn(tester), PaddockItem(creek));

        // A second tap on a chosen paddock takes its property, and a third
        // the paddock again.
        await press(tester, LogicalKeyboardKey.space);
        expect(chosenOn(tester), PropertyItem(property));
        await press(tester, LogicalKeyboardKey.enter);
        expect(chosenOn(tester), PaddockItem(creek));

        // Off every shape, it chooses nothing, as a tap there does.
        for (var i = 0; i < 20; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        }
        await settle(tester);
        await press(tester, LogicalKeyboardKey.space);
        expect(chosenOn(tester), isNull);
      });
    }

    testPage('the crosshair and its card show only to the keys', (
      tester,
    ) async {
      await pumpRouted(tester, repository: repo, location: '/map', width: 1300);
      expect(find.byType(AimLayer), findsNothing);

      await press(tester, LogicalKeyboardKey.bracketRight);
      expect(find.byType(AimLayer), findsOneWidget);
      // On the property, Space would take the paddock under it.
      expect(
        find.descendant(of: pin, matching: find.text('Press Space to choose')),
        findsOneWidget,
      );

      await tester.tapAt(offEveryShape(tester));
      await settle(tester);
      expect(find.byType(AimLayer), findsNothing);
      expect(find.text('Press Space to choose'), findsNothing);
    });

    for (final width in [360.0, 1300.0]) {
      testPage('a shape whose middle is outside it is brought in all the same '
          'at $width dp', (tester) async {
        // A C, open to the east, a degree from the rest: the middle of its
        // bounds is in the gap.
        final c = [
          LatLng(_south + 1, _west + 1),
          LatLng(_south + 1, _west + 1.03),
          LatLng(_south + 1.01, _west + 1.03),
          LatLng(_south + 1.01, _west + 1.01),
          LatLng(_south + 1.02, _west + 1.01),
          LatLng(_south + 1.02, _west + 1.03),
          LatLng(_south + 1.03, _west + 1.03),
          LatLng(_south + 1.03, _west + 1),
        ];
        final hook = await repo.createProperty('Hook');
        await repo.setPropertyBoundary(hook, Boundary(c));
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map',
          width: width,
        );

        for (var i = 0; i < 5 && chosenOn(tester) != PropertyItem(hook); i++) {
          await press(tester, LogicalKeyboardKey.bracketRight);
        }
        expect(chosenOn(tester), PropertyItem(hook));
        // On a phone, what the sheet leaves of the map.
        final sheet = find.byType(DraggableScrollableSheet);
        final whole = tester.getRect(find.byType(FlutterMap));
        final seen = sheet.evaluate().isEmpty
            ? whole
            : Rect.fromLTRB(
                whole.left,
                whole.top,
                whole.right,
                tester
                    .getTopLeft(
                      find
                          .descendant(
                            of: sheet,
                            matching: find.byType(Material),
                          )
                          .first,
                    )
                    .dy,
              );
        final aim = camera(tester).screenOffsetToLatLng(
          Offset(whole.width / 2, (seen.bottom - whole.top) / 2),
        );
        final (y, x) = (aim.latitude - _south, aim.longitude - _west);
        expect(
          y > 1 &&
              y < 1.03 &&
              x > 1 &&
              x < 1.03 &&
              !(y > 1.01 && y < 1.02 && x > 1.01),
          isTrue,
          reason: 'the crosshair at $y, $x is in the gap',
        );

        // Where its label would go is right under it.
        final map = camera(tester);
        final label = const PolygonLabelPlacementCalculator.polylabel()(
          Polygon(points: c),
        );
        expect(
          (map.latLngToScreenOffset(label) - map.latLngToScreenOffset(aim))
              .distance,
          lessThan(1),
        );

        // And all of it is in sight around that.
        for (final corner in c) {
          expect(
            seen
                .inflate(1)
                .contains(whole.topLeft + map.latLngToScreenOffset(corner)),
            isTrue,
            reason: '$corner in sight',
          );
        }

        // So Space keeps it, rather than finding nothing there.
        await press(tester, LogicalKeyboardKey.space);
        expect(chosenOn(tester), PropertyItem(hook));
      });
    }
  });

  group('Measure', () {
    for (final width in [360.0, 1300.0]) {
      testPage(
        'a distance, then an area, choosing nothing on the way, at $width dp',
        (tester) async {
          final router = await pumpRouted(
            tester,
            repository: repo,
            location: '/map',
            width: width,
          );
          final panel = find.byType(MeasurePanel);
          Finder reading(String text) =>
              find.descendant(of: panel, matching: find.text(text));

          await tester.tap(find.byTooltip('Measure'));
          await drain(tester);
          expect(reading('Tap the map to measure'), findsOneWidget);

          // Both on North Flat, which a tap would otherwise choose.
          const a = LatLng(_south + 0.015, _west + 0.005);
          const b = LatLng(_south + 0.015, _west + 0.015);
          for (final point in [a, b]) {
            await tester.tapAt(onScreen(tester, point));
            await drain(tester);
          }
          expect(chosenOn(tester), isNull);
          expect(location(router), '/map');
          expect(
            reading(formatLength(Boundary.metresBetween(a, b))),
            findsOneWidget,
          );

          await tester.tap(find.text('Area'));
          await drain(tester);
          expect(reading('Tap at least three points'), findsOneWidget);
          await tester.tapAt(
            onScreen(tester, const LatLng(_south + 0.012, _west + 0.01)),
          );
          await drain(tester);
          expect(
            find.descendant(
              of: panel,
              matching: find.textContaining(' ha · perimeter '),
            ),
            findsOneWidget,
          );

          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await drain(tester);
          expect(panel, findsNothing);
          await tester.tapAt(onScreen(tester, a));
          await settle(tester);
          expect(chosenOn(tester), PropertyItem(property));
          expect(location(router), '/map');
        },
      );
    }

    testPage('is put away when drawing starts', (tester) async {
      await pumpRouted(tester, repository: repo, location: '/map', width: 1300);

      await tester.tap(find.byTooltip('Measure'));
      await drain(tester);
      await add(tester, 'New paddock in Riverbend Downs');

      expect(find.byType(MeasurePanel), findsNothing);
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.straighten),
            )
            .onPressed,
        isNull,
      );
    });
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

  group('Drawing', () {
    /// [dx], [dy] from the middle of the map.
    Offset at(WidgetTester tester, double dx, double dy) =>
        tester.getCenter(find.byType(FlutterMap)) + Offset(dx, dy);

    Future<void> tapMap(WidgetTester tester, double dx, double dy) async {
      await tester.tapAt(at(tester, dx, dy));
      await drain(tester);
    }

    /// A triangle in the property's south-east quarter, which no paddock
    /// covers.
    const clear = [
      LatLng(_south + 0.002, _west + 0.012),
      LatLng(_south + 0.002, _west + 0.018),
      LatLng(_south + 0.008, _west + 0.015),
    ];

    Future<void> tapAt(WidgetTester tester, LatLng at) async {
      await tester.tapAt(onScreen(tester, at));
      await drain(tester);
    }

    FilledButton save(WidgetTester tester) =>
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'));

    Future<Paddock> yards() async =>
        (await repo.paddocksIn(property)).firstWhere((p) => p.id == houseYards);

    group('Area on the map', () {
      /// The area's pill over the map, apart from the panel's line.
      Finder onMap(String area) => find.descendant(
        of: find.byType(FlutterMap),
        matching: find.text(area),
      );

      testPage('shows inside the shape once it closes, in the area unit', (
        tester,
      ) async {
        await repo.settings.setAreaUnit(AreaUnit.acres);
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map?property=$property&draw=new',
          width: 1300,
        );
        await tapAt(tester, clear[0]);
        await tapAt(tester, clear[1]);
        expect(
          find.descendant(
            of: find.byType(FlutterMap),
            matching: find.textContaining(' ac'),
          ),
          findsNothing,
          reason: 'two corners close nothing',
        );

        await tapAt(tester, clear[2]);
        final area = AreaUnit.acres.format(Boundary(clear).hectares);
        expect(onMap(area), findsOneWidget);

        // Within the triangle on the screen.
        final at = tester.getCenter(onMap(area));
        final corners = [for (final c in clear) onScreen(tester, c)];
        expect(
          at.dx,
          inExclusiveRange(
            corners.map((o) => o.dx).reduce(math.min),
            corners.map((o) => o.dx).reduce(math.max),
          ),
        );
        expect(
          at.dy,
          inExclusiveRange(
            corners.map((o) => o.dy).reduce(math.min),
            corners.map((o) => o.dy).reduce(math.max),
          ),
        );
      });

      testPage('goes while edges cross, and while too small to hold it', (
        tester,
      ) async {
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map?property=$property&draw=new',
          width: 1300,
        );
        // A bow tie: the fourth corner crosses the first edge back.
        for (final corner in [
          clear[0],
          clear[2],
          clear[1],
          const LatLng(_south + 0.008, _west + 0.012),
        ]) {
          await tapAt(tester, corner);
        }
        expect(
          find.descendant(
            of: find.byType(FlutterMap),
            matching: find.textContaining(' ha'),
          ),
          findsNothing,
        );

        await tester.tap(find.text('Undo'));
        await drain(tester);
        expect(
          find.descendant(
            of: find.byType(FlutterMap),
            matching: find.textContaining(' ha'),
          ),
          findsOneWidget,
        );

        // Zoomed far out, the triangle is a speck.
        for (var i = 0; i < 6; i++) {
          await tester.tap(find.byTooltip('Zoom out'));
          await settle(tester);
        }
        expect(
          find.descendant(
            of: find.byType(FlutterMap),
            matching: find.textContaining(' ha'),
          ),
          findsNothing,
        );
      });

      testPage('shows while measuring an area too', (tester) async {
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map',
          width: 1300,
        );
        await tester.tap(find.byTooltip('Measure'));
        await settle(tester);
        await tester.tap(find.text('Area'));
        await settle(tester);
        for (final corner in clear) {
          await tapAt(tester, corner);
        }

        expect(
          find.descendant(
            of: find.byType(FlutterMap),
            matching: find.text(
              AreaUnit.hectares.format(Boundary(clear).hectares),
            ),
          ),
          findsOneWidget,
        );
      });
    });

    test(
      'a draft adds after the chosen corner, and undoes a step at a time',
      () {
        final draft = BoundaryDraft(const []);
        addTearDown(draft.dispose);
        const a = LatLng(-26, 148), b = LatLng(-26, 148.1);
        const c = LatLng(-26.1, 148.1), d = LatLng(-26.1, 148);

        draft
          ..add(a)
          ..add(b)
          ..add(d);
        expect(draft.fault, isNull);
        draft
          ..select(1)
          ..add(c);
        expect(draft.corners, [a, b, c, d]);
        expect(draft.selected, 2);

        draft.undo();
        expect(draft.corners, [a, b, d]);
        expect(draft.selected, 1);

        draft.removeSelected();
        expect(draft.corners, [a, d]);
        expect(draft.fault, RingFault.tooFewCorners);

        draft
          ..startMove(0)
          ..move(0, b)
          ..move(0, c);
        expect(draft.corners, [c, d]);
        draft.undo();
        expect(draft.corners, [a, d], reason: 'a whole drag is one step');

        draft.clear();
        expect(draft.corners, isEmpty);
        draft.undo();
        expect(draft.corners, [a, d]);
      },
    );

    for (final width in [360.0, 1300.0]) {
      testPage(
        'three taps make a boundary, saved with its area, at $width dp',
        (tester) async {
          final router = await pumpRouted(
            tester,
            repository: repo,
            location: '/map?paddock=$houseYards&draw=1',
            width: width,
          );

          expect(find.text('Boundary of House Yards'), findsOneWidget);
          expect(find.text('Add at least three corners'), findsOneWidget);
          expect(save(tester).onPressed, isNull);

          await tapAt(tester, clear[0]);
          await tapAt(tester, clear[1]);
          expect(find.bySemanticsLabel('Corner 2'), findsOneWidget);
          expect(find.text('Add at least three corners'), findsOneWidget);
          await tapAt(tester, clear[2]);

          expect(find.text('Add at least three corners'), findsNothing);
          expect(
            find.textContaining('Saving sets its area to'),
            findsOneWidget,
          );
          expect(find.textContaining('(now 5.0 ha)'), findsOneWidget);

          await tester.ensureVisible(find.text('Save'));
          await tester.tap(find.text('Save'));
          await settle(tester);

          final saved = await yards();
          expect(saved.boundary, isNotNull);
          expect(saved.shape!.corners, hasLength(3));
          expect(saved.hectares, isNot(5.0));
          expect(chosenOn(tester), PaddockItem(houseYards));
          expect(location(router), '/map');
          expect(find.text('Redraw boundary'), findsOneWidget);
        },
      );
    }

    testPage(
      'each edge long enough shows its length, and the panel all of them',
      (tester) async {
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map?paddock=$houseYards&draw=1',
          width: 1300,
        );
        final lengths = find.byWidgetPredicate(
          (w) => w is Text && RegExp(r'^[\d.]+ k?m$').hasMatch(w.data ?? ''),
        );

        await tapMap(tester, -60, -60);
        await tapMap(tester, 60, -60);
        expect(lengths, findsOneWidget);
        expect(find.textContaining('Perimeter'), findsNothing);
        await tapMap(tester, 0, 60);
        expect(lengths, findsNWidgets(3));
        expect(find.textContaining('Perimeter '), findsOneWidget);

        // An edge squeezed short on the screen keeps its length to itself.
        await tester.drag(
          find.bySemanticsLabel('Corner 2'),
          const Offset(-90, 0),
        );
        await drain(tester);
        expect(lengths, findsNWidgets(2));
      },
    );

    group('Keys', () {
      Future<void> triangle(WidgetTester tester) async {
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map?paddock=$houseYards&draw=1',
          width: 1300,
        );
        await tapMap(tester, -60, -60);
        await tapMap(tester, 60, -60);
        await tapMap(tester, 0, 60);
      }

      testPage('Ctrl+Z undoes, and Delete removes the chosen corner', (
        tester,
      ) async {
        await triangle(tester);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await drain(tester);
        expect(find.bySemanticsLabel('Corner 3'), findsNothing);
        expect(find.bySemanticsLabel('Corner 2'), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.delete);
        await drain(tester);
        expect(find.bySemanticsLabel('Corner 2'), findsNothing);
      });

      testPage('Enter saves', (tester) async {
        final router = await pumpRouted(
          tester,
          repository: repo,
          location: '/map?paddock=$houseYards&draw=1',
          width: 1300,
        );
        await tapAt(tester, clear[0]);
        await tapAt(tester, clear[1]);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await settle(tester);
        expect(find.byType(DrawBanner), findsOneWidget, reason: 'two corners');

        await tapAt(tester, clear[2]);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await settle(tester);

        expect(chosenOn(tester), PaddockItem(houseYards));
        expect(location(router), '/map');
        expect((await yards()).boundary, isNotNull);
      });

      testPage('Esc asks before discarding', (tester) async {
        await triangle(tester);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await settle(tester);

        expect(find.text('Discard this boundary?'), findsOneWidget);
      });

      Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await settle(tester);
      }

      Offset middle(WidgetTester tester) =>
          tester.getCenter(find.byType(FlutterMap));

      Offset corner(WidgetTester tester, int n) =>
          tester.getCenter(find.bySemanticsLabel('Corner $n'));

      /// From the middle, where North Flat and Creek meet, into the
      /// property's empty south-east quarter, a corner at each turn.
      Future<void> keyedTriangle(WidgetTester tester) async {
        await press(tester, LogicalKeyboardKey.arrowDown);
        await press(tester, LogicalKeyboardKey.arrowRight);
        expect(find.byType(AimLayer), findsOneWidget);
        await press(tester, LogicalKeyboardKey.space);
        expect(
          corner(tester, 1),
          offsetMoreOrLessEquals(middle(tester), epsilon: 1),
        );
        await press(tester, LogicalKeyboardKey.arrowRight);
        await press(tester, LogicalKeyboardKey.space);
        await press(tester, LogicalKeyboardKey.arrowDown);
        await press(tester, LogicalKeyboardKey.space);
        expect(
          corner(tester, 3),
          offsetMoreOrLessEquals(middle(tester), epsilon: 1),
        );
        expect(
          corner(tester, 1),
          offsetMoreOrLessEquals(
            middle(tester) - const Offset(64, 64),
            epsilon: 1,
          ),
        );
      }

      testPage('Space puts a corner at the crosshair, then Enter saves', (
        tester,
      ) async {
        final router = await pumpRouted(
          tester,
          repository: repo,
          location: '/map?paddock=$houseYards&draw=1',
          width: 1300,
        );
        expect(find.byType(AimLayer), findsNothing);

        await keyedTriangle(tester);
        await press(tester, LogicalKeyboardKey.enter);

        expect(location(router), '/map');
        expect((await yards()).shape!.corners, hasLength(3));
      });

      testPage('[ and ] bring a corner under the crosshair, and M moves it', (
        tester,
      ) async {
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map?paddock=$houseYards&draw=1',
          width: 1300,
        );
        await keyedTriangle(tester);

        // From the last, round to the first.
        await press(tester, LogicalKeyboardKey.bracketRight);
        expect(
          corner(tester, 1),
          offsetMoreOrLessEquals(middle(tester), epsilon: 1),
        );
        await press(tester, LogicalKeyboardKey.bracketLeft);
        expect(
          corner(tester, 3),
          offsetMoreOrLessEquals(middle(tester), epsilon: 1),
        );
        await press(tester, LogicalKeyboardKey.bracketRight);

        await press(tester, LogicalKeyboardKey.arrowLeft);
        expect(
          corner(tester, 1),
          offsetMoreOrLessEquals(
            middle(tester) + const Offset(64, 0),
            epsilon: 1,
          ),
        );
        await press(tester, LogicalKeyboardKey.keyM);
        expect(
          corner(tester, 1),
          offsetMoreOrLessEquals(middle(tester), epsilon: 1),
        );

        await press(tester, LogicalKeyboardKey.delete);
        expect(find.bySemanticsLabel('Corner 3'), findsNothing);
      });

      testPage('Space straight after a step puts the corner where it ends', (
        tester,
      ) async {
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map?paddock=$houseYards&draw=1',
          width: 1300,
        );
        await press(tester, LogicalKeyboardKey.arrowDown);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump(const Duration(milliseconds: 20));
        await press(tester, LogicalKeyboardKey.space);

        expect(
          corner(tester, 1),
          offsetMoreOrLessEquals(middle(tester), epsilon: 1),
        );
      });

      testPage('a click puts the crosshair away', (tester) async {
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map?paddock=$houseYards&draw=1',
          width: 1300,
        );
        await press(tester, LogicalKeyboardKey.arrowDown);
        expect(find.byType(AimLayer), findsOneWidget);
        expect(find.textContaining('Space adds a corner'), findsOneWidget);

        await tapAt(tester, clear[0]);
        expect(find.byType(AimLayer), findsNothing);
        expect(find.textContaining('Space adds a corner'), findsNothing);
      });

      testPage('Space measures from the crosshair', (tester) async {
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map',
          width: 1300,
        );
        await tester.tap(find.byTooltip('Measure'));
        await drain(tester);
        expect(find.text('Tap the map to measure'), findsOneWidget);

        await press(tester, LogicalKeyboardKey.arrowDown);
        expect(find.text('Press Space to measure'), findsOneWidget);
        await press(tester, LogicalKeyboardKey.space);
        expect(find.text('Move, then press Space'), findsOneWidget);
        await press(tester, LogicalKeyboardKey.arrowRight);
        await press(tester, LogicalKeyboardKey.space);
        expect(
          find.byWidgetPredicate(
            (w) => w is Text && RegExp(r'^[\d.]+ k?m$').hasMatch(w.data ?? ''),
          ),
          findsWidgets,
        );
      });

      testPage('the keys name themselves on the buttons', (tester) async {
        await triangle(tester);

        expect(find.byTooltip('Ctrl+Z'), findsOneWidget);
        expect(find.byTooltip('Delete'), findsOneWidget);
        expect(find.byTooltip('Esc'), findsOneWidget);
        expect(find.byTooltip('Enter'), findsOneWidget);
      });
    });

    testPage('edges that cross stop it being saved', (tester) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$houseYards&draw=1',
        width: 1300,
      );

      await tapMap(tester, -60, -60);
      await tapMap(tester, 60, 60);
      await tapMap(tester, 60, -60);
      await tapMap(tester, -60, 60);

      expect(find.text('Two of its edges cross'), findsOneWidget);
      expect(save(tester).onPressed, isNull);
      expect(find.textContaining('Saving sets'), findsNothing);

      await tester.tap(find.text('Undo'));
      await drain(tester);
      expect(find.text('Two of its edges cross'), findsNothing);
      expect(save(tester).onPressed, isNotNull);
    });

    testPage('a corner chosen by a tap is the one Delete corner removes', (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$houseYards&draw=1',
        width: 1300,
      );
      await tapMap(tester, -60, -60);
      await tapMap(tester, 60, -60);
      await tapMap(tester, 60, 60);
      await tapMap(tester, -60, 60);

      await tester.tap(find.bySemanticsLabel('Corner 1'));
      await drain(tester);
      await tester.tap(find.text('Delete corner'));
      await drain(tester);

      expect(find.bySemanticsLabel('Corner 4'), findsNothing);
      // What is left is the triangle without the first corner.
      expect(find.text('Add at least three corners'), findsNothing);
    });

    testPage('dragging a corner moves it, and the map stays put', (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$houseYards&draw=1',
        width: 1300,
      );
      await tapMap(tester, -60, -60);
      await tapMap(tester, 60, -60);
      await tapMap(tester, 0, 60);
      final before = tester.getCenter(find.bySemanticsLabel('Corner 3'));
      final area = tester.widget<Text>(find.textContaining('Saving sets')).data;

      await tester.drag(find.bySemanticsLabel('Corner 3'), const Offset(0, 80));
      await drain(tester);

      expect(
        tester.getCenter(find.bySemanticsLabel('Corner 3')),
        offsetMoreOrLessEquals(before + const Offset(0, 80), epsilon: 0.01),
      );
      expect(
        tester.getCenter(find.bySemanticsLabel('Corner 1')),
        offsetMoreOrLessEquals(at(tester, -60, -60), epsilon: 0.01),
      );
      expect(
        tester.widget<Text>(find.textContaining('Saving sets')).data,
        isNot(area),
      );
      expect(find.bySemanticsLabel('Corner 4'), findsNothing);
    });

    testPage('dragging the dot between two corners adds one', (tester) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$houseYards&draw=1',
        width: 1300,
      );
      await tapMap(tester, -60, -60);
      await tapMap(tester, 60, -60);
      await tapMap(tester, 0, 60);

      final edge = find.bySemanticsLabel('Drag to add a corner').first;
      await tester.drag(edge, const Offset(0, -40));
      await drain(tester);

      expect(find.bySemanticsLabel('Corner 4'), findsOneWidget);
      expect(
        tester.getCenter(find.bySemanticsLabel('Corner 2')),
        offsetMoreOrLessEquals(at(tester, 0, -100), epsilon: 0.01),
      );
    });

    testPage('drawing is set apart: a banner, a frame, and no place search', (
      tester,
    ) async {
      final router = await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat',
        width: 1300,
        mapServices: MapServices(tiles: false, places: _NoPlaces()),
      );
      MapCamera camera() =>
          MapCamera.of(tester.element(find.byType(PolygonLayer<MapItem>)));
      expect(find.byType(DrawBanner), findsNothing);
      expect(find.text('Find a paddock or place'), findsOneWidget);
      final viewing = camera().center;

      await tester.tap(find.text('Redraw boundary'));
      await settle(tester);
      expect(find.text('Drawing North Flat'), findsOneWidget);
      expect(location(router), '/map');
      expect(find.text('Drawing North Flat'), findsOneWidget);
      expect(find.text('Find a paddock or place'), findsNothing);
      // The map is the same one, its camera where it was.
      expect(camera().center, viewing);

      // Every other shape is a thin grey guide, without its label, but for
      // the property it lies within.
      final guides = tester
          .widget<PolygonLayer<MapItem>>(find.byType(PolygonLayer<MapItem>))
          .polygons;
      expect(
        {
          for (final p in guides)
            if (p.hitValue != PropertyItem(property)) p.borderStrokeWidth,
        },
        {1.5},
      );
      expect(guides.every((p) => p.label == null), isTrue);

      await tester.tap(
        find.descendant(
          of: find.byType(DrawBanner),
          matching: find.text('Cancel'),
        ),
      );
      await settle(tester);
      expect(find.byType(DrawBanner), findsNothing);
      expect(find.text('Find a paddock or place'), findsOneWidget);
    });

    testPage("a corner put near the property's edge or corner goes onto it", (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$houseYards&draw=1',
        width: 1300,
      );
      // In the south-east quarter, which no paddock covers.
      const southEast = LatLng(_south, _west + 0.02);
      const east = LatLng(_south + 0.006, _west + 0.02);

      // Each a few pixels inside the property, which is within reach.
      await tester.tapAt(onScreen(tester, southEast) + const Offset(-8, -8));
      await drain(tester);
      await tester.tapAt(onScreen(tester, east) + const Offset(-9, 0));
      await drain(tester);
      await tapAt(tester, const LatLng(_south + 0.004, _west + 0.014));

      expect(
        tester.getCenter(find.bySemanticsLabel('Corner 1')),
        offsetMoreOrLessEquals(onScreen(tester, southEast), epsilon: 0.01),
      );
      expect(
        tester.getCenter(find.bySemanticsLabel('Corner 2')).dx,
        moreOrLessEquals(onScreen(tester, east).dx, epsilon: 0.01),
      );
      expect(find.textContaining('outside'), findsNothing);

      await tester.tap(find.text('Save'));
      await settle(tester);
      final corners = (await yards()).shape!.corners;
      expect(corners, contains(southEast));
      expect(corners.where((c) => c.longitude == _west + 0.02), hasLength(2));
    });

    testPage('a paddock past its property asks to widen it, or keep drawing', (
      tester,
    ) async {
      final router = await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$houseYards&draw=1',
        width: 1300,
      );
      // A triangle whose point is past the property's east edge.
      for (final corner in const [
        LatLng(_south + 0.004, _west + 0.015),
        LatLng(_south + 0.008, _west + 0.015),
        LatLng(_south + 0.006, _west + 0.0215),
      ]) {
        await tester.tapAt(onScreen(tester, corner));
        await drain(tester);
      }
      expect(
        find.text('Part of it is outside Riverbend Downs'),
        findsOneWidget,
      );

      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(
        find.text('Part of House Yards is outside Riverbend Downs'),
        findsOneWidget,
      );
      await tester.tap(find.text('Keep drawing'));
      await settle(tester);
      expect((await yards()).boundary, isNull);
      expect(find.text('Boundary of House Yards'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await settle(tester);
      await tester.tap(find.text('Widen property'));
      await settle(tester);

      final paddock = (await yards()).shape!;
      final widened = (await repo.properties()).single.shape!;
      expect(paddock.liesWithin(widened), isTrue);
      expect(_rectangle(0, 0, 0.02, 0.02).liesWithin(widened), isTrue);
      expect(chosenOn(tester), PaddockItem(houseYards));
      expect(location(router), '/map');
    });

    testPage("a paddock apart from its property can't widen it", (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$houseYards&draw=1',
        width: 1300,
      );
      await tester.tap(find.byTooltip('Zoom out'));
      await drain(tester);
      for (final corner in const [
        LatLng(_south + 0.004, _west + 0.025),
        LatLng(_south + 0.008, _west + 0.025),
        LatLng(_south + 0.006, _west + 0.03),
      ]) {
        await tester.tapAt(onScreen(tester, corner));
        await drain(tester);
      }

      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(
        find.text('It doesn’t meet Riverbend Downs’s boundary'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Widen property'),
            )
            .onPressed,
        isNull,
      );
    });

    testPage('a property drawn short of a paddock takes it in when asked', (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?property=$property&draw=1',
        width: 1300,
      );
      // The north-east corner, pulled in across North Flat.
      await tester.drag(
        find.bySemanticsLabel('Corner 3'),
        const Offset(-100, 100),
      );
      await drain(tester);
      expect(find.text('It leaves out part of North Flat'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await settle(tester);
      await tester.tap(find.text('Take it in'));
      await settle(tester);

      final saved = (await repo.properties()).single.shape!;
      expect(
        _rectangle(0.01, 0, 0.01, 0.02).liesWithin(saved),
        isTrue,
        reason: 'North Flat',
      );
    });

    testPage('redrawing starts from the boundary as it stands', (tester) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat&draw=1',
        width: 1300,
      );

      expect(find.bySemanticsLabel('Corner 4'), findsOneWidget);
      // Unchanged, so saving would leave its area as it is.
      expect(find.textContaining('Saving sets'), findsNothing);
      expect(find.textContaining('Area '), findsOneWidget);
      // Nothing to discard yet.
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(find.text('Discard this boundary?'), findsNothing);
      expect(find.text('Open paddock'), findsOneWidget);
    });

    testPage('Cancel asks before discarding what is drawn', (tester) async {
      final router = await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$houseYards&draw=1',
        width: 1300,
      );
      await tapMap(tester, -60, -60);

      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(find.text('Discard this boundary?'), findsOneWidget);
      await tester.tap(find.text('Keep drawing'));
      await settle(tester);
      expect(find.bySemanticsLabel('Corner 1'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await settle(tester);
      await tester.tap(find.text('Discard'));
      await settle(tester);

      // Back to its details, as it was before drawing.
      expect(find.byType(DrawBanner), findsNothing);
      expect(find.text('Draw boundary'), findsOneWidget);
      expect(location(router), '/map');
      expect((await yards()).boundary, isNull);
    });

    testPage('a drawing waits while another page is open', (tester) async {
      final router = await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$houseYards&draw=1',
        width: 1300,
      );
      await tapMap(tester, -60, -60);

      // The rail asks nothing: its pages are kept, the map's drawing too.
      await tester.tap(find.text('Home').last);
      await settle(tester);
      expect(location(router), '/');
      expect(find.text('Discard this boundary?'), findsNothing);
      // The rail's, not the heading of Home's map preview.
      await tester.tap(
        find.descendant(
          of: find.byType(ExtendedRail),
          matching: find.text('Map'),
        ),
      );
      await settle(tester);

      expect(find.text('Drawing House Yards'), findsOneWidget);
      await tapMap(tester, 60, -60);
      expect(find.bySemanticsLabel('Corner 2'), findsOneWidget);
    });

    testPage("a corner put near a neighbour's edge goes onto it", (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$houseYards&draw=1',
        width: 1300,
      );
      // North Flat's south edge runs along the middle of the property.
      const onNorthFlat = LatLng(_south + 0.01, _west + 0.015);

      await tester.tapAt(onScreen(tester, onNorthFlat) + const Offset(0, 9));
      await drain(tester);

      expect(
        tester.getCenter(find.bySemanticsLabel('Corner 1')).dy,
        // Markers sit on whole pixels.
        moreOrLessEquals(onScreen(tester, onNorthFlat).dy, epsilon: 0.1),
      );
    });

    testPage('a paddock over its neighbour is trimmed back to it, if asked', (
      tester,
    ) async {
      final router = await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$houseYards&draw=1',
        width: 1300,
      );
      // A triangle in the south-east quarter, its point across North Flat's
      // south edge.
      for (final corner in const [
        LatLng(_south + 0.004, _west + 0.012),
        LatLng(_south + 0.004, _west + 0.018),
        LatLng(_south + 0.013, _west + 0.015),
      ]) {
        await tapAt(tester, corner);
      }
      expect(find.text('It overlaps North Flat'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(
        find.text('Part of House Yards overlaps North Flat'),
        findsOneWidget,
      );
      await tester.tap(find.text('Keep drawing'));
      await settle(tester);
      expect((await yards()).boundary, isNull);

      await tester.tap(find.text('Save'));
      await settle(tester);
      await tester.tap(find.text('Trim to fit'));
      await settle(tester);

      final saved = (await yards()).shape!;
      expect(saved.partsInside(_rectangle(0.01, 0, 0.01, 0.02)), isEmpty);
      expect(saved.liesWithin(_rectangle(0, 0, 0.02, 0.02)), isTrue);
      // Its point is cut off, so it has a flat top along North Flat.
      expect(saved.corners, hasLength(4));
      expect(chosenOn(tester), PaddockItem(houseYards));
      expect(location(router), '/map');
    });

    group('New paddock', () {
      testPage('draws in the property of what is chosen, and is named last', (
        tester,
      ) async {
        final router = await pumpRouted(
          tester,
          repository: repo,
          location: '/map?paddock=$northFlat',
          width: 1300,
        );

        await add(tester, 'New paddock in Riverbend Downs');
        expect(find.text('Drawing a new paddock'), findsOneWidget);
        expect(location(router), '/map');
        expect(find.text('New paddock in Riverbend Downs'), findsOneWidget);

        for (final corner in clear) {
          await tapAt(tester, corner);
        }
        await tester.tap(find.text('Save'));
        await settle(tester);
        expect(find.text('Name the new paddock'), findsOneWidget);
        await tester.enterText(find.byType(TextField).last, 'Lane');
        await tester.tap(find.text('Create'));
        await settle(tester);

        final lane = (await repo.paddocksIn(
          property,
        )).singleWhere((p) => p.name == 'Lane');
        expect(lane.shape!.corners, hasLength(3));
        expect(lane.hectares, closeTo(lane.shape!.hectares, 1e-9));
        expect(chosenOn(tester), PaddockItem(lane.id));
        expect(location(router), '/map');
      });

      testPage('names nothing until it fits', (tester) async {
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map?property=$property&draw=new',
          width: 1300,
        );
        for (final corner in const [
          LatLng(_south + 0.004, _west + 0.012),
          LatLng(_south + 0.004, _west + 0.018),
          LatLng(_south + 0.013, _west + 0.015),
        ]) {
          await tapAt(tester, corner);
        }

        await tester.tap(find.text('Save'));
        await settle(tester);
        expect(
          find.text('Part of the new paddock overlaps North Flat'),
          findsOneWidget,
        );
        await tester.tap(find.text('Keep drawing'));
        await settle(tester);

        expect(find.text('Name the new paddock'), findsNothing);
        expect(await repo.paddocksIn(property), hasLength(3));
      });

      testPage('with nothing chosen, goes straight to the only property', (
        tester,
      ) async {
        final router = await pumpRouted(
          tester,
          repository: repo,
          location: '/map',
          width: 1300,
        );

        await add(tester, 'New paddock in Riverbend Downs');

        expect(find.text('Drawing a new paddock'), findsOneWidget);
        expect(location(router), '/map');
      });

      testPage('with nothing chosen among several, asks which property', (
        tester,
      ) async {
        await repo.createProperty('Glenmore');
        final router = await pumpRouted(
          tester,
          repository: repo,
          location: '/map',
          width: 1300,
        );

        await add(tester, 'New paddock…');
        expect(find.text('Choose its property'), findsOneWidget);

        final field = find.widgetWithText(TextField, 'Property');
        await tester.tap(field);
        await drain(tester);
        await tester.enterText(field, 'river');
        await drain(tester);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await drain(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Draw'));
        await settle(tester);

        expect(find.text('Drawing a new paddock'), findsOneWidget);
        expect(location(router), '/map');
      });
    });

    group('The property a paddock lies within', () {
      /// Each property's outline while drawing, by name, as its width.
      Future<Map<String, double?>> outlines(WidgetTester tester) async {
        final polygons = tester
            .widget<PolygonLayer<MapItem>>(find.byType(PolygonLayer<MapItem>))
            .polygons;
        return {
          for (final p in await repo.properties())
            p.name: polygons
                .where((polygon) => polygon.hitValue == PropertyItem(p.id))
                .singleOrNull
                ?.borderStrokeWidth,
        };
      }

      setUp(() async {
        final glenmore = await repo.createProperty('Glenmore');
        await repo.setPropertyBoundary(
          glenmore,
          _rectangle(0, 0.03, 0.02, 0.02),
        );
      });

      for (final width in [360.0, 1300.0]) {
        testPage('stands out while a new one is drawn at $width dp', (
          tester,
        ) async {
          await pumpRouted(
            tester,
            repository: repo,
            location: '/map?property=$property&draw=new',
            width: width,
          );
          expect(find.text('Drawing a new paddock'), findsOneWidget);

          expect(await outlines(tester), {
            'Riverbend Downs': 3,
            'Glenmore': 1.5,
          });
        });
      }

      testPage('stands out while one of its paddocks is redrawn', (
        tester,
      ) async {
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map?paddock=$northFlat&draw=1',
          width: 1300,
        );

        expect(await outlines(tester), {'Riverbend Downs': 3, 'Glenmore': 1.5});
      });

      testPage('is out of the way while it is redrawn itself', (tester) async {
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map?property=$property&draw=1',
          width: 1300,
        );

        expect(await outlines(tester), {
          'Riverbend Downs': null,
          'Glenmore': 1.5,
        });
      });
    });

    group('Properties keep clear of each other', () {
      Future<String> glenmore(Boundary shape) async {
        final id = await repo.createProperty('Glenmore');
        await repo.setPropertyBoundary(id, shape);
        return id;
      }

      Future<void> redraw(WidgetTester tester) async {
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map?property=$property&draw=1',
          width: 1300,
        );
        await tester.tap(find.text('Save'));
        await settle(tester);
      }

      Future<Boundary> riverbend() async =>
          (await repo.properties()).singleWhere((p) => p.id == property).shape!;

      testPage('a property redrawn over another is trimmed if asked', (
        tester,
      ) async {
        // Over the south-east quarter, which no paddock covers.
        final other = await glenmore(_rectangle(0, 0.015, 0.01, 0.01));
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map?property=$property&draw=1',
          width: 1300,
        );
        expect(find.text('It overlaps Glenmore'), findsOneWidget);

        await tester.tap(find.text('Save'));
        await settle(tester);
        expect(
          find.text('Part of Riverbend Downs overlaps Glenmore'),
          findsOneWidget,
        );
        await tester.tap(find.text('Trim to fit'));
        await settle(tester);

        final trimmed = await riverbend();
        final others = (await repo.properties()).singleWhere(
          (p) => p.id == other,
        );
        expect(trimmed.partsInside(others.shape!), isEmpty);
        expect(find.text('Drawing Riverbend Downs'), findsNothing);
      });

      testPage('trimmed off a paddock, it isn\'t widened over another', (
        tester,
      ) async {
        // Over part of Creek.
        await glenmore(_rectangle(0, 0.005, 0.005, 0.01));
        final before = await riverbend();
        await redraw(tester);
        await tester.tap(find.text('Trim to fit'));
        await settle(tester);

        expect(find.text('It leaves out part of Creek'), findsOneWidget);
        expect(
          find.text('Taking it in would overlap Glenmore'),
          findsOneWidget,
        );
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Take it in'),
              )
              .onPressed,
          isNull,
        );
        expect((await riverbend()).corners, before.corners);
      });

      testPage('a property isn\'t widened over another for a paddock', (
        tester,
      ) async {
        await glenmore(_rectangle(0, 0.021, 0.02, 0.01));
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map?property=$property&draw=new',
          width: 1300,
        );
        for (final corner in const [
          LatLng(_south + 0.004, _west + 0.016),
          LatLng(_south + 0.004, _west + 0.0225),
          LatLng(_south + 0.010, _west + 0.021),
        ]) {
          await tapAt(tester, corner);
        }
        await tester.tap(find.text('Save'));
        await settle(tester);

        expect(
          find.text('Part of the new paddock is outside Riverbend Downs'),
          findsOneWidget,
        );
        expect(find.text('Widening it would overlap Glenmore'), findsOneWidget);
      });
    });

    group('Add', () {
      List<String> menu(WidgetTester tester) => [
        for (final item in tester.widgetList<MenuItemButton>(
          find.byType(MenuItemButton),
        ))
          (((item.child! as ConstrainedBox).child!) as Text).data!,
      ];

      testPage('puts a paddock in what is chosen first, and names it', (
        tester,
      ) async {
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map?paddock=$northFlat',
          width: 1300,
          mapServices: MapServices(tiles: false, chooseFile: () async => null),
        );
        await tester.tap(find.byTooltip('Add'));
        await drain(tester);

        expect(menu(tester), [
          'New paddock in Riverbend Downs',
          'New property',
          'Import from file…',
        ]);
      });

      testPage('with nothing chosen among several, puts a property first', (
        tester,
      ) async {
        await repo.createProperty('Glenmore');
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map',
          width: 1300,
        );
        await tester.tap(find.byTooltip('Add'));
        await drain(tester);

        // No file can be chosen here, so there is no import.
        expect(menu(tester), ['New property', 'New paddock…']);
      });

      testPage('with no property yet, draws one straight away', (tester) async {
        final emptyDb = AppDatabase(NativeDatabase.memory());
        addTearDown(emptyDb.close);
        await pumpRouted(
          tester,
          repository: LivestockRepository(emptyDb),
          location: '/map',
          width: 1300,
        );
        expect(find.byTooltip('Add'), findsNothing);

        await tester.tap(find.byTooltip('New property'));
        await settle(tester);
        expect(find.text('Drawing a new property'), findsOneWidget);
      });
    });

    group('New property', () {
      /// A triangle east of Riverbend Downs, clear of it.
      const east = [
        LatLng(_south + 0.004, _west + 0.0205),
        LatLng(_south + 0.004, _west + 0.0235),
        LatLng(_south + 0.010, _west + 0.022),
      ];

      testPage('is drawn, then named, and saved with its boundary', (
        tester,
      ) async {
        final router = await pumpRouted(
          tester,
          repository: repo,
          location: '/map?paddock=$northFlat',
          width: 1300,
        );

        await add(tester, 'New property');
        expect(find.text('Drawing a new property'), findsOneWidget);
        expect(chosenOn(tester), isNull);
        for (final corner in east) {
          await tapAt(tester, corner);
        }
        await tester.tap(find.text('Save'));
        await settle(tester);
        expect(find.text('Name the new property'), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextField, 'Name'),
          'Glenmore',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'PIC (optional)'),
          'QGLE0001',
        );
        await tester.tap(find.text('Create'));
        await settle(tester);

        final glenmore = (await repo.properties()).singleWhere(
          (p) => p.name == 'Glenmore',
        );
        expect(glenmore.pic, 'QGLE0001');
        expect(Boundary.parse(glenmore.boundary)!.corners, hasLength(3));
        expect(find.text('Drawing a new property'), findsNothing);
        expect(chosenOn(tester), PropertyItem(glenmore.id));
        expect(location(router), '/map');
      });

      /// A triangle over Riverbend Downs's east edge.
      const astride = [
        LatLng(_south + 0.004, _west + 0.016),
        LatLng(_south + 0.004, _west + 0.0225),
        LatLng(_south + 0.010, _west + 0.021),
      ];

      testPage('over a neighbour, is trimmed back to its edge if asked', (
        tester,
      ) async {
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map',
          width: 1300,
        );

        await add(tester, 'New property');
        for (final corner in astride) {
          await tapAt(tester, corner);
        }
        expect(find.text('It overlaps Riverbend Downs'), findsOneWidget);

        await tester.tap(find.text('Save'));
        await settle(tester);
        expect(
          find.text('Part of the new property overlaps Riverbend Downs'),
          findsOneWidget,
        );
        await tester.tap(find.text('Trim to fit'));
        await settle(tester);
        await tester.enterText(
          find.widgetWithText(TextField, 'Name'),
          'Glenmore',
        );
        await tester.tap(find.text('Create'));
        await settle(tester);

        final [riverbend, glenmore] = [
          for (final name in ['Riverbend Downs', 'Glenmore'])
            Boundary.parse(
              (await repo.properties())
                  .singleWhere((p) => p.name == name)
                  .boundary,
            )!,
        ];
        expect(glenmore.partsInside(riverbend), isEmpty);
        expect(glenmore.hectares, greaterThan(0));
      });

      testPage('over a neighbour, untrimmed, keeps drawing', (tester) async {
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map',
          width: 1300,
        );

        await add(tester, 'New property');
        for (final corner in astride) {
          await tapAt(tester, corner);
        }
        await tester.tap(find.text('Save'));
        await settle(tester);
        await tester.tap(find.text('Keep drawing'));
        await settle(tester);

        expect(find.text('Name the new property'), findsNothing);
        expect(find.text('Drawing a new property'), findsOneWidget);
        expect(await repo.properties(), hasLength(1));
      });

      testPage('cancelled, leaves nothing behind', (tester) async {
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map',
          width: 1300,
        );

        await add(tester, 'New property');
        for (final corner in east) {
          await tapAt(tester, corner);
        }
        await tester.tap(find.text('Cancel'));
        await settle(tester);
        await tester.tap(find.text('Discard'));
        await settle(tester);

        expect(find.text('Drawing a new property'), findsNothing);
        expect(await repo.properties(), hasLength(1));
        expect(chosenOn(tester), isNull);
      });

      testPage('not named, keeps drawing', (tester) async {
        await pumpRouted(
          tester,
          repository: repo,
          location: '/map',
          width: 1300,
        );

        await add(tester, 'New property');
        for (final corner in east) {
          await tapAt(tester, corner);
        }
        await tester.tap(find.text('Save'));
        await settle(tester);
        await tester.tap(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.text('Cancel'),
          ),
        );
        await settle(tester);

        expect(find.text('Drawing a new property'), findsOneWidget);
        expect(await repo.properties(), hasLength(1));
      });
    });

    testPage('a link to draw something removed says it is gone', (
      tester,
    ) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=gone&draw=1',
        width: 1300,
      );

      expect(find.text('This is no longer here.'), findsOneWidget);
      expect(find.text('Save'), findsNothing);
    });

    testPage('a chosen paddock offers to redraw it', (tester) async {
      final router = await pumpRouted(
        tester,
        repository: repo,
        location: '/map?paddock=$northFlat',
        width: 360,
      );

      await tester.ensureVisible(find.text('Redraw boundary'));
      await settle(tester);
      await tester.tap(find.text('Redraw boundary'));
      await settle(tester);

      expect(find.text('Drawing North Flat'), findsOneWidget);
      expect(location(router), '/map');
    });
  });
}

class _OnePlace implements PlaceSearch {
  final asked = <String>[];

  @override
  Future<List<Place>> find(String query, {LatLngBounds? near}) async {
    asked.add(query);
    return [
      Place(
        name: 'Wagga Wagga',
        detail: 'New South Wales',
        bounds: LatLngBounds(
          const LatLng(-35.2, 147.3),
          const LatLng(-35, 147.5),
        ),
      ),
    ];
  }

  @override
  String get credit => 'Nobody';

  @override
  Uri get creditLink => Uri.parse('https://example.com');
}

class _NoPlaces implements PlaceSearch {
  final asked = <String>[];

  @override
  Future<List<Place>> find(String query, {LatLngBounds? near}) async {
    asked.add(query);
    return [];
  }

  @override
  String get credit => 'Nobody';

  @override
  Uri get creditLink => Uri.parse('https://example.com');
}
