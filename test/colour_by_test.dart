import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:property_management_app/data/app_database.dart';
import 'package:property_management_app/data/app_settings.dart';
import 'package:property_management_app/data/livestock_repository.dart';
import 'package:property_management_app/data/tables.dart';
import 'package:property_management_app/features/map/colour_by.dart';
import 'package:property_management_app/features/map/farm_map.dart';

import 'support.dart';

void main() {
  late AppDatabase db;
  late LivestockRepository repo;
  late String property;
  late String yards, flat, creek;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = LivestockRepository(db);
    await seedBeefTemplate(db);
    property = await repo.createProperty('Riverbend Downs');
    yards = await repo.createPaddock(property, 'Yards', hectares: 5);
    flat = await repo.createPaddock(property, 'Flat', hectares: 100);
    creek = await repo.createPaddock(property, 'Creek', hectares: 20);
  });

  tearDown(() => db.close());

  Future<FarmMap> farm() async =>
      FarmMap((await repo.watchOverview().first).properties);

  group('When a paddock was last grazed', () {
    test('is when it emptied, and only while it is empty', () async {
      final intake = DateTime(2026, 9, 1, 8);
      final moved = DateTime(2026, 10, 1, 8);
      await repo.record(
        kind: MovementKind.intake,
        head: 10,
        toPaddockId: yards,
        toClassId: 'calves',
        occurredAt: intake,
      );
      await repo.record(
        kind: MovementKind.move,
        head: 10,
        fromPaddockId: yards,
        fromClassId: 'calves',
        toPaddockId: flat,
        toClassId: 'calves',
        occurredAt: moved,
      );
      // Ageing in place changes no paddock's head.
      await repo.record(
        kind: MovementKind.age,
        head: 10,
        fromPaddockId: flat,
        fromClassId: 'calves',
        toPaddockId: flat,
        toClassId: 'weaners',
        occurredAt: DateTime(2026, 11, 1, 8),
      );

      final map = await farm();
      expect(map.paddock(yards)!.summary.lastGrazed, moved);
      expect(map.paddock(flat)!.summary.lastGrazed, isNull, reason: 'stocked');
      expect(map.paddock(creek)!.summary.lastGrazed, isNull, reason: 'never');
    });

    test('a deleted movement is as if it never was', () async {
      await repo.record(
        kind: MovementKind.intake,
        head: 4,
        toPaddockId: creek,
        toClassId: 'calves',
        occurredAt: DateTime(2026, 9, 1),
      );
      final out = await repo.record(
        kind: MovementKind.move,
        head: 4,
        fromPaddockId: creek,
        fromClassId: 'calves',
        toPaddockId: flat,
        toClassId: 'calves',
        occurredAt: DateTime(2026, 9, 2),
      );
      await (db.update(db.movements)..where((m) => m.id.equals(out))).write(
        MovementsCompanion(deletedAt: Value(DateTime.now())),
      );

      final map = await farm();
      expect(map.paddock(creek)!.head, 4);
      expect(map.paddock(creek)!.summary.lastGrazed, isNull);
    });
  });

  group('Shading', () {
    Shading shade(
      ColourBy by,
      FarmMap map, {
      bool dark = false,
      AreaUnit unit = AreaUnit.hectares,
      DateTime? now,
    }) => Shading(
      by,
      map.paddocks,
      dark: dark,
      unit: unit,
      stockedFill: Colors.green,
      now: now ?? DateTime(2027, 1, 1),
    );

    Future<void> intake(String paddock, int head, {String to = 'calves'}) =>
        repo.record(
          kind: MovementKind.intake,
          head: head,
          toPaddockId: paddock,
          toClassId: to,
        );

    test('head, in round steps up to the most', () async {
      await intake(yards, 40);
      await intake(flat, 7);
      final map = await farm();
      final s = shade(ColourBy.head, map);

      expect(
        [for (final e in s.legend) e.label],
        ['1 to 10', '11 to 20', '21 to 30', '31 to 40', 'Empty'],
      );
      expect(s.legend.last.colour, isNull);
      expect(
        s.fillOf(map.paddock(yards)!)!.withValues(alpha: 1),
        s.legend[3].colour,
      );
      expect(
        s.fillOf(map.paddock(flat)!)!.withValues(alpha: 1),
        s.legend[0].colour,
      );
      expect(s.fillOf(map.paddock(creek)!), isNull);
    });

    test('a few head take only the steps they reach', () async {
      await intake(yards, 3);
      final s = shade(ColourBy.head, await farm());

      expect([for (final e in s.legend) e.label], ['1', '2', '3', 'Empty']);
    });

    test('a large mob groups its thousands', () async {
      await intake(yards, 4000);
      final s = shade(ColourBy.head, await farm());

      expect(
        [for (final e in s.legend) e.label],
        [
          '1 to 1,000',
          '1,001 to 2,000',
          '2,001 to 3,000',
          '3,001 to 4,000',
          'Empty',
        ],
      );
    });

    test('head per hectare, or per acre in acres', () async {
      await intake(yards, 10);
      await intake(flat, 50);
      final map = await farm();

      final perHectare = shade(ColourBy.density, map);
      // Yards are 2 a hectare, Flat 0.5.
      expect(perHectare.legend.first.label, '0 to 0.5');
      expect(perHectare.legend[3].label, '1.5 to 2');
      expect(
        perHectare.fillOf(map.paddock(yards)!)!.withValues(alpha: 1),
        perHectare.legend[3].colour,
      );
      expect(
        perHectare.fillOf(map.paddock(flat)!)!.withValues(alpha: 1),
        perHectare.legend[0].colour,
      );

      expect(ColourBy.density.label(AreaUnit.acres), 'Head per acre');
      final perAcre = shade(ColourBy.density, map, unit: AreaUnit.acres);
      // 0.81 an acre at most.
      expect(perAcre.legend.first.label, '0 to 0.25');
      expect(perAcre.legend[3].label, '0.75 to 1');
    });

    test('days since grazed, from when each emptied', () async {
      final now = DateTime(2027, 1, 1);
      Future<void> grazeUntil(String paddock, DateTime until) async {
        await repo.record(
          kind: MovementKind.intake,
          head: 1,
          toPaddockId: paddock,
          toClassId: 'calves',
          occurredAt: until.subtract(const Duration(days: 1)),
        );
        await repo.record(
          kind: MovementKind.move,
          head: 1,
          fromPaddockId: paddock,
          fromClassId: 'calves',
          toPaddockId: flat,
          toClassId: 'calves',
          occurredAt: until,
        );
      }

      await grazeUntil(yards, now.subtract(const Duration(days: 100)));
      final map = await farm();
      final s = shade(ColourBy.rested, map, now: now);

      expect(
        [for (final e in s.legend) e.label],
        [
          'Stocked now',
          'Under 30 days',
          '30 to 89 days',
          '90 to 179 days',
          '180 days or more',
          'Never stocked',
        ],
      );
      expect(
        s.fillOf(map.paddock(yards)!)!.withValues(alpha: 1),
        s.legend[3].colour,
      );
      expect(
        s.fillOf(map.paddock(flat)!)!.withValues(alpha: 1),
        s.legend[0].colour,
      );
      expect(s.fillOf(map.paddock(creek)!), isNull);
    });

    test('animal, its own colour where a paddock runs one', () async {
      final sheep = await repo.createTemplate(
        'Merinos',
        species: Species.sheep,
      );
      final ewes = await repo.createClass(sheep, kind: 'Ewes');
      await intake(yards, 10);
      await intake(flat, 30, to: ewes);
      await intake(creek, 5);
      await intake(creek, 5, to: ewes);
      final map = await farm();
      final s = shade(ColourBy.animal, map);

      expect(
        [for (final e in s.legend) e.label],
        ['Cattle', 'Sheep', 'Mixed or other', 'Empty'],
      );
      expect(s.headWord!(map.paddock(yards)!), 'cattle');
      expect(s.headWord!(map.paddock(flat)!), 'sheep');
      expect(s.headWord!(map.paddock(creek)!), 'head');
      expect(
        s.fillOf(map.paddock(creek)!)!.withValues(alpha: 1),
        s.legend[2].colour,
      );
    });

    test('no scale is ever amber, the colour of what is chosen', () async {
      for (final dark in [false, true]) {
        for (final by in ColourBy.values.skip(1)) {
          for (final entry in shade(by, await farm(), dark: dark).legend) {
            final colour = entry.colour;
            if (colour == null) continue;
            final hue = HSVColor.fromColor(colour).hue;
            expect(hue < 30 || hue > 60, isTrue, reason: '$by ${entry.label}');
          }
        }
      }
    });

    test('stocked or empty needs no legend', () async {
      expect(shade(ColourBy.stocked, await farm()).legend, isEmpty);
    });
  });
}
