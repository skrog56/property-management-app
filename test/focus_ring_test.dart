import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:property_management_app/app/theme.dart';
import 'package:property_management_app/data/app_database.dart';
import 'package:property_management_app/data/livestock_repository.dart';
import 'package:property_management_app/shell/focus_ring.dart';

import 'support.dart';

/// The ring the [Ringed] around [row] draws.
BorderSide ringOf(WidgetTester tester, Finder row) =>
    ((tester
                        .widget<DecoratedBox>(
                          find
                              .descendant(
                                of: find
                                    .ancestor(
                                      of: row,
                                      matching: find.byType(Ringed),
                                    )
                                    .first,
                                matching: find.byType(DecoratedBox),
                              )
                              .first,
                        )
                        .decoration
                    as ShapeDecoration)
                .shape
            as OutlinedBorder)
        .side;

/// Whether what [box] paints holds a ring in [color] whose bounds take in
/// [at], given in [box]'s own coordinates, and lie within [within].
Matcher ringAround(Color color, Offset at, {Rect? within}) =>
    (paints..something((method, args) {
          final paint = args.whereType<Paint>().firstOrNull;
          if (paint == null || paint.color.toARGB32() != color.toARGB32()) {
            return false;
          }
          final bounds = switch (args.first) {
            final Path path => path.getBounds(),
            final RRect rrect => rrect.outerRect,
            final Rect rect => rect,
            _ => null,
          };
          return bounds != null &&
              bounds.contains(at) &&
              (within == null ||
                  within.inflate(0.01).expandToInclude(bounds) ==
                      within.inflate(0.01));
        }))
        as Matcher;

/// Where [item] lies in [box], in [box]'s own coordinates.
Rect rectIn(WidgetTester tester, Finder box, Finder item) =>
    tester.getRect(item).shift(-tester.getTopLeft(box));

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('every kind of button is ringed while focused, '
        '${brightness.name}', (tester) async {
      final theme = buildTheme(brightness);
      final colors = theme.colorScheme;
      final nodes = List.generate(6, (_) => FocusNode());
      addTearDown(() {
        for (final node in nodes) {
          node.dispose();
        }
      });
      void tap() {}
      final buttons = <String, Widget>{
        'icon': IconButton(
          focusNode: nodes[0],
          onPressed: tap,
          icon: const Icon(Icons.add),
        ),
        'text': TextButton(
          focusNode: nodes[1],
          onPressed: tap,
          child: const Text('text'),
        ),
        'filled': FilledButton(
          focusNode: nodes[2],
          onPressed: tap,
          child: const Text('filled'),
        ),
        'elevated': ElevatedButton(
          focusNode: nodes[3],
          onPressed: tap,
          child: const Text('elevated'),
        ),
        'outlined': OutlinedButton(
          focusNode: nodes[4],
          onPressed: tap,
          child: const Text('outlined'),
        ),
        'action': FloatingActionButton.extended(
          focusNode: nodes[5],
          onPressed: tap,
          label: const Text('action'),
        ),
      };
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Column(
              children: [
                for (final MapEntry(:key, :value) in buttons.entries)
                  KeyedSubtree(key: ValueKey(key), child: value),
              ],
            ),
          ),
        ),
      );

      /// The outline the button [name] draws.
      BorderSide outline(String name) =>
          (tester
                      .widget<Material>(
                        find
                            .descendant(
                              of: find.byKey(ValueKey(name)),
                              matching: find.byType(Material),
                            )
                            .first,
                      )
                      .shape!
                  as OutlinedBorder)
              .side;

      final names = buttons.keys.toList();
      for (final (i, name) in names.indexed) {
        nodes[i].requestFocus();
        await tester.pumpAndSettle();
        expect(outline(name).color, colors.primary, reason: name);
        expect(outline(name).width, 2, reason: name);
        for (final other in names.where((n) => n != name)) {
          expect(
            outline(other),
            other == 'outlined'
                ? BorderSide(color: colors.outline)
                : BorderSide.none,
            reason: '$other while $name is focused',
          );
        }
      }
    });
  }

  testWidgets('a row is ringed while it has the focus, not while a button '
      'in it has', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: ListView(
            children: [
              for (final name in ['first', 'second'])
                Ringed(
                  shape: Ringed.tile,
                  child: ListTile(
                    onTap: () {},
                    title: Text(name),
                    trailing: IconButton(
                      tooltip: 'More on $name',
                      onPressed: () {},
                      icon: const Icon(Icons.more_vert),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    BorderSide ring(String name) => ringOf(tester, find.text(name));

    expect(ring('first'), BorderSide.none);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(ring('first').width, 2);
    expect(ring('second'), BorderSide.none);

    // Onto its own button, which rings itself.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(ring('first'), BorderSide.none);
    expect(ring('second'), BorderSide.none);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(ring('second').width, 2);
  });

  testPage("a property's card is ringed while it has the focus", (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = LivestockRepository(db);
    await repo.createProperty('Riverbend Downs');
    await pumpRouted(tester, repository: repo, width: 1300);
    final card = find.text('Riverbend Downs');

    expect(ringOf(tester, card), BorderSide.none);
    for (var i = 0; i < 20 && ringOf(tester, card) == BorderSide.none; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(ringOf(tester, card).width, 2);
  });

  testWidgets('a link is ringed outside its letters', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: Ringed(
            shape: Ringed.link,
            child: InkWell(onTap: () {}, child: const Text('Open')),
          ),
        ),
      ),
    );
    expect(ringOf(tester, find.text('Open')).style, BorderStyle.none);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final ring = ringOf(tester, find.text('Open'));
    expect(ring.width, 2);
    expect(ring.strokeAlign, BorderSide.strokeAlignOutside);
  });

  for (final (name, location, width, bar, first, second) in [
    ("a phone's bar", '/', 360.0, NavigationBar, 'Home', 'Properties'),
  ]) {
    testPage('$name is ringed where the focus is', (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await pumpRouted(
        tester,
        repository: LivestockRepository(db),
        location: location,
        width: width,
      );
      Finder item(String label) =>
          find.descendant(of: find.byType(bar), matching: find.text(label));

      expect(ringOf(tester, item(first)), BorderSide.none);
      for (var i = 0; i < 40 && ringOf(tester, item(first)).width != 2; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(ringOf(tester, item(first)).width, 2);
      expect(ringOf(tester, item(second)), BorderSide.none);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(ringOf(tester, item(first)), BorderSide.none);
      expect(ringOf(tester, item(second)).width, 2);
    });
  }

  testWidgets('every kind of chip is ringed while focused, and keeps its '
      'size', (tester) async {
    final theme = buildTheme(Brightness.light);
    final chips = <String, Widget>{
      'filter': FilterChip(label: const Text('filter'), onSelected: (_) {}),
      'choice': ChoiceChip(
        label: const Text('choice'),
        selected: false,
        onSelected: (_) {},
      ),
      'input': InputChip(label: const Text('input'), onPressed: () {}),
      'action': ActionChip(label: const Text('action'), onPressed: () {}),
    };
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Column(
            children: [
              for (final MapEntry(:key, :value) in chips.entries)
                KeyedSubtree(key: ValueKey(key), child: value),
            ],
          ),
        ),
      ),
    );
    BorderSide outline(String name) =>
        (tester
                    .widget<Material>(
                      find
                          .descendant(
                            of: find.byKey(ValueKey(name)),
                            matching: find.byType(Material),
                          )
                          .first,
                    )
                    .shape!
                as OutlinedBorder)
            .side;
    final unfocused = {for (final name in chips.keys) name: outline(name)};
    final sizes = {
      for (final name in chips.keys)
        name: tester.getSize(find.byKey(ValueKey(name))),
    };

    for (final name in chips.keys) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(outline(name).color, theme.colorScheme.primary, reason: name);
      expect(outline(name).width, 2, reason: name);
      expect(
        tester.getSize(find.byKey(ValueKey(name))),
        sizes[name],
        reason: name,
      );
      for (final other in chips.keys.where((n) => n != name)) {
        expect(outline(other), unfocused[other], reason: other);
      }
    }
    // Each kind keeps its own outline while not focused.
    expect(unfocused['filter']!.color, theme.colorScheme.outlineVariant);
  });

  testPage("Settings' tabs are ringed at their edge", (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await pumpRouted(
      tester,
      repository: LivestockRepository(db),
      location: '/settings',
      width: 1300,
    );
    final primary = buildTheme(Brightness.light).colorScheme.primary;
    final bar = find.byType(TabBar);
    Finder inBar(String label) =>
        find.descendant(of: bar, matching: find.text(label));
    Rect tab(String label) => rectIn(
      tester,
      bar,
      find.ancestor(of: inBar(label), matching: find.byType(InkWell)).first,
    );
    Matcher ringed(String label) => ringAround(
      primary,
      // Near its edge, well clear of the label.
      tab(label).centerLeft + const Offset(8, 0),
      within: tab(label),
    );

    final box = tester.renderObject(bar);
    for (var i = 0; i < 40; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      if (FocusManager.instance.primaryFocus?.rect ==
          tab('Settings').shift(tester.getTopLeft(bar))) {
        break;
      }
    }
    expect(box, ringed('Settings'));
    expect(box, isNot(ringed('Data')));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(box, isNot(ringed('Settings')));
    expect(box, ringed('Data'));
  });

  testWidgets("a segmented button's segment is ringed at its edge", (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: SegmentedButton<int>(
            segments: [
              for (final (i, label) in ['One', 'Two'].indexed)
                ButtonSegment(
                  value: i,
                  label: Ringed(fromAbove: true, child: Text(label)),
                ),
            ],
            selected: const {0},
            onSelectionChanged: (_) {},
          ),
        ),
      ),
    );
    final primary = buildTheme(Brightness.light).colorScheme.primary;
    final bar = find.byType(SegmentedButton<int>);
    final box = tester.renderObject(bar);
    Rect segment(String label) => rectIn(
      tester,
      bar,
      find.ancestor(of: find.text(label), matching: find.byType(TextButton)),
    );
    // Near the segment's left edge, well clear of its label, and within it.
    Matcher ringed(String label) => ringAround(
      primary,
      segment(label).centerLeft + const Offset(10, 0),
      within: segment(label),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(box, ringed('One'));
    expect(box, isNot(ringed('Two')));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(box, isNot(ringed('One')));
    expect(box, ringed('Two'));
  });
}
