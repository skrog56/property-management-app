import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:property_management_app/data/app_database.dart';
import 'package:property_management_app/data/livestock_repository.dart';
import 'package:property_management_app/data/tables.dart';
import 'package:property_management_app/data/tag_numbers.dart';
import 'package:property_management_app/features/properties/paddock_page.dart';
import 'package:property_management_app/features/properties/properties_page.dart';
import 'package:property_management_app/features/properties/property_page.dart';
import 'package:property_management_app/shell/adaptive_scaffold.dart';

import 'support.dart';

void main() {
  late AppDatabase db;
  late LivestockRepository repo;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = LivestockRepository(db);
    await seedBeefTemplate(db);
  });

  tearDown(() => db.close());

  /// One property, one stocked paddock and one empty one.
  Future<String> seedStock() async {
    final property = await repo.createProperty('Riverbend Downs');
    final north = await repo.createPaddock(
      property,
      'North Ridge',
      hectares: 42.4,
    );
    await repo.createPaddock(property, 'Woolshed');

    await repo.record(
      kind: MovementKind.intake,
      head: 128,
      toPaddockId: north,
      toClassId: 'calves',
    );

    return property;
  }

  group('Properties tier', () {
    testPage('offers to create a property when there are none', (tester) async {
      await pumpPage(tester, const PropertiesPage(), repository: repo);

      expect(find.text('No properties yet'), findsOneWidget);
      expect(find.text('Create a property'), findsOneWidget);
    });

    testPage('lists each property with its paddocks and head', (tester) async {
      await seedStock();
      await repo.createProperty('River Block');

      await pumpPage(tester, const PropertiesPage(), repository: repo);

      expect(find.text('Riverbend Downs'), findsOneWidget);
      expect(find.text('2 paddocks · 128 head'), findsOneWidget);
      expect(find.text('River Block'), findsOneWidget);
      expect(find.text('0 paddocks · 0 head'), findsOneWidget);
    });

    testPage('lays out without overflow across size classes', (tester) async {
      await seedStock();

      for (final width in [420.0, 700.0, 1000.0, 1800.0]) {
        await pumpPage(
          tester,
          const PropertiesPage(),
          width: width,
          repository: repo,
        );
        expect(tester.takeException(), isNull, reason: 'at ${width}px');
      }
    });
  });

  group('Drilling down', () {
    testPage('a property opens its paddocks, with counts from the ledger', (
      tester,
    ) async {
      await seedStock();
      await pumpRouted(tester, repository: repo);

      await tester.tap(find.text('Riverbend Downs'));
      await settle(tester);

      expect(find.text('North Ridge'), findsOneWidget);
      expect(find.textContaining('128 × Calves'), findsOneWidget);
      expect(find.text('Woolshed'), findsOneWidget);
      expect(find.text('Empty'), findsOneWidget);
    });

    testPage('a paddock opens its mobs and its own history', (tester) async {
      await seedStock();
      await pumpRouted(tester, repository: repo);

      await tester.tap(find.text('Riverbend Downs'));
      await settle(tester);
      await tester.tap(find.text('North Ridge'));
      await settle(tester);

      expect(find.text('128 head'), findsOneWidget);
      expect(find.text('42.4 ha · 1 mob'), findsOneWidget);
      expect(find.text('Calves (Beef) · under 6 months'), findsOneWidget);
      expect(
        find.textContaining('128 head · intake to North Ridge'),
        findsOneWidget,
      );
    });

    testPage('each mob shows its animal, on its paddock card and in it', (
      tester,
    ) async {
      final property = await seedStock();
      final north = (await repo.paddocksIn(
        property,
      )).firstWhere((p) => p.name == 'North Ridge');
      final flock = await repo.createTemplate('Flock', species: Species.sheep);
      final ewes = await repo.createClass(flock, kind: 'Ewes');
      await repo.record(
        kind: MovementKind.intake,
        head: 300,
        toPaddockId: north.id,
        toClassId: ewes,
      );
      await pumpRouted(tester, repository: repo);

      await tester.tap(find.text('Riverbend Downs'));
      await settle(tester);
      expect(find.byTooltip('Cattle'), findsOneWidget);
      expect(find.byTooltip('Sheep'), findsOneWidget);

      await tester.tap(find.text('North Ridge'));
      await settle(tester);
      for (final (animal, label) in [
        ('Cattle', 'Calves (Beef) · under 6 months'),
        ('Sheep', 'Ewes (Flock)'),
      ]) {
        final tile = find.ancestor(
          of: find.text(label),
          matching: find.byType(ListTile),
        );
        expect(
          find.descendant(of: tile, matching: find.byTooltip(animal)),
          findsOneWidget,
        );
      }
    });

    testPage('an empty paddock says so rather than showing zero head', (
      tester,
    ) async {
      await seedStock();
      await pumpRouted(tester, repository: repo);

      await tester.tap(find.text('Riverbend Downs'));
      await settle(tester);
      await tester.tap(find.text('Woolshed'));
      await settle(tester);

      expect(find.text('This paddock is empty.'), findsOneWidget);
      expect(
        find.text('Nothing has moved in or out of here yet.'),
        findsOneWidget,
      );
    });

    testPage('a paddock only shows movements that touched it', (tester) async {
      final property = await seedStock();
      final paddocks = await repo.paddocksIn(property);
      final woolshed = paddocks.firstWhere((p) => p.name == 'Woolshed');
      final north = paddocks.firstWhere((p) => p.name == 'North Ridge');

      await repo.record(
        kind: MovementKind.move,
        head: 8,
        fromPaddockId: north.id,
        fromClassId: 'calves',
        toPaddockId: woolshed.id,
        toClassId: 'calves',
      );
      await repo.record(
        kind: MovementKind.intake,
        head: 3,
        toPaddockId: north.id,
        toClassId: 'weaners',
      );

      await pumpRouted(tester, repository: repo);
      await tester.tap(find.text('Riverbend Downs'));
      await settle(tester);
      await tester.tap(find.text('Woolshed'));
      await settle(tester);

      expect(findRichText('8 head · North Ridge → Woolshed'), findsOneWidget);
      expect(find.textContaining('3 head'), findsNothing);
    });
  });

  group('Activity links', () {
    Finder link(String name) => find.ancestor(
      of: find.text(name),
      matching: find.byWidgetPredicate(
        (w) => w is Semantics && (w.properties.link ?? false),
      ),
    );

    testPage('a paddock named in Activity opens that paddock', (tester) async {
      await seedStock();
      await pumpRouted(tester, repository: repo, location: '/activity');

      await tester.tap(link('North Ridge'));
      await settle(tester);

      expect(find.text('42.4 ha · 1 mob'), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1,
      );
    });

    testPage('a paddock does not link to itself, but links where stock went', (
      tester,
    ) async {
      final property = await seedStock();
      final paddocks = await repo.paddocksIn(property);
      final north = paddocks.firstWhere((p) => p.name == 'North Ridge');
      final woolshed = paddocks.firstWhere((p) => p.name == 'Woolshed');
      await repo.record(
        kind: MovementKind.move,
        head: 8,
        fromPaddockId: north.id,
        fromClassId: 'calves',
        toPaddockId: woolshed.id,
        toClassId: 'calves',
      );

      await pumpRouted(
        tester,
        repository: repo,
        location: '/properties/$property/paddocks/${north.id}',
      );

      expect(findRichText('8 head · North Ridge → Woolshed'), findsOneWidget);
      expect(link('North Ridge'), findsNothing);

      await tester.tap(link('Woolshed'));
      await settle(tester);
      expect(findRichText('8 head · North Ridge → Woolshed'), findsOneWidget);
      expect(link('Woolshed'), findsNothing);
      expect(link('North Ridge'), findsOneWidget);
    });

    testPage('a removed paddock is named but not linked', (tester) async {
      final property = await seedStock();
      final north = (await repo.paddocksIn(
        property,
      )).firstWhere((p) => p.name == 'North Ridge');
      await (db.update(db.paddocks)..where((p) => p.id.equals(north.id))).write(
        PaddocksCompanion(deletedAt: Value(DateTime.now())),
      );

      await pumpRouted(tester, repository: repo, location: '/activity');

      expect(findRichText('128 head · intake to North Ridge'), findsOneWidget);
      expect(link('North Ridge'), findsNothing);
    });
  });

  group('A paddock\'s activity', () {
    late String property;
    late Paddock north;

    setUp(() async {
      property = await seedStock();
      final paddocks = await repo.paddocksIn(property);
      north = paddocks.firstWhere((p) => p.name == 'North Ridge');
      await repo.record(
        kind: MovementKind.intake,
        head: 6,
        toPaddockId: paddocks.firstWhere((p) => p.name == 'Woolshed').id,
        toClassId: 'calves',
      );
    });

    final northIntake = findRichText('128 head · intake to North Ridge');
    final woolshedIntake = findRichText('6 head · intake to Woolshed');

    testPage('View all opens Activity narrowed to the paddock', (tester) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/properties/$property/paddocks/${north.id}',
      );
      await tester.tap(find.widgetWithText(TextButton, 'View all'));
      await settle(tester);

      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        3,
      );
      expect(find.text('North Ridge · Riverbend Downs'), findsOneWidget);
      expect(northIntake, findsOneWidget);
      expect(woolshedIntake, findsNothing);

      // Properties kept its place.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Properties'),
        ),
      );
      await settle(tester);
      expect(find.text('42.4 ha · 1 mob'), findsOneWidget);
    });

    testPage('its chip widens Activity to everything', (tester) async {
      await pumpRouted(
        tester,
        repository: repo,
        location: '/activity?paddock=${north.id}',
      );
      await tester.tap(find.byTooltip('Show all activity'));
      await settle(tester);

      expect(find.text('North Ridge · Riverbend Downs'), findsNothing);
      expect(northIntake, findsOneWidget);
      expect(woolshedIntake, findsOneWidget);
    });

    testPage('its chip fits a narrow phone, however long the names', (
      tester,
    ) async {
      final far = await repo.createProperty(
        'Great Northern Pastoral Company Station',
      );
      final paddock = await repo.createPaddock(
        far,
        'Lower Creek Flats Holding Paddock',
      );
      await pumpRouted(
        tester,
        repository: repo,
        location: '/activity?paddock=$paddock',
        width: 320,
      );

      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Show all activity'), findsOneWidget);
    });

    testPage('an empty paddock has nothing to view all of', (tester) async {
      final empty = await repo.createPaddock(property, 'Back Paddock');
      await pumpRouted(
        tester,
        repository: repo,
        location: '/properties/$property/paddocks/$empty',
      );

      expect(
        find.text('Nothing has moved in or out of here yet.'),
        findsOneWidget,
      );
      expect(find.text('View all'), findsNothing);
    });
  });

  group('Panes and URLs', () {
    Future<({String property, String north})> ids() async {
      final property = await seedStock();
      final paddocks = await repo.paddocksIn(property);
      return (
        property: property,
        north: paddocks.firstWhere((p) => p.name == 'North Ridge').id,
      );
    }

    testPage('a compact window shows one tier and keeps the bottom bar', (
      tester,
    ) async {
      await ids();
      await pumpRouted(tester, repository: repo);

      await tester.tap(find.text('Riverbend Downs'));
      await settle(tester);
      await tester.tap(find.text('North Ridge'));
      await settle(tester);

      expect(find.text('42.4 ha · 1 mob'), findsOneWidget);
      expect(find.text('Woolshed'), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await settle(tester);
      expect(find.text('Woolshed'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await settle(tester);
      expect(find.text('2 paddocks · 128 head'), findsOneWidget);
    });

    testPage('drilling in never shows a spinner', (tester) async {
      await ids();
      await pumpRouted(tester, repository: repo);

      Future<void> tapAndWatch(String name) async {
        await tester.tap(find.text(name));
        for (var frame = 0; frame < 50; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(
            find.byType(CircularProgressIndicator),
            findsNothing,
            reason: 'opening $name, frame $frame',
          );
        }
      }

      await tapAndWatch('Riverbend Downs');
      expect(find.text('Woolshed'), findsOneWidget);
      await tapAndWatch('North Ridge');
      expect(find.text('42.4 ha · 1 mob'), findsOneWidget);
    });

    testPage('the forward transition animates the page live, not a snapshot', (
      tester,
    ) async {
      // Linux and Windows default to the zoom transition, which snapshots.
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      try {
        await ids();
        await pumpRouted(tester, repository: repo);

        await tester.tap(find.text('Riverbend Downs'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        final snapshotting = tester
            .widgetList<SnapshotWidget>(find.byType(SnapshotWidget))
            .where((w) => w.controller.allowSnapshotting);
        expect(snapshotting, isEmpty);
        await settle(tester);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testPage('a wide window puts the parent beside the current tier', (
      tester,
    ) async {
      final id = await ids();
      await repo.createProperty('River Block');
      await pumpRouted(
        tester,
        repository: repo,
        location: '/properties/${id.property}',
        width: 1200,
      );

      expect(find.byType(ExtendedRail), findsOneWidget);
      expect(find.text('River Block'), findsOneWidget);
      expect(find.text('Woolshed'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Properties'), findsOneWidget);
      expect(find.text('Riverbend Downs'), findsNWidgets(2));

      await tester.tap(find.text('North Ridge'));
      await settle(tester);

      expect(find.text('River Block'), findsNothing);
      expect(find.text('Woolshed'), findsOneWidget);
      expect(find.text('42.4 ha · 1 mob'), findsOneWidget);
    });

    testPage('a property with paddocks still offers to add another', (
      tester,
    ) async {
      final id = await ids();
      await pumpRouted(
        tester,
        repository: repo,
        location: '/properties/${id.property}',
        width: 1900,
      );

      await tester.tap(
        find.widgetWithText(FloatingActionButton, 'Add paddock'),
      );
      await settle(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Name'),
        'Creek Flat',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create'));
      await settle(tester);

      expect(find.text('Creek Flat'), findsOneWidget);
      expect(await repo.paddocksIn(id.property), hasLength(3));
    });

    testPage('a breadcrumb stays put as it becomes a link', (tester) async {
      await ids();
      await pumpRouted(
        tester,
        repository: repo,
        location: '/properties',
        width: 1900,
      );

      Rect crumb(String text) => tester.getRect(
        find.descendant(of: find.byType(AppBar), matching: find.text(text)),
      );

      final properties = crumb('Properties');
      await tester.tap(find.text('Riverbend Downs'));
      await settle(tester);
      expect(crumb('Properties'), properties);

      final property = crumb('Riverbend Downs');
      await tester.tap(find.text('North Ridge'));
      await settle(tester);
      expect(crumb('Properties'), properties);
      expect(crumb('Riverbend Downs'), property);
    });

    testPage('each tier keeps its action button in its own column', (
      tester,
    ) async {
      final id = await ids();
      await pumpRouted(
        tester,
        repository: repo,
        location: '/properties/${id.property}',
        width: 1900,
      );

      await tester.tap(find.text('North Ridge'));
      await settle(tester);

      for (final (label, page) in [
        ('Add property', PropertiesPage),
        ('Add paddock', PropertyPage),
        ('Record movement', PaddockPage),
      ]) {
        final button = find.widgetWithText(FloatingActionButton, label);
        expect(button, findsOneWidget, reason: label);
        expect(
          tester.getTopRight(button).dx,
          tester.getTopRight(find.byType(page)).dx - 16,
          reason: label,
        );
      }
    });

    testPage('a deep link on a very wide window opens all three tiers', (
      tester,
    ) async {
      final id = await ids();
      await pumpRouted(
        tester,
        repository: repo,
        location: '/properties/${id.property}/paddocks/${id.north}',
        width: 1900,
      );

      // Once on the property's card, once atop its paddocks.
      expect(find.text('2 paddocks · 128 head'), findsNWidgets(2));
      expect(find.text('Woolshed'), findsOneWidget);
      expect(find.text('128 head'), findsOneWidget);
      expect(find.text('Calves (Beef) · under 6 months'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Properties'));
      await settle(tester);
      expect(find.text('Select a property'), findsOneWidget);
    });

    testPage('a deep link survives having nothing to pop back to', (
      tester,
    ) async {
      final id = await ids();
      await pumpRouted(
        tester,
        repository: repo,
        location: '/properties/${id.property}/paddocks/${id.north}',
      );

      await tester.tap(find.byType(BackButton));
      await settle(tester);

      expect(find.text('Woolshed'), findsOneWidget);
    });

    testPage('unknown or mismatched ids say what is gone', (tester) async {
      final id = await ids();
      final other = await repo.createProperty('River Block');

      await pumpRouted(tester, repository: repo, location: '/properties/nope');
      expect(find.text('This property is gone.'), findsOneWidget);

      await pumpRouted(
        tester,
        repository: repo,
        location: '/properties/$other/paddocks/${id.north}',
      );
      expect(find.text('This paddock is gone.'), findsOneWidget);
    });

    testPage('an unknown path lands on Home', (tester) async {
      await ids();
      await pumpRouted(tester, repository: repo, location: '/nowhere');

      expect(find.text('Head on hand'), findsOneWidget);
      expect(find.text('Riverbend Downs'), findsOneWidget);
    });

    testPage('every tier lays out without overflow at every width', (
      tester,
    ) async {
      final id = await ids();

      for (final location in [
        '/properties',
        '/properties/${id.property}',
        '/properties/${id.property}/paddocks/${id.north}',
      ]) {
        for (final width in [360.0, 700.0, 1000.0, 1300.0, 1900.0]) {
          await pumpRouted(
            tester,
            repository: repo,
            location: location,
            width: width,
          );
          expect(
            tester.takeException(),
            isNull,
            reason: '$location at ${width}px',
          );
        }
      }
    });
  });

  group('Tags in a paddock', () {
    final a = TagNumber.tryParse(TagScheme.nlis, '999000000000001')!;

    Future<String> tagged() async {
      final property = await repo.createProperty('Riverbend Downs');
      final north = await repo.createPaddock(property, 'North Ridge');
      await repo.record(
        kind: MovementKind.intake,
        head: 12,
        toPaddockId: north,
        toClassId: 'calves',
        tags: [a],
      );
      return '/properties/$property/paddocks/$north';
    }

    testPage('a mob says how many are tagged, and each tag opens', (
      tester,
    ) async {
      await pumpRouted(tester, repository: repo, location: await tagged());

      expect(find.text('1 tagged'), findsOneWidget);

      await tester.tap(find.widgetWithText(ActionChip, '999 000000000001'));
      await settle(tester);

      // Tags is behind More.
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        4,
      );
      expect(findRichText('In North Ridge, Riverbend Downs'), findsOneWidget);
    });

    testPage('Add tags on a mob tags head that is already there', (
      tester,
    ) async {
      await pumpRouted(tester, repository: repo, location: await tagged());

      await tester.tap(
        find.byTooltip('Actions for Calves (Beef) · under 6 months'),
      );
      await settle(tester);
      await tester.tap(find.text('Add tags'));
      await settle(tester);
      expect(find.textContaining('11 of 12 head untagged'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Tags'),
        '999000000000002\n',
      );
      await drain(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Record 1 tag'));
      await settle(tester);

      expect(find.text('2 tagged'), findsOneWidget);
      expect(findRichText('1 head · tagged in North Ridge'), findsOneWidget);
    });

    testPage('Add tags records an Other ID typed without Enter', (
      tester,
    ) async {
      await repo.settings.setTagScheme(TagScheme.other);
      await pumpRouted(tester, repository: repo, location: await tagged());

      await tester.tap(
        find.byTooltip('Actions for Calves (Beef) · under 6 months'),
      );
      await settle(tester);
      await tester.tap(find.text('Add tags'));
      await settle(tester);

      await tester.enterText(find.widgetWithText(TextField, 'Tags'), '32');
      await drain(tester);
      expect(find.text('Finish the typed tag'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Record 1 tag'));
      await settle(tester);

      expect(find.text('2 tagged'), findsOneWidget);
    });

    testPage('Add tags starts in Tags, and points a number in the note there', (
      tester,
    ) async {
      await pumpRouted(tester, repository: repo, location: await tagged());

      await tester.tap(
        find.byTooltip('Actions for Calves (Beef) · under 6 months'),
      );
      await settle(tester);
      await tester.tap(find.text('Add tags'));
      await settle(tester);

      final tags = tester.widget<EditableText>(
        find.descendant(
          of: find.widgetWithText(TextField, 'Tags'),
          matching: find.byType(EditableText),
        ),
      );
      expect(tags.focusNode.hasFocus, isTrue);
      expect(find.text('Type or scan a number'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Note (optional)'),
        '32',
      );
      await drain(tester);
      expect(find.text('Tag numbers go in Tags, not the note'), findsOneWidget);
    });

    testPage('Add tags waits for a whole NLIS number, without red', (
      tester,
    ) async {
      await pumpRouted(tester, repository: repo, location: await tagged());

      await tester.tap(
        find.byTooltip('Actions for Calves (Beef) · under 6 months'),
      );
      await settle(tester);
      await tester.tap(find.text('Add tags'));
      await settle(tester);

      await tester.enterText(find.widgetWithText(TextField, 'Tags'), '982');
      await drain(tester);
      expect(find.text('Finish the typed tag'), findsOneWidget);
      final decorator = tester.widget<InputDecorator>(
        find.ancestor(
          of: find.text('Tags'),
          matching: find.byType(InputDecorator),
        ),
      );
      expect(decorator.decoration.error, isNull);
    });
  });
}
