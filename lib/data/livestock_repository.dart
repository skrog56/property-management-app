import 'dart:async';
import 'dart:convert';
import 'dart:math' show min;

import 'package:drift/drift.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:uuid/uuid.dart';

import 'app_database.dart';
import 'app_settings.dart';
import 'boundary.dart';
import 'tables.dart';
import 'tag_numbers.dart';

const _uuid = Uuid();

/// Stands in for the signed-in user until accounts exist.
const localActorId = 'local';

/// What the repository refuses to record: the conflicts an admin will
/// arbitrate once offline edits merge.
sealed class LedgerConflict implements Exception {
  const LedgerConflict();
}

class InsufficientHead extends LedgerConflict {
  const InsufficientHead({required this.available, required this.requested});

  final int available;
  final int requested;

  @override
  String toString() =>
      'Only $available head available, but $requested were requested';
}

class TagElsewhere extends LedgerConflict {
  const TagElsewhere(this.number, this.status);

  final TagNumber number;

  /// Where the tag already is.
  final TagStatus status;

  @override
  String toString() =>
      'Tag ${number.display} is already in '
      '${status.paddock?.name ?? 'another paddock'}';
}

class UntaggedShortfall extends LedgerConflict {
  const UntaggedShortfall({required this.untagged, required this.needed});

  final int untagged;
  final int needed;

  @override
  String toString() =>
      'Only $untagged untagged head here, but this needs $needed';
}

/// A class with its template. The same kind can sit in two templates, so a
/// class is never named without its own.
class StockClass {
  const StockClass(this.row, this.template, {this.readyToSellClassId});

  final LivestockClass row;
  final Template template;

  /// The live twin this class's head move to when marked ready to sell.
  final String? readyToSellClassId;

  String get id => row.id;

  /// Holds another class's head that are ready to sell.
  bool get isReadyToSell => row.readyToSellOfClassId != null;

  String get label => [
    '${[row.breed, row.kind].whereType<String>().join(' ')} (${template.name})',
    ?row.ageBand,
    if (isReadyToSell) 'ready to sell',
  ].join(' · ');

  /// Templates in order, each one's classes before their ready-to-sell twins.
  static int compare(StockClass a, StockClass b) {
    int twin(StockClass c) => c.isReadyToSell ? 1 : 0;
    return [
      a.template.sortOrder.compareTo(b.template.sortOrder),
      a.template.name.compareTo(b.template.name),
      twin(a).compareTo(twin(b)),
      a.row.sortOrder.compareTo(b.row.sortOrder),
      a.row.kind.compareTo(b.row.kind),
    ].firstWhere((order) => order != 0, orElse: () => 0);
  }
}

class MobLine {
  const MobLine({required this.stockClass, required this.head});

  final StockClass stockClass;
  final int head;

  String get label => stockClass.label;
}

/// A template as the editor shows it, with the head standing in each class,
/// which a removal has to wait for.
class TemplateSummary {
  const TemplateSummary({
    required this.template,
    required this.classes,
    required this.head,
  });

  final Template template;
  final List<StockClass> classes;
  final Map<String, int> head;

  int headIn(String? classId) => head[classId] ?? 0;

  int get totalHead => classes.fold(0, (sum, c) => sum + headIn(c.id));
}

class ActivityEntry {
  const ActivityEntry({
    required this.movement,
    this.fromPaddock,
    this.toPaddock,
    this.fromClass,
    this.toClass,
    this.tags = const [],
  });

  final Movement movement;
  final Paddock? fromPaddock;
  final Paddock? toPaddock;
  final StockClass? fromClass;
  final StockClass? toClass;

  /// Removed tags first, so a replacement reads old then new.
  final List<TagRef> tags;
}

/// A tag as one movement touched it.
class TagRef {
  const TagRef({required this.tag, required this.role, this.reason});

  final LivestockTag tag;
  final TagRole role;
  final TagReason? reason;
}

/// A tag and its latest movement, which says where it is or how it left.
class TagStatus {
  const TagStatus({
    required this.tag,
    required this.role,
    required this.occurredAt,
    this.reason,
    this.endState,
    this.paddock,
    this.property,
    this.stockClass,
    this.replacedBy,
  });

  final LivestockTag tag;
  final TagRole role;
  final TagReason? reason;
  final EndState? endState;
  final DateTime occurredAt;

  /// Where that movement took the animal. An end state has nowhere.
  final Paddock? paddock;
  final Property? property;
  final StockClass? stockClass;

  /// The tag that took this one's place, when that movement replaced it.
  final LivestockTag? replacedBy;

  bool get isActive => role != TagRole.removed && paddock != null;

  /// Left with its animal, sold, died or otherwise ended, rather than
  /// cancelled or replaced.
  bool get hasEnded => role != TagRole.removed && paddock == null;
}

typedef _Resolved = ({TagNumber number, LivestockTag? tag, TagStatus? status});

typedef _Link = ({
  TagNumber number,
  LivestockTag? tag,
  TagRole role,
  TagReason? reason,
});

class PaddockSummary {
  const PaddockSummary({
    required this.paddock,
    required this.mobs,
    this.lastGrazed,
  });

  final Paddock paddock;
  final List<MobLine> mobs;

  /// When its head last fell to zero, while it is empty: null while stocked,
  /// if never stocked, or where the summary wasn't asked for it.
  final DateTime? lastGrazed;

  int get head => mobs.fold(0, (sum, mob) => sum + mob.head);
  bool get isEmpty => head == 0;
}

class PropertySummary {
  const PropertySummary({
    required this.property,
    required this.paddockCount,
    required this.head,
  });

  final Property property;
  final int paddockCount;
  final int head;
}

/// A property and what stands in each of its paddocks.
class PropertyStock {
  const PropertyStock({required this.property, required this.paddocks});

  final Property property;
  final List<PaddockSummary> paddocks;

  int get head => paddocks.fold(0, (sum, paddock) => sum + paddock.head);

  PropertySummary get summary => PropertySummary(
    property: property,
    paddockCount: paddocks.length,
    head: head,
  );
}

/// A mob and where it stands.
typedef PlacedMob = ({Property property, Paddock paddock, MobLine mob});

/// The head that came in and left over a stretch of days, today the last.
class Flows {
  const Flows({
    required this.retention,
    this.broughtIn = 0,
    this.ended = const {},
  });

  final Retention retention;
  final int broughtIn;
  final Map<EndState, int> ended;

  int endedAs(EndState state) => ended[state] ?? 0;
}

/// Every property's stock at once. Its totals are folded from the paddocks'
/// mobs, which are folded from the ledger.
class Overview {
  const Overview({
    required this.properties,
    required this.activeTags,
    required this.flows,
  });

  final List<PropertyStock> properties;

  /// Tags on animals still standing in a paddock.
  final int activeTags;
  final Flows flows;

  Iterable<PaddockSummary> get _paddocks =>
      properties.expand((property) => property.paddocks);

  int get head => properties.fold(0, (sum, property) => sum + property.head);

  int get paddockCount => _paddocks.length;

  int get emptyPaddocks => _paddocks.where((paddock) => paddock.isEmpty).length;

  /// The head in each class across every paddock, in template order.
  List<MobLine> get classes {
    final lines = <String, MobLine>{};
    for (final paddock in _paddocks) {
      for (final mob in paddock.mobs) {
        lines.update(
          mob.stockClass.id,
          (line) =>
              MobLine(stockClass: line.stockClass, head: line.head + mob.head),
          ifAbsent: () => mob,
        );
      }
    }
    return lines.values.toList()
      ..sort((a, b) => StockClass.compare(a.stockClass, b.stockClass));
  }

  List<PlacedMob> get readyToSell => [
    for (final stock in properties)
      for (final paddock in stock.paddocks)
        for (final mob in paddock.mobs)
          if (mob.stockClass.isReadyToSell)
            (property: stock.property, paddock: paddock.paddock, mob: mob),
  ];

  /// The head of each animal on hand, in the order animals are listed.
  Map<Species, int> get headBySpecies {
    final head = <Species, int>{};
    for (final line in classes) {
      final species = line.stockClass.template.species;
      head[species] = (head[species] ?? 0) + line.head;
    }
    return {
      for (final species in Species.values)
        if (head[species] case final count? when count != 0) species: count,
    };
  }
}

/// Every head count in the app comes out of here, folded from [Movements].
class LivestockRepository {
  LivestockRepository(this.db);

  final AppDatabase db;

  late final settings = AppSettings(db);

  /// What each drill-down watch last emitted, so a page can open already drawn.
  final _latest = <String, Object?>{};

  Stream<T> _remembered<T>(String key, Stream<T> source) => source.map((value) {
    _latest[key] = value;
    return value;
  });

  /// Completes once every watch has emitted, so [_latest] holds it. Unlike
  /// `Stream.first`, it does not also wait for the subscription to cancel.
  Future<void> warm(Iterable<Stream<Object?>> watches) {
    return Future.wait([
      for (final watch in watches)
        () {
          final first = Completer<void>();
          late final StreamSubscription<Object?> subscription;
          subscription = watch.listen(
            (_) {
              if (first.isCompleted) return;
              first.complete();
              subscription.cancel();
            },
            onError: (Object error, StackTrace stack) {
              if (!first.isCompleted) first.completeError(error, stack);
            },
          );
          return first.future;
        }(),
    ]);
  }

  Property? latestProperty(String id) => _latest['property:$id'] as Property?;

  List<PaddockSummary>? latestPaddockSummaries(String propertyId) =>
      _latest['paddocks:$propertyId'] as List<PaddockSummary>?;

  PaddockSummary? latestPaddockSummary(String paddockId) =>
      _latest['paddock:$paddockId'] as PaddockSummary?;

  List<ActivityEntry>? latestActivityEntries({
    int limit = 200,
    String? paddockId,
    String? tagId,
    Set<EndState>? endStates,
    DateTime? since,
  }) =>
      _latest[_activityKey(limit, paddockId, tagId, endStates, since)]
          as List<ActivityEntry>?;

  static String _activityKey(
    int limit,
    String? paddockId,
    String? tagId,
    Set<EndState>? endStates,
    DateTime? since,
  ) {
    final states = endStates == null
        ? null
        : ([for (final s in endStates) s.name]..sort()).join(',');
    return 'activity:$paddockId:$tagId:$states:'
        '${since?.toUtc().toIso8601String()}:$limit';
  }

  List<TagStatus>? latestTagsIn(String paddockId) =>
      _latest['tags:$paddockId'] as List<TagStatus>?;

  TagStatus? latestTag(String id) => _latest['tag:$id'] as TagStatus?;

  /// Signed deltas per (paddock, class). Each movement contributes at most one
  /// row to each half: intake has no `from`, endState has no `to`, and an age
  /// contributes to both halves of the same paddock under different classes.
  static const _balances = '''
    SELECT to_paddock_id AS paddock_id, to_class_id AS class_id, head AS delta
      FROM movements WHERE deleted_at IS NULL AND to_paddock_id IS NOT NULL
    UNION ALL
    SELECT from_paddock_id, from_class_id, -head
      FROM movements WHERE deleted_at IS NULL AND from_paddock_id IS NOT NULL
  ''';

  /// Each tag's latest link: where it is now, or how it left. Unlike a head
  /// count this depends on order, which is why [record] will not date a
  /// movement before a tag's latest one.
  static const _tagLatest = '''
    SELECT tag_id, role, reason, movement_id, end_state,
           to_paddock_id, to_class_id, occurred_at
      FROM (
        SELECT mt.tag_id, mt.role, mt.reason, m.id AS movement_id,
               m.end_state, m.to_paddock_id, m.to_class_id, m.occurred_at,
               ROW_NUMBER() OVER (
                 PARTITION BY mt.tag_id
                 ORDER BY m.occurred_at DESC, m.created_at DESC, m.rowid DESC
               ) AS rn
          FROM movement_tags mt JOIN movements m ON m.id = mt.movement_id
         WHERE mt.deleted_at IS NULL AND m.deleted_at IS NULL
      )
     WHERE rn = 1
  ''';

  static const _isActive =
      "l.role <> 'removed' AND l.to_paddock_id IS NOT NULL";

  /// The top tier: one row per property, with the paddocks under it and the
  /// head standing across all of them.
  Stream<List<PropertySummary>> watchPropertySummaries() {
    return db
        .customSelect(
          '''
          SELECT pr.id AS pid,
                 COUNT(DISTINCT pa.id) AS paddocks,
                 COALESCE(SUM(b.delta), 0) AS head
            FROM properties pr
            LEFT JOIN paddocks pa
              ON pa.property_id = pr.id AND pa.deleted_at IS NULL
            LEFT JOIN ($_balances) b ON b.paddock_id = pa.id
           WHERE pr.deleted_at IS NULL
           GROUP BY pr.id
          ''',
          readsFrom: {db.properties, db.paddocks, db.movements},
        )
        .watch()
        .asyncMap((rows) async {
          final properties = {for (final p in await this.properties()) p.id: p};

          final summaries = <PropertySummary>[];
          for (final row in rows) {
            final property = properties[row.read<String>('pid')];
            if (property == null) continue;
            summaries.add(
              PropertySummary(
                property: property,
                paddockCount: row.read<int>('paddocks'),
                head: row.read<int>('head'),
              ),
            );
          }
          summaries.sort((a, b) => a.property.name.compareTo(b.property.name));
          return summaries;
        });
  }

  Stream<List<PaddockSummary>> watchPaddockSummaries(String propertyId) {
    final summaries = db
        .customSelect(
          '''
          SELECT p.id AS pid, b.class_id AS cid, SUM(b.delta) AS head
            FROM paddocks p
            LEFT JOIN ($_balances) b ON b.paddock_id = p.id
           WHERE p.deleted_at IS NULL AND p.property_id = ?1
           GROUP BY p.id, b.class_id
          HAVING b.class_id IS NULL OR SUM(b.delta) <> 0
          ''',
          variables: [Variable<String>(propertyId)],
          readsFrom: {db.paddocks, db.movements, ..._labelTables},
        )
        .watch()
        .asyncMap((rows) => _assemble(propertyId, rows));
    return _remembered('paddocks:$propertyId', summaries);
  }

  Future<List<PaddockSummary>> _assemble(
    String propertyId,
    List<QueryRow> rows,
  ) async => _summaries(await paddocksIn(propertyId), rows);

  /// Each of [paddocks] with its mobs, from [rows] of a paddock, a class and
  /// the head of it there.
  Future<List<PaddockSummary>> _summaries(
    List<Paddock> paddocks,
    List<QueryRow> rows, {
    Map<String, DateTime> emptied = const {},
  }) async {
    final classes = await _classesById();

    final mobs = <String, List<MobLine>>{};
    for (final row in rows) {
      final classId = row.read<String?>('cid');
      final stockClass = classId == null ? null : classes[classId];
      if (stockClass == null) continue;
      mobs
          .putIfAbsent(row.read<String>('pid'), () => [])
          .add(MobLine(stockClass: stockClass, head: row.read<int>('head')));
    }

    for (final lines in mobs.values) {
      lines.sort(_mobsInOrder);
    }

    return [
      for (final paddock in paddocks)
        PaddockSummary(
          paddock: paddock,
          mobs: mobs[paddock.id] ?? const [],
          lastGrazed: mobs.containsKey(paddock.id) ? null : emptied[paddock.id],
        ),
    ];
  }

  /// Each paddock's latest movement that changed its head. For a paddock
  /// empty now, that is when it was emptied.
  Future<Map<String, DateTime>> _lastChanged() async {
    final rows = await db
        .customSelect(
          '''
          SELECT paddock_id, MAX(occurred_at) AS at FROM (
            SELECT id, paddock_id, occurred_at FROM (
              SELECT id, to_paddock_id AS paddock_id, occurred_at, head AS delta
                FROM movements
               WHERE deleted_at IS NULL AND to_paddock_id IS NOT NULL
              UNION ALL
              SELECT id, from_paddock_id, occurred_at, -head
                FROM movements
               WHERE deleted_at IS NULL AND from_paddock_id IS NOT NULL
            )
             GROUP BY id, paddock_id
            -- Ageing and tagging in place leave the paddock's head as it was.
            HAVING SUM(delta) <> 0
          )
           GROUP BY paddock_id
          ''',
          readsFrom: {db.movements},
        )
        .get();
    return {
      for (final row in rows)
        row.read<String>('paddock_id'): DateTime.parse(
          row.read<String>('at'),
        ).toLocal(),
    };
  }

  /// Every property with its paddocks and their mobs, the tags on hand, and
  /// what came in and left over [retention], whole days by [clock].
  Stream<Overview> watchOverview({
    Retention retention = Retention.standard,
    DateTime Function()? clock,
  }) {
    return db
        .customSelect(
          '''
          SELECT p.id AS pid, b.class_id AS cid, SUM(b.delta) AS head
            FROM paddocks p
            LEFT JOIN ($_balances) b ON b.paddock_id = p.id
           WHERE p.deleted_at IS NULL
           GROUP BY p.id, b.class_id
          HAVING b.class_id IS NULL OR SUM(b.delta) <> 0
          ''',
          readsFrom: {
            db.properties,
            db.paddocks,
            db.movements,
            db.movementTags,
            db.livestockTags,
            ..._labelTables,
          },
        )
        .watch()
        .asyncMap((rows) async {
          final paddocks =
              await (db.select(db.paddocks)
                    ..where((p) => p.deletedAt.isNull())
                    ..orderBy([(p) => OrderingTerm(expression: p.name)]))
                  .get();
          final summaries = await _summaries(
            paddocks,
            rows,
            emptied: await _lastChanged(),
          );
          final properties = await this.properties()
            ..sort((a, b) => a.name.compareTo(b.name));

          return Overview(
            properties: [
              for (final property in properties)
                PropertyStock(
                  property: property,
                  paddocks: [
                    for (final summary in summaries)
                      if (summary.paddock.propertyId == property.id) summary,
                  ],
                ),
            ],
            activeTags: await _activeTags(),
            flows: await _flows(retention, (clock ?? DateTime.now)()),
          );
        });
  }

  Future<int> _activeTags() async {
    final row = await db
        .customSelect(
          '''
          SELECT COUNT(*) AS c
            FROM livestock_tags t JOIN ($_tagLatest) l ON l.tag_id = t.id
           WHERE t.deleted_at IS NULL AND $_isActive
          ''',
          readsFrom: {db.livestockTags, db.movementTags, db.movements},
        )
        .getSingle();
    return row.read<int>('c');
  }

  /// Counted by when each movement happened, not when it was entered, from
  /// the local midnight that starts [retention].
  Future<Flows> _flows(Retention retention, DateTime now) async {
    final from = retention.since(now);
    final rows = await db
        .customSelect(
          '''
          SELECT kind, end_state, SUM(head) AS head FROM movements
           WHERE deleted_at IS NULL ${from == null ? '' : 'AND occurred_at >= ?1'}
             AND kind IN ('${MovementKind.intake.name}',
                          '${MovementKind.endState.name}')
           GROUP BY kind, end_state
          ''',
          // In UTC, as every movement's time is stored, so the two compare
          // as text.
          variables: [if (from != null) Variable<DateTime>(from.toUtc())],
          readsFrom: {db.movements},
        )
        .get();

    var broughtIn = 0;
    final ended = <EndState, int>{};
    for (final row in rows) {
      final head = row.read<int>('head');
      final state = _byName(EndState.values, row.read<String?>('end_state'));
      if (row.read<String>('kind') == MovementKind.intake.name) {
        broughtIn += head;
      } else if (state != null) {
        ended[state] = head;
      }
    }
    return Flows(retention: retention, broughtIn: broughtIn, ended: ended);
  }

  /// The bottom tier: one paddock and the mobs standing in it. Emits null once
  /// the paddock is gone, so a detail view can close itself.
  Stream<PaddockSummary?> watchPaddockSummary(String paddockId) {
    final summary = db
        .customSelect(
          '''
          SELECT class_id AS cid, SUM(delta) AS head FROM ($_balances)
           WHERE paddock_id = ?1
           GROUP BY class_id HAVING SUM(delta) <> 0
          ''',
          variables: [Variable<String>(paddockId)],
          readsFrom: {db.paddocks, db.movements, ..._labelTables},
        )
        .watch()
        .asyncMap((rows) async {
          final paddock =
              await (db.select(db.paddocks)
                    ..where((p) => p.id.equals(paddockId))
                    ..where((p) => p.deletedAt.isNull()))
                  .getSingleOrNull();
          if (paddock == null) return null;

          final classes = await _classesById();
          final mobs = <MobLine>[];
          for (final row in rows) {
            final stockClass = classes[row.read<String>('cid')];
            if (stockClass == null) continue;
            mobs.add(
              MobLine(stockClass: stockClass, head: row.read<int>('head')),
            );
          }
          mobs.sort(_mobsInOrder);

          return PaddockSummary(paddock: paddock, mobs: mobs);
        });
    return _remembered('paddock:$paddockId', summary);
  }

  /// What a watch must also read when it shows class labels, which the
  /// template editor can change.
  Set<TableInfo> get _labelTables => {db.livestockClasses, db.templates};

  static int _mobsInOrder(MobLine a, MobLine b) =>
      StockClass.compare(a.stockClass, b.stockClass);

  /// Every class, removed ones too, so history can still name them.
  Future<Map<String, StockClass>> _classesById() async {
    final templates = {
      for (final t in await db.select(db.templates).get()) t.id: t,
    };
    final rows = await db.select(db.livestockClasses).get();
    final twins = {
      for (final c in rows)
        if (c.readyToSellOfClassId case final base? when c.deletedAt == null)
          base: c.id,
    };
    return {
      for (final c in rows)
        if (templates[c.templateId] case final template?)
          c.id: StockClass(c, template, readyToSellClassId: twins[c.id]),
    };
  }

  Future<int> headIn(String paddockId, String classId) async {
    final row = await db
        .customSelect(
          '''
          SELECT COALESCE(SUM(delta), 0) AS head FROM ($_balances)
           WHERE paddock_id = ?1 AND class_id = ?2
          ''',
          variables: [Variable<String>(paddockId), Variable<String>(classId)],
          readsFrom: {db.movements},
        )
        .getSingle();
    return row.read<int>('head');
  }

  /// Newest first. A custom select rather than a typed one, so it can also
  /// read the tables its entries are labelled from.
  Stream<List<Movement>> watchActivity({
    int limit = 200,
    String? paddockId,
    String? tagId,
    Set<EndState>? endStates,
    DateTime? since,
  }) => _activityQuery(
    limit: limit,
    paddockId: paddockId,
    tagId: tagId,
    endStates: endStates,
    since: since,
  ).watch().map(_movements);

  /// Movements in or out of [propertyId]'s paddocks, or [paddockId], from
  /// [since] and before [until], newest first, read once and without a limit.
  Future<List<ActivityEntry>> activityEntries({
    String? propertyId,
    String? paddockId,
    DateTime? since,
    DateTime? until,
  }) async => _entries(
    _movements(
      await _activityQuery(
        propertyId: propertyId,
        paddockId: paddockId,
        since: since,
        until: until,
      ).get(),
    ),
  );

  List<Movement> _movements(List<QueryRow> rows) => [
    for (final row in rows) db.movements.map(row.data),
  ];

  Selectable<QueryRow> _activityQuery({
    int? limit,
    String? paddockId,
    String? propertyId,
    String? tagId,
    Set<EndState>? endStates,
    DateTime? since,
    DateTime? until,
  }) {
    final variables = <Variable>[];
    String bind(Variable variable) {
      variables.add(variable);
      return '?${variables.length}';
    }

    final where = ['deleted_at IS NULL'];
    if (paddockId != null) {
      final paddock = bind(Variable<String>(paddockId));
      where.add('(from_paddock_id = $paddock OR to_paddock_id = $paddock)');
    }
    if (propertyId != null) {
      final paddocks =
          'SELECT id FROM paddocks '
          'WHERE property_id = ${bind(Variable<String>(propertyId))}';
      where.add(
        '(from_paddock_id IN ($paddocks) OR to_paddock_id IN ($paddocks))',
      );
    }
    if (tagId != null) {
      where.add(
        'id IN (SELECT movement_id FROM movement_tags '
        'WHERE tag_id = ${bind(Variable<String>(tagId))} '
        'AND deleted_at IS NULL)',
      );
    }
    if (endStates != null) {
      final states = [
        for (final s in endStates) bind(Variable<String>(s.name)),
      ];
      where.add(states.isEmpty ? '0' : 'end_state IN (${states.join(', ')})');
    }
    if (since != null) {
      where.add('occurred_at >= ${bind(Variable<DateTime>(since.toUtc()))}');
    }
    if (until != null) {
      where.add('occurred_at < ${bind(Variable<DateTime>(until.toUtc()))}');
    }

    return db.customSelect(
      'SELECT * FROM movements WHERE ${where.join(' AND ')} '
      'ORDER BY occurred_at DESC, created_at DESC'
      '${limit == null ? '' : ' LIMIT ${bind(Variable<int>(limit))}'}',
      variables: variables,
      readsFrom: {
        db.movements,
        db.movementTags,
        if (propertyId != null) db.paddocks,
        ..._labelTables,
      },
    );
  }

  Future<List<ActivityEntry>> _entries(List<Movement> movements) async {
    final paddocks = {
      for (final p in await db.select(db.paddocks).get()) p.id: p,
    };
    final classes = await _classesById();
    final tags = await _tagRefs({for (final m in movements) m.id});

    return [
      for (final m in movements)
        ActivityEntry(
          movement: m,
          fromPaddock: paddocks[m.fromPaddockId],
          toPaddock: paddocks[m.toPaddockId],
          fromClass: classes[m.fromClassId],
          toClass: classes[m.toClassId],
          tags: tags[m.id] ?? const [],
        ),
    ];
  }

  Stream<List<ActivityEntry>> watchActivityEntries({
    int limit = 200,
    String? paddockId,
    String? tagId,
    Set<EndState>? endStates,
    DateTime? since,
  }) {
    final entries = watchActivity(
      limit: limit,
      paddockId: paddockId,
      tagId: tagId,
      endStates: endStates,
      since: since,
    ).asyncMap(_entries);
    return _remembered(
      _activityKey(limit, paddockId, tagId, endStates, since),
      entries,
    );
  }

  Future<Map<String, List<TagRef>>> _tagRefs(Set<String> movementIds) async {
    if (movementIds.isEmpty) return const {};
    // In slices, as a whole ledger exported at once would pass SQLite's
    // limit on bound variables.
    final ids = movementIds.toList();
    final rows = <TypedResult>[];
    for (var i = 0; i < ids.length; i += 500) {
      rows.addAll(
        await (db.select(db.movementTags).join([
                innerJoin(
                  db.livestockTags,
                  db.livestockTags.id.equalsExp(db.movementTags.tagId),
                ),
              ])
              ..where(
                db.movementTags.movementId.isIn(
                  ids.sublist(i, min(i + 500, ids.length)),
                ),
              )
              ..where(db.movementTags.deletedAt.isNull()))
            .get(),
      );
    }

    final refs = <String, List<TagRef>>{};
    for (final row in rows) {
      final link = row.readTable(db.movementTags);
      refs
          .putIfAbsent(link.movementId, () => [])
          .add(
            TagRef(
              tag: row.readTable(db.livestockTags),
              role: link.role,
              reason: link.reason,
            ),
          );
    }
    for (final list in refs.values) {
      list.sort((a, b) {
        final byRole = (a.role == TagRole.removed ? 0 : 1).compareTo(
          b.role == TagRole.removed ? 0 : 1,
        );
        return byRole != 0 ? byRole : a.tag.number.compareTo(b.tag.number);
      });
    }
    return refs;
  }

  /// Rejects anything that would drive a paddock's count negative, or leave a
  /// mob with more tags than head. Those are the conflicts an admin will
  /// arbitrate after offline sync, which is why the checks live here rather
  /// than in the form.
  ///
  /// Each of [tags] is carried if it is standing in the source mob, and added
  /// if it is standing nowhere. A [MovementKind.readyToSell] must stay in its
  /// paddock and pass between a class and its ready-to-sell twin.
  Future<String> record({
    required MovementKind kind,
    required int head,
    String? fromPaddockId,
    String? fromClassId,
    String? toPaddockId,
    String? toClassId,
    EndState? endState,
    String? note,
    DateTime? occurredAt,
    List<TagNumber> tags = const [],
  }) async {
    if (kind == MovementKind.tag) {
      throw ArgumentError.value(kind, 'kind', 'has its own methods');
    }
    if (head <= 0) {
      throw ArgumentError.value(head, 'head', 'must be greater than zero');
    }
    _checkTags(tags, head);
    if (kind == MovementKind.readyToSell) {
      await _checkTwins(fromPaddockId, fromClassId, toPaddockId, toClassId);
    }
    final at = occurredAt?.toUtc() ?? DateTime.now().toUtc();

    return db.transaction(() async {
      var untagged = 0;
      if (fromPaddockId != null && fromClassId != null) {
        final available = await headIn(fromPaddockId, fromClassId);
        if (available < head) {
          throw InsufficientHead(available: available, requested: head);
        }
        untagged = available - await _taggedIn(fromPaddockId, fromClassId);
      }

      final links = <_Link>[];
      for (final r in await _resolve(tags)) {
        _checkOrder(r.number, r.status, at);
        final status = r.status;
        final TagRole role;
        if (status == null || !status.isActive) {
          role = TagRole.added;
        } else if (status.paddock?.id == fromPaddockId &&
            status.stockClass?.id == fromClassId) {
          role = TagRole.carried;
        } else {
          throw TagElsewhere(r.number, status);
        }
        links.add((number: r.number, tag: r.tag, role: role, reason: null));
      }

      if (fromPaddockId != null && fromClassId != null) {
        final carried = links.where((l) => l.role == TagRole.carried).length;
        if (head - carried > untagged) {
          throw UntaggedShortfall(untagged: untagged, needed: head - carried);
        }
      }

      return _append(
        kind: kind,
        head: head,
        at: at,
        fromPaddockId: fromPaddockId,
        fromClassId: fromClassId,
        toPaddockId: toPaddockId,
        toClassId: toClassId,
        endState: endState,
        note: note,
        links: links,
      );
    });
  }

  /// Tags head already standing in a mob, as a tag event.
  Future<String> applyTags({
    required String paddockId,
    required String classId,
    required List<TagNumber> tags,
    String? note,
    DateTime? occurredAt,
  }) async {
    if (tags.isEmpty) {
      throw ArgumentError.value(tags, 'tags', 'must not be empty');
    }
    _checkTags(tags, tags.length);
    final at = occurredAt?.toUtc() ?? DateTime.now().toUtc();

    return db.transaction(() async {
      final links = <_Link>[];
      for (final r in await _resolve(tags)) {
        _checkOrder(r.number, r.status, at);
        if (r.status case final s? when s.isActive) {
          throw TagElsewhere(r.number, s);
        }
        links.add((
          number: r.number,
          tag: r.tag,
          role: TagRole.added,
          reason: null,
        ));
      }

      final untagged =
          await headIn(paddockId, classId) -
          await _taggedIn(paddockId, classId);
      if (tags.length > untagged) {
        throw UntaggedShortfall(untagged: untagged, needed: tags.length);
      }

      return _append(
        kind: MovementKind.tag,
        head: tags.length,
        at: at,
        fromPaddockId: paddockId,
        fromClassId: classId,
        toPaddockId: paddockId,
        toClassId: classId,
        note: note,
        links: links,
      );
    });
  }

  /// [replacement] goes on the same animal, so the mob's tagged count holds.
  Future<String> replaceTag(
    String tagId,
    TagNumber replacement, {
    required TagReason reason,
    String? note,
    DateTime? occurredAt,
  }) async {
    final at = occurredAt?.toUtc() ?? DateTime.now().toUtc();

    return db.transaction(() async {
      final old = await _activeStatus(tagId);
      _checkOrder(old.tag.tagNumber, old, at);
      if (old.tag.tagNumber == replacement) {
        throw ArgumentError.value(
          replacement,
          'replacement',
          'is the same tag',
        );
      }
      final r = (await _resolve([replacement])).single;
      _checkOrder(r.number, r.status, at);
      if (r.status case final s? when s.isActive) {
        throw TagElsewhere(replacement, s);
      }

      return _append(
        kind: MovementKind.tag,
        head: 1,
        at: at,
        fromPaddockId: old.paddock!.id,
        fromClassId: old.stockClass!.id,
        toPaddockId: old.paddock!.id,
        toClassId: old.stockClass!.id,
        note: note,
        links: [
          (
            number: old.tag.tagNumber,
            tag: old.tag,
            role: TagRole.removed,
            reason: reason,
          ),
          (number: replacement, tag: r.tag, role: TagRole.added, reason: null),
        ],
      );
    });
  }

  /// The animal stays in its mob's head count, untagged.
  Future<String> cancelTag(
    String tagId, {
    required TagReason reason,
    String? note,
    DateTime? occurredAt,
  }) async {
    final at = occurredAt?.toUtc() ?? DateTime.now().toUtc();

    return db.transaction(() async {
      final status = await _activeStatus(tagId);
      _checkOrder(status.tag.tagNumber, status, at);
      return _append(
        kind: MovementKind.tag,
        head: 1,
        at: at,
        fromPaddockId: status.paddock!.id,
        fromClassId: status.stockClass!.id,
        toPaddockId: status.paddock!.id,
        toClassId: status.stockClass!.id,
        note: note,
        links: [
          (
            number: status.tag.tagNumber,
            tag: status.tag,
            role: TagRole.removed,
            reason: reason,
          ),
        ],
      );
    });
  }

  Future<TagStatus> _activeStatus(String tagId) async {
    final status = (await _statusesOf([tagId]))[tagId];
    if (status == null || !status.isActive) {
      throw StateError('Tag $tagId is not on the property');
    }
    return status;
  }

  Future<void> _checkTwins(
    String? fromPaddockId,
    String? fromClassId,
    String? toPaddockId,
    String? toClassId,
  ) async {
    if (fromPaddockId == null || fromPaddockId != toPaddockId) {
      throw ArgumentError.value(
        toPaddockId,
        'toPaddockId',
        'must be the paddock it is marked in',
      );
    }
    final rows = await (db.select(
      db.livestockClasses,
    )..where((c) => c.id.isIn([?fromClassId, ?toClassId]))).get();
    final byId = {for (final c in rows) c.id: c};
    final from = byId[fromClassId];
    final to = byId[toClassId];
    if (from == null ||
        to == null ||
        (to.readyToSellOfClassId != from.id &&
            from.readyToSellOfClassId != to.id)) {
      throw ArgumentError.value(
        toClassId,
        'toClassId',
        'is not $fromClassId or its ready-to-sell twin',
      );
    }
  }

  static void _checkTags(List<TagNumber> tags, int head) {
    if (tags.length > head) {
      throw ArgumentError.value(tags.length, 'tags', 'outnumber the head');
    }
    if (tags.toSet().length < tags.length) {
      throw ArgumentError.value(tags, 'tags', 'name a tag twice');
    }
  }

  static void _checkOrder(TagNumber number, TagStatus? status, DateTime at) {
    if (status != null && status.occurredAt.isAfter(at)) {
      throw ArgumentError.value(
        at,
        'occurredAt',
        'is before $number last moved',
      );
    }
  }

  /// One movement and its tag links, in one batch. A tag seen for the first
  /// time gets its row here.
  Future<String> _append({
    required MovementKind kind,
    required int head,
    required DateTime at,
    String? fromPaddockId,
    String? fromClassId,
    String? toPaddockId,
    String? toClassId,
    EndState? endState,
    String? note,
    List<_Link> links = const [],
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();

    await db.batch((batch) {
      batch.insert(
        db.movements,
        MovementsCompanion.insert(
          id: id,
          createdAt: now,
          updatedAt: now,
          occurredAt: at,
          kind: kind,
          head: head,
          actorId: localActorId,
          fromPaddockId: Value(fromPaddockId),
          fromClassId: Value(fromClassId),
          toPaddockId: Value(toPaddockId),
          toClassId: Value(toClassId),
          endState: Value(endState),
          note: Value(note),
        ),
      );

      for (final link in links) {
        var tagId = link.tag?.id;
        if (tagId == null) {
          tagId = _uuid.v4();
          batch.insert(
            db.livestockTags,
            LivestockTagsCompanion.insert(
              id: tagId,
              createdAt: now,
              updatedAt: now,
              scheme: link.number.scheme,
              number: link.number.value,
            ),
          );
        }
        batch.insert(
          db.movementTags,
          MovementTagsCompanion.insert(
            id: _uuid.v4(),
            createdAt: now,
            updatedAt: now,
            movementId: id,
            tagId: tagId,
            role: link.role,
            reason: Value(link.reason),
          ),
        );
      }
    });

    return id;
  }

  /// Each number's tag row, if it has one, and where that tag is.
  Future<List<_Resolved>> _resolve(List<TagNumber> numbers) async {
    if (numbers.isEmpty) return const [];
    final rows = await (db.select(
      db.livestockTags,
    )..where((t) => t.number.isIn({for (final n in numbers) n.value}))).get();
    final tags = {for (final t in rows) t.tagNumber: t};
    final statuses = await _statusesOf([for (final t in tags.values) t.id]);

    return [
      for (final n in numbers)
        (number: n, tag: tags[n], status: statuses[tags[n]?.id]),
    ];
  }

  Future<int> _taggedIn(String paddockId, String classId) async {
    final row = await db
        .customSelect(
          '''
          SELECT COUNT(*) AS c FROM ($_tagLatest)
           WHERE role <> 'removed' AND to_paddock_id = ?1 AND to_class_id = ?2
          ''',
          variables: [Variable<String>(paddockId), Variable<String>(classId)],
          readsFrom: {db.movementTags, db.movements},
        )
        .getSingle();
    return row.read<int>('c');
  }

  /// Tags with their latest link, narrowed by [filter] on `t` (the tag) and
  /// `l` (the link).
  Selectable<QueryRow> _tagRows([
    String filter = '',
    List<Variable> variables = const [],
  ]) => db.customSelect(
    '''
    SELECT t.*, l.role, l.reason, l.movement_id, l.end_state,
           l.to_paddock_id, l.to_class_id, l.occurred_at
      FROM livestock_tags t JOIN ($_tagLatest) l ON l.tag_id = t.id
     WHERE t.deleted_at IS NULL $filter
    ''',
    variables: variables,
    readsFrom: {
      db.livestockTags,
      db.movementTags,
      db.movements,
      ..._labelTables,
    },
  );

  Future<List<TagStatus>> _statuses(List<QueryRow> rows) async {
    if (rows.isEmpty) return [];

    final paddocks = {
      for (final p in await db.select(db.paddocks).get()) p.id: p,
    };
    final properties = {
      for (final p in await db.select(db.properties).get()) p.id: p,
    };
    final classes = await _classesById();
    final successors = await _addedIn({
      for (final row in rows)
        if (row.read<String>('role') == TagRole.removed.name)
          row.read<String>('movement_id'),
    });

    final statuses = <TagStatus>[];
    for (final row in rows) {
      final role = TagRole.values.byName(row.read<String>('role'));
      final paddock = paddocks[row.read<String?>('to_paddock_id')];
      statuses.add(
        TagStatus(
          tag: db.livestockTags.map(row.data),
          role: role,
          reason: _byName(TagReason.values, row.read<String?>('reason')),
          endState: _byName(EndState.values, row.read<String?>('end_state')),
          occurredAt: row.read<DateTime>('occurred_at'),
          paddock: paddock,
          property: properties[paddock?.propertyId],
          stockClass: classes[row.read<String?>('to_class_id')],
          replacedBy: role == TagRole.removed
              ? successors[row.read<String>('movement_id')]
              : null,
        ),
      );
    }
    return statuses;
  }

  static T? _byName<T extends Enum>(List<T> values, String? name) =>
      name == null ? null : values.byName(name);

  /// The tag each movement added, which for a replacement is the new tag.
  Future<Map<String, LivestockTag>> _addedIn(Set<String> movementIds) async {
    if (movementIds.isEmpty) return const {};
    final rows =
        await (db.select(db.movementTags).join([
                innerJoin(
                  db.livestockTags,
                  db.livestockTags.id.equalsExp(db.movementTags.tagId),
                ),
              ])
              ..where(db.movementTags.movementId.isIn(movementIds))
              ..where(db.movementTags.role.equalsValue(TagRole.added))
              ..where(db.movementTags.deletedAt.isNull()))
            .get();
    return {
      for (final row in rows)
        row.readTable(db.movementTags).movementId: row.readTable(
          db.livestockTags,
        ),
    };
  }

  Future<Map<String, TagStatus>> _statusesOf(List<String> tagIds) async {
    if (tagIds.isEmpty) return const {};
    final rows = await _tagRows(
      'AND t.id IN (${[for (var i = 1; i <= tagIds.length; i++) '?$i'].join(', ')})',
      [for (final id in tagIds) Variable<String>(id)],
    ).get();
    return {for (final s in await _statuses(rows)) s.tag.id: s};
  }

  /// The tagged head standing in a paddock, by class and then number.
  Stream<List<TagStatus>> watchTagsIn(String paddockId) => _remembered(
    'tags:$paddockId',
    _tagsIn(paddockId).watch().asyncMap(_mobOrder),
  );

  Future<List<TagStatus>> tagsIn(String paddockId) async =>
      _mobOrder(await _tagsIn(paddockId).get());

  Selectable<QueryRow> _tagsIn(String paddockId) => _tagRows(
    'AND $_isActive AND l.to_paddock_id = ?1',
    [Variable<String>(paddockId)],
  );

  Future<List<TagStatus>> _mobOrder(List<QueryRow> rows) async {
    final statuses = await _statuses(rows);
    return statuses..sort((a, b) {
      final byClass = switch ((a.stockClass, b.stockClass)) {
        (final x?, final y?) => StockClass.compare(x, y),
        _ => 0,
      };
      return byClass != 0 ? byClass : a.tag.number.compareTo(b.tag.number);
    });
  }

  /// Every tag ever recorded, those still on the property first.
  Stream<List<TagStatus>> watchTags() =>
      _tagRows().watch().asyncMap((rows) async {
        final statuses = await _statuses(rows);
        return statuses..sort((a, b) {
          if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
          return a.tag.number.compareTo(b.tag.number);
        });
      });

  /// Emits null for an unknown tag, which a deep link can name.
  Stream<TagStatus?> watchTag(String id) => _remembered(
    'tag:$id',
    _tagRows('AND t.id = ?1', [
      Variable<String>(id),
    ]).watch().asyncMap((rows) async => (await _statuses(rows)).firstOrNull),
  );

  /// What a typed or scanned number already is, or null if it is new here.
  Future<TagStatus?> tagStatusByNumber(TagNumber number) async =>
      (await _resolve([number])).single.status;

  Future<String> createProperty(
    String name, {
    String? pic,
    Boundary? boundary,
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    await db
        .into(db.properties)
        .insert(
          PropertiesCompanion.insert(
            id: id,
            createdAt: now,
            updatedAt: now,
            name: name,
            pic: Value(pic),
            boundary: Value(boundary?.toGeoJson()),
          ),
        );
    return id;
  }

  /// With a [boundary], the paddock's area is the boundary's, whatever
  /// [hectares] says.
  Future<String> createPaddock(
    String propertyId,
    String name, {
    double hectares = 0,
    Boundary? boundary,
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    await db
        .into(db.paddocks)
        .insert(
          PaddocksCompanion.insert(
            id: id,
            createdAt: now,
            updatedAt: now,
            propertyId: propertyId,
            name: name,
            hectares: Value(boundary?.hectares ?? hectares),
            boundary: Value(boundary?.toGeoJson()),
          ),
        );
    return id;
  }

  /// Draws the paddock as [boundary], its area following, or rubs the
  /// boundary out and leaves the area as it was.
  Future<void> setPaddockBoundary(String id, Boundary? boundary) =>
      (db.update(db.paddocks)..where((p) => p.id.equals(id))).write(
        PaddocksCompanion(
          boundary: Value(boundary?.toGeoJson()),
          hectares: boundary == null
              ? const Value.absent()
              : Value(boundary.hectares),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );

  Future<void> setPropertyBoundary(String id, Boundary? boundary) =>
      (db.update(db.properties)..where((p) => p.id.equals(id))).write(
        PropertiesCompanion(
          boundary: Value(boundary?.toGeoJson()),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );

  /// Boundaries for [propertyId] and its paddocks, and paddocks new with
  /// them, written together or not at all: a paddock and the property widened
  /// to take it in, or what a file held. Returns the new paddocks' ids.
  Future<List<String>> setBoundaries(
    String propertyId, {
    Boundary? property,
    Map<String, Boundary> paddocks = const {},
    List<(String name, Boundary boundary)> newPaddocks = const [],
  }) => db.transaction(() async {
    if (property != null) await setPropertyBoundary(propertyId, property);
    for (final MapEntry(key: id, value: boundary) in paddocks.entries) {
      await setPaddockBoundary(id, boundary);
    }
    return [
      for (final (name, boundary) in newPaddocks)
        await createPaddock(propertyId, name, boundary: boundary),
    ];
  });

  Future<List<Property>> properties() =>
      (db.select(db.properties)..where((p) => p.deletedAt.isNull())).get();

  Stream<List<Property>> watchProperties() =>
      (db.select(db.properties)..where((p) => p.deletedAt.isNull())).watch();

  /// Every live paddock, by name.
  Stream<List<Paddock>> watchPaddocks() =>
      (db.select(db.paddocks)
            ..where((p) => p.deletedAt.isNull())
            ..orderBy([(p) => OrderingTerm(expression: p.name)]))
          .watch();

  /// Emits null for an unknown or deleted property, which a deep link can name.
  Stream<Property?> watchProperty(String id) => _remembered(
    'property:$id',
    (db.select(db.properties)
          ..where((p) => p.id.equals(id))
          ..where((p) => p.deletedAt.isNull()))
        .watchSingleOrNull(),
  );

  Future<String> sqliteVersion() async {
    final row = await db
        .customSelect('SELECT sqlite_version() AS v')
        .getSingle();
    return row.read<String>('v');
  }

  Future<int> movementCount() async {
    final row = await db
        .customSelect(
          'SELECT COUNT(*) AS c FROM movements WHERE deleted_at IS NULL',
          readsFrom: {db.movements},
        )
        .getSingle();
    return row.read<int>('c');
  }

  /// Every (paddock, class) the ledger has driven below zero. `record` refuses
  /// to create one locally, so a non-empty result means a merge or a bug.
  Future<List<({String paddockId, String? classId, int head})>>
  negativeBalances() async {
    final rows = await db
        .customSelect(
          '''
          SELECT paddock_id AS pid, class_id AS cid, SUM(delta) AS head
            FROM ($_balances)
           GROUP BY paddock_id, class_id HAVING SUM(delta) < 0
          ''',
          readsFrom: {db.movements},
        )
        .get();
    return [
      for (final row in rows)
        (
          paddockId: row.read<String>('pid'),
          classId: row.read<String?>('cid'),
          head: row.read<int>('head'),
        ),
    ];
  }

  /// Every (paddock, class) holding more tags than head. `record` refuses to
  /// create one locally, so a non-empty result means a merge or a bug.
  Future<List<({String paddockId, String classId, int tagged, int head})>>
  overTaggedMobs() async {
    final rows = await db
        .customSelect(
          '''
          SELECT t.pid, t.cid, t.tagged, COALESCE(SUM(b.delta), 0) AS head
            FROM (SELECT to_paddock_id AS pid, to_class_id AS cid,
                         COUNT(*) AS tagged
                    FROM ($_tagLatest)
                   WHERE role <> 'removed' AND to_paddock_id IS NOT NULL
                   GROUP BY to_paddock_id, to_class_id) t
            LEFT JOIN ($_balances) b
              ON b.paddock_id = t.pid AND b.class_id = t.cid
           GROUP BY t.pid, t.cid, t.tagged
          HAVING t.tagged > COALESCE(SUM(b.delta), 0)
          ''',
          readsFrom: {db.movementTags, db.movements},
        )
        .get();
    return [
      for (final row in rows)
        (
          paddockId: row.read<String>('pid'),
          classId: row.read<String>('cid'),
          tagged: row.read<int>('tagged'),
          head: row.read<int>('head'),
        ),
    ];
  }

  Future<List<Paddock>> paddocksIn(String propertyId) =>
      (db.select(db.paddocks)
            ..where((p) => p.propertyId.equals(propertyId))
            ..where((p) => p.deletedAt.isNull())
            ..orderBy([(p) => OrderingTerm(expression: p.name)]))
          .get();

  /// What a picker offers: the live classes of live templates, in order.
  Future<List<StockClass>> allClasses() async => [
    for (final c in (await _classesById()).values)
      if (c.row.deletedAt == null && c.template.deletedAt == null) c,
  ]..sort(StockClass.compare);

  /// What is actually standing in a paddock right now, for pickers that must
  /// not offer livestock that is not there.
  Future<List<MobLine>> mobsIn(String paddockId) async {
    final rows = await db
        .customSelect(
          '''
          SELECT class_id AS cid, SUM(delta) AS head FROM ($_balances)
           WHERE paddock_id = ?1
           GROUP BY class_id HAVING SUM(delta) > 0
          ''',
          variables: [Variable<String>(paddockId)],
          readsFrom: {db.movements},
        )
        .get();

    final classes = await _classesById();

    final mobs = <MobLine>[];
    for (final row in rows) {
      final stockClass = classes[row.read<String>('cid')];
      if (stockClass == null) continue;
      mobs.add(MobLine(stockClass: stockClass, head: row.read<int>('head')));
    }
    return mobs..sort(_mobsInOrder);
  }

  Future<List<Template>> templates() =>
      (db.select(db.templates)
            ..where((t) => t.deletedAt.isNull())
            ..orderBy([
              (t) => OrderingTerm(expression: t.sortOrder),
              (t) => OrderingTerm(expression: t.name),
            ]))
          .get();

  /// The template editor's view: every live template with its classes, and
  /// the head standing in each class across all paddocks.
  Stream<List<TemplateSummary>> watchTemplates() => db
      .customSelect(
        '''
        SELECT class_id AS cid, SUM(delta) AS head FROM ($_balances)
         GROUP BY class_id HAVING SUM(delta) <> 0
        ''',
        readsFrom: {db.movements, ..._labelTables},
      )
      .watch()
      .asyncMap((rows) async {
        final head = {
          for (final row in rows)
            ?row.read<String?>('cid'): row.read<int>('head'),
        };
        final classes = await allClasses();
        return [
          for (final template in await templates())
            TemplateSummary(
              template: template,
              classes: [
                for (final c in classes)
                  if (c.template.id == template.id) c,
              ],
              head: head,
            ),
        ];
      });

  Future<String> createTemplate(String name, {required Species species}) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final next = await db
        .customSelect(
          'SELECT COALESCE(MAX(sort_order) + 1, 0) AS n FROM templates',
          readsFrom: {db.templates},
        )
        .getSingle();
    await db
        .into(db.templates)
        .insert(
          TemplatesCompanion.insert(
            id: id,
            createdAt: now,
            updatedAt: now,
            name: name,
            sortOrder: Value(next.read<int>('n')),
            species: Value(species),
          ),
        );
    return id;
  }

  Future<void> updateTemplate(
    String id, {
    required String name,
    required Species species,
  }) => (db.update(db.templates)..where((t) => t.id.equals(id))).write(
    TemplatesCompanion(
      name: Value(name),
      species: Value(species),
      updatedAt: Value(DateTime.now().toUtc()),
    ),
  );

  /// Refused while head stands in any of its classes.
  Future<void> removeTemplate(String id) => db.transaction(() async {
    final classes =
        await (db.select(db.livestockClasses)
              ..where((c) => c.templateId.equals(id))
              ..where((c) => c.deletedAt.isNull()))
            .get();
    final ids = [for (final c in classes) c.id];
    await _checkEmpty(ids);
    final now = DateTime.now().toUtc();
    await _retireClasses(ids, now);
    await (db.update(db.templates)..where((t) => t.id.equals(id))).write(
      TemplatesCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  });

  Future<String> createClass(
    String templateId, {
    required String kind,
    String? breed,
    String? ageBand,
    String? agesIntoClassId,
    bool readyToSell = false,
  }) => db.transaction(() async {
    final now = DateTime.now().toUtc();
    final next = await db
        .customSelect(
          'SELECT COALESCE(MAX(sort_order) + 1, 0) AS n '
          'FROM livestock_classes WHERE template_id = ?1',
          variables: [Variable<String>(templateId)],
          readsFrom: {db.livestockClasses},
        )
        .getSingle();
    final row = LivestockClassesCompanion.insert(
      id: _uuid.v4(),
      createdAt: now,
      updatedAt: now,
      templateId: templateId,
      kind: kind,
      breed: Value(breed),
      ageBand: Value(ageBand),
      agesIntoClassId: Value(agesIntoClassId),
      sortOrder: Value(next.read<int>('n')),
    );
    await db.into(db.livestockClasses).insert(row);
    if (readyToSell) await _insertTwin(row);
    return row.id.value;
  });

  /// Keeps the class's ready-to-sell twin in step. Turning ready to sell off
  /// is refused while the twin holds head, and turning it back on restores the
  /// same twin, so its history still names it.
  Future<void> updateClass(
    String id, {
    required String kind,
    String? breed,
    String? ageBand,
    String? agesIntoClassId,
    required bool readyToSell,
  }) => db.transaction(() async {
    final now = DateTime.now().toUtc();
    final names = LivestockClassesCompanion(
      kind: Value(kind),
      breed: Value(breed),
      ageBand: Value(ageBand),
      updatedAt: Value(now),
    );
    await (db.update(db.livestockClasses)..where((c) => c.id.equals(id))).write(
      names.copyWith(agesIntoClassId: Value(agesIntoClassId)),
    );

    final twin =
        await (db.select(db.livestockClasses)
              ..where((c) => c.readyToSellOfClassId.equals(id))
              ..limit(1))
            .getSingleOrNull();
    if (twin == null) {
      if (!readyToSell) return;
      final base = await (db.select(
        db.livestockClasses,
      )..where((c) => c.id.equals(id))).getSingle();
      await _insertTwin(
        base
            .toCompanion(false)
            .copyWith(createdAt: Value(now), updatedAt: Value(now)),
      );
    } else if (readyToSell) {
      await (db.update(db.livestockClasses)..where((c) => c.id.equals(twin.id)))
          .write(names.copyWith(deletedAt: const Value(null)));
    } else if (twin.deletedAt == null) {
      await _checkEmpty([twin.id]);
      await _retireClasses([twin.id], now);
    }
  });

  /// Takes its ready-to-sell twin with it. Refused while either holds head.
  Future<void> removeClass(String id) => db.transaction(() async {
    final twins =
        await (db.select(db.livestockClasses)
              ..where((c) => c.readyToSellOfClassId.equals(id))
              ..where((c) => c.deletedAt.isNull()))
            .get();
    final ids = [id, for (final t in twins) t.id];
    await _checkEmpty(ids);
    await _retireClasses(ids, DateTime.now().toUtc());
  });

  /// Puts the live templates in the order of [ids], which names each once.
  Future<void> reorderTemplates(List<String> ids) => db.transaction(() async {
    final order = {for (final t in await templates()) t.id: t.sortOrder};
    _checkNamesEach(ids, order.keys);
    final now = DateTime.now().toUtc();
    for (final (i, id) in ids.indexed) {
      if (order[id] == i) continue;
      await (db.update(db.templates)..where((t) => t.id.equals(id))).write(
        TemplatesCompanion(sortOrder: Value(i), updatedAt: Value(now)),
      );
    }
  });

  /// Puts a template's live classes in the order of [ids], which names each
  /// once, and their ready-to-sell twins in the same order after them.
  Future<void> reorderClasses(String templateId, List<String> ids) =>
      db.transaction(() async {
        final classes =
            await (db.select(db.livestockClasses)
                  ..where((c) => c.templateId.equals(templateId))
                  ..where((c) => c.readyToSellOfClassId.isNull())
                  ..where((c) => c.deletedAt.isNull()))
                .get();
        final order = {for (final c in classes) c.id: c.sortOrder};
        _checkNamesEach(ids, order.keys);
        final now = DateTime.now().toUtc();
        for (final (i, id) in ids.indexed) {
          if (order[id] == i) continue;
          // Retired twins too, so one restored comes back in its place.
          await (db.update(db.livestockClasses)..where(
                (c) => c.id.equals(id) | c.readyToSellOfClassId.equals(id),
              ))
              .write(
                LivestockClassesCompanion(
                  sortOrder: Value(i),
                  updatedAt: Value(now),
                ),
              );
        }
      });

  /// A list reordered from a stale view would leave something out.
  static void _checkNamesEach(List<String> ids, Iterable<String> live) {
    if (ids.length != live.length || !ids.toSet().containsAll(live)) {
      throw ArgumentError.value(ids, 'ids', 'Must name each of $live once');
    }
  }

  /// [base] under a new id, holding its head that are ready to sell.
  Future<void> _insertTwin(LivestockClassesCompanion base) => db
      .into(db.livestockClasses)
      .insert(
        base.copyWith(
          id: Value(_uuid.v4()),
          agesIntoClassId: const Value(null),
          readyToSellOfClassId: Value(base.id.value),
        ),
      );

  Future<void> _checkEmpty(List<String> classIds) async {
    if (classIds.isEmpty) return;
    final placeholders = [
      for (var i = 1; i <= classIds.length; i++) '?$i',
    ].join(', ');
    final rows = await db
        .customSelect(
          '''
          SELECT class_id FROM ($_balances)
           WHERE class_id IN ($placeholders)
           GROUP BY class_id HAVING SUM(delta) <> 0
          ''',
          variables: [for (final id in classIds) Variable<String>(id)],
          readsFrom: {db.movements},
        )
        .get();
    if (rows.isNotEmpty) {
      throw StateError('Head still stand in ${rows.length} of $classIds');
    }
  }

  /// Soft-deletes [ids] and clears any ageing chain pointing at them, which
  /// would otherwise preselect a class the Age form no longer lists.
  Future<void> _retireClasses(List<String> ids, DateTime now) async {
    if (ids.isEmpty) return;
    await (db.update(db.livestockClasses)..where((c) => c.id.isIn(ids))).write(
      LivestockClassesCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
    await (db.update(
      db.livestockClasses,
    )..where((c) => c.agesIntoClassId.isIn(ids))).write(
      LivestockClassesCompanion(
        agesIntoClassId: const Value(null),
        updatedAt: Value(now),
      ),
    );
  }

  /// Seeds the built-in templates from the asset, where a class's key is
  /// `template/class`. `agesInto` names one, so a chain can cross templates.
  Future<void> seedTemplatesIfEmpty() async {
    final existing = await db.select(db.templates).get();
    if (existing.isNotEmpty) return;

    final raw = await rootBundle.loadString(
      'assets/templates/default_templates.json',
    );
    final templates = (jsonDecode(raw) as List<dynamic>)
        .cast<Map<String, dynamic>>();
    List<Map<String, dynamic>> classesOf(Map<String, dynamic> template) =>
        (template['classes'] as List<dynamic>).cast<Map<String, dynamic>>();

    // Allocated up front, so a chain can point at a class not inserted yet.
    final ids = {
      for (final t in templates)
        for (final c in classesOf(t)) '${t['key']}/${c['key']}': _uuid.v4(),
    };
    String classId(String key) =>
        ids[key] ?? (throw FormatException('No default class $key'));
    final now = DateTime.now().toUtc();

    await db.transaction(() async {
      for (final (i, t) in templates.indexed) {
        final templateId = _uuid.v4();
        await db
            .into(db.templates)
            .insert(
              TemplatesCompanion.insert(
                id: templateId,
                createdAt: now,
                updatedAt: now,
                name: t['name'] as String,
                isBuiltIn: const Value(true),
                sortOrder: Value(i),
                species: Value(Species.values.byName(t['species'] as String)),
              ),
            );

        for (final (j, c) in classesOf(t).indexed) {
          final agesInto = c['agesInto'] as String?;
          final row = LivestockClassesCompanion.insert(
            id: classId('${t['key']}/${c['key']}'),
            createdAt: now,
            updatedAt: now,
            templateId: templateId,
            kind: c['kind'] as String,
            breed: Value(c['breed'] as String?),
            ageBand: Value(c['ageBand'] as String?),
            agesIntoClassId: Value(agesInto == null ? null : classId(agesInto)),
            sortOrder: Value(j),
          );
          await db.into(db.livestockClasses).insert(row);
          if (c['readyToSell'] == true) await _insertTwin(row);
        }
      }
    });
  }
}
