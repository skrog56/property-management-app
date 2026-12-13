import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:property_management_app/data/app_database.dart';
import 'package:property_management_app/data/livestock_repository.dart';
import 'package:property_management_app/features/map/locator.dart';
import 'package:property_management_app/features/map/map_services.dart';

import 'support.dart';

class _FakeLocator implements Locator {
  final fixes = StreamController<Fix>();
  var asked = 0;

  @override
  Stream<Fix> follow() {
    asked++;
    return fixes.stream;
  }
}

void main() {
  late AppDatabase db;
  late LivestockRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = LivestockRepository(db);
  });

  tearDown(() => db.close());

  Future<void> open(WidgetTester tester, Locator locator) => pumpRouted(
    tester,
    repository: repo,
    location: '/map',
    width: 1300,
    mapServices: MapServices(tiles: false, locator: locator),
  );

  MapCamera camera(WidgetTester tester) =>
      MapCamera.of(tester.element(find.byType(MarkerLayer).first));

  const roma = LatLng(-26.5727, 148.7876);

  testPage('My location shows where the device is, and goes there', (
    tester,
  ) async {
    final locator = _FakeLocator();
    await open(tester, locator);
    expect(locator.asked, 0, reason: 'nothing is asked before the press');

    await tester.tap(find.byTooltip('My location'));
    await drain(tester);
    expect(locator.asked, 1);
    expect(find.bySemanticsLabel('You are here'), findsNothing);

    locator.fixes.add(const Fix(roma, metres: 30));
    // The camera glides there.
    await settle(tester);

    expect(find.bySemanticsLabel('You are here'), findsOneWidget);
    expect(camera(tester).center.latitude, closeTo(roma.latitude, 1e-6));
    expect(camera(tester).zoom, greaterThanOrEqualTo(15));

    // Moved away, a press comes back without asking again.
    await tester.tap(find.byTooltip('Zoom out'));
    await tester.drag(find.byType(FlutterMap), const Offset(200, 0));
    await drain(tester);
    await tester.tap(find.byTooltip('My location'));
    await settle(tester);
    expect(locator.asked, 1);
    expect(camera(tester).center.longitude, closeTo(roma.longitude, 1e-6));

    await locator.fixes.close();
  });

  testPage('says why when the device cannot be located', (tester) async {
    final locator = _FakeLocator();
    await open(tester, locator);

    await tester.tap(find.byTooltip('My location'));
    await drain(tester);
    locator.fixes.addError(
      const LocationUnavailable(LocationProblem.refusedForGood),
    );
    await drain(tester);

    expect(find.text(LocationProblem.refusedForGood.message), findsOneWidget);
    expect(find.bySemanticsLabel('You are here'), findsNothing);
  });

  testPage('is not offered without a way to locate', (tester) async {
    await pumpRouted(tester, repository: repo, location: '/map');
    expect(find.byTooltip('My location'), findsNothing);
  });
}
