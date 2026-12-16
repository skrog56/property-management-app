import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:property_management_app/shell/adaptive_scaffold.dart';
import 'package:property_management_app/shell/trail_bar.dart';

const _destinations = [
  AppDestination(
    label: 'Platform',
    icon: Icons.verified_outlined,
    selectedIcon: Icons.verified,
  ),
  AppDestination(
    label: 'Paddocks',
    icon: Icons.grass_outlined,
    selectedIcon: Icons.grass,
  ),
  AppDestination(
    label: 'About',
    icon: Icons.info_outline,
    selectedIcon: Icons.info,
  ),
];

const _withSecondary = [
  ..._destinations,
  AppDestination(
    label: 'Templates',
    icon: Icons.list_alt_outlined,
    selectedIcon: Icons.list_alt,
    secondary: true,
  ),
  AppDestination(
    label: 'Developer',
    icon: Icons.developer_mode_outlined,
    selectedIcon: Icons.developer_mode,
    secondary: true,
  ),
];

/// Renders the shell at a specific window width, the way a resized desktop
/// window or a rotated tablet would present it.
Future<void> _pumpAtWidth(
  WidgetTester tester,
  double width, {
  List<AppDestination> destinations = _destinations,
  int selectedIndex = 0,
  ValueChanged<int>? onDestinationSelected,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = Size(width, 900);
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: AdaptiveScaffold(
        destinations: destinations,
        selectedIndex: selectedIndex,
        onDestinationSelected: onDestinationSelected ?? (_) {},
        body: const Center(child: Text('body')),
        appBar: AppBar(title: Text(destinations[selectedIndex].label)),
        title: 'App',
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('AdaptiveScaffold', () {
    testWidgets('uses a bottom navigation bar on a compact window', (
      tester,
    ) async {
      await _pumpAtWidth(tester, 420);

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
    });

    testWidgets('switches to a collapsed rail on a medium window', (
      tester,
    ) async {
      await _pumpAtWidth(tester, 700);

      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(NavigationRail), findsOneWidget);

      expect(find.byType(ExtendedRail), findsNothing);
    });

    testWidgets('extends the rail once the window is expanded', (tester) async {
      await _pumpAtWidth(tester, 1000);

      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.byType(ExtendedRail), findsOneWidget);
    });

    testWidgets('spans icon and label with one hover target when extended', (
      tester,
    ) async {
      await _pumpAtWidth(tester, 1000);

      final target = find.ancestor(
        of: find.text('Paddocks'),
        matching: find.byType(InkWell),
      );
      final ink = tester.getRect(target);

      expect(
        ink.contains(tester.getCenter(find.byIcon(Icons.grass_outlined))),
        isTrue,
      );
      expect(
        ink.right,
        greaterThan(tester.getRect(find.text('Paddocks')).right),
      );
    });

    testWidgets('reports extended rail taps to the caller', (tester) async {
      final tapped = <int>[];
      await _pumpAtWidth(tester, 1000, onDestinationSelected: tapped.add);

      await tester.tap(find.byIcon(Icons.info_outline));
      await tester.pumpAndSettle();

      expect(tapped, [2]);
    });

    testWidgets('shows the page bar it is given on a phone', (tester) async {
      await _pumpAtWidth(tester, 420);

      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Platform'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('keeps the page bar beside the rail, under the app header', (
      tester,
    ) async {
      await _pumpAtWidth(tester, 1000);

      Rect barWith(String text) => tester.getRect(
        find.ancestor(of: find.text(text), matching: find.byType(AppBar)),
      );
      final header = barWith('App');
      final page = barWith('Platform');
      final rail = tester.getRect(find.byType(ExtendedRail));

      expect(header.left, 0);
      expect(header.right, 1000);
      expect(rail.top, header.bottom);
      expect(page.left, greaterThanOrEqualTo(rail.right));
    });

    testWidgets('leaves the app header off a phone', (tester) async {
      await _pumpAtWidth(tester, 420);

      expect(find.text('App'), findsNothing);
    });

    testWidgets('reports destination taps to the caller', (tester) async {
      final tapped = <int>[];
      await _pumpAtWidth(tester, 420, onDestinationSelected: tapped.add);

      await tester.tap(find.text('Paddocks'));
      await tester.pumpAndSettle();

      expect(tapped, [1]);
    });

    testWidgets('renders the body on every size class', (tester) async {
      for (final width in [420.0, 700.0, 1000.0, 1400.0, 1800.0]) {
        await _pumpAtWidth(tester, width);
        expect(find.text('body'), findsOneWidget, reason: 'at ${width}px');
      }
    });

    group('Tab', () {
      // Two columns whose buttons interleave down the page, as Home's do,
      // and two panes, as the browsers have.
      Widget column(String name, double gap) => Column(
        children: [
          SizedBox(height: gap),
          TextButton(onPressed: () {}, child: Text('$name 1')),
          const SizedBox(height: 200),
          TextButton(onPressed: () {}, child: Text('$name 2')),
        ],
      );

      /// The columns, and with [hidden] a page before them kept but not
      /// shown, as a destination's branch is while another is open.
      Future<void> pumpColumns(
        WidgetTester tester,
        double width, {
        bool hidden = false,
      }) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = Size(width, 900);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            home: AdaptiveScaffold(
              destinations: _destinations,
              selectedIndex: 0,
              onDestinationSelected: (_) {},
              appBar: TrailBar(
                [
                  const Crumb(
                    icon: Icons.verified,
                    label: Text('Platform'),
                    path: '/',
                  ),
                ],
                actions: [
                  BarAction(
                    icon: Icons.download,
                    label: 'Export',
                    onPressed: (_) {},
                  ),
                ],
              ),
              title: 'App',
              body: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hidden)
                    TickerMode(
                      enabled: false,
                      child: Offstage(
                        child: TextButton(
                          onPressed: () {},
                          child: const Text('Hidden'),
                        ),
                      ),
                    ),
                  Expanded(child: column('Left', 0)),
                  Expanded(child: column('Right', 100)),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      String focused(WidgetTester tester) {
        final context = FocusManager.instance.primaryFocus!.context!;
        final tip = context.findAncestorWidgetOfExactType<Tooltip>();
        final texts = find.descendant(
          of: find.byElementPredicate((e) => e == context),
          matching: find.byType(Text),
        );
        return tip?.message ?? tester.widget<Text>(texts.first).data!;
      }

      /// What Tab reaches, from the first stop round to it again.
      Future<List<String>> tabRound(WidgetTester tester, double width) async {
        await pumpColumns(tester, width);
        final round = <String>[];
        for (var i = 0; i < 20; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          final now = focused(tester);
          if (round.isNotEmpty && now == round.first) break;
          round.add(now);
        }
        return round;
      }

      testWidgets('goes rail, bar, then each column of the page in turn', (
        tester,
      ) async {
        expect(await tabRound(tester, 1000), [
          'Skip to content',
          'Platform',
          'Paddocks',
          'About',
          'Export',
          'Left 1',
          'Left 2',
          'Right 1',
          'Right 2',
        ]);
      });

      testWidgets('brings the top of a scrolled page back into view', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(420, 900);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            home: AdaptiveScaffold(
              destinations: _destinations,
              selectedIndex: 0,
              onDestinationSelected: (_) {},
              appBar: TrailBar([
                const Crumb(
                  icon: Icons.verified,
                  label: Text('Platform'),
                  path: '/',
                ),
              ]),
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    for (var i = 0; i < 30; i++)
                      TextButton(onPressed: () {}, child: Text('Row $i')),
                  ],
                ),
              ),
            ),
          ),
        );

        // Down the page, through the bottom bar and round to the top again.
        bool onLast() =>
            FocusManager.instance.primaryFocus?.context
                ?.findAncestorWidgetOfExactType<Tooltip>()
                ?.message ==
            'About';
        for (var i = 0; i < 40 && !onLast(); i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        expect(onLast(), isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();

        final row = find.text('Row 0');
        expect(Focus.of(tester.element(row)).hasPrimaryFocus, isTrue);
        expect(
          tester.getRect(row).top,
          greaterThanOrEqualTo(
            tester.getRect(find.byType(SingleChildScrollView)).top,
          ),
        );
      });

      testWidgets('skips the rail and the trail into the page', (tester) async {
        await pumpColumns(tester, 1000, hidden: true);
        final link = find.ancestor(
          of: find.text('Skip to content'),
          matching: find.byType(Opacity),
        );
        expect(tester.widget<Opacity>(link).opacity, 0);
        expect(find.text('Skip to content').hitTestable(), findsNothing);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(focused(tester), 'Skip to content');
        expect(tester.widget<Opacity>(link).opacity, 1);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(focused(tester), 'Left 1');
        expect(tester.widget<Opacity>(link).opacity, 0);
      });

      testWidgets('offers no skip on a phone, with no rail to skip', (
        tester,
      ) async {
        await pumpColumns(tester, 420);
        expect(find.text('Skip to content'), findsNothing);
      });

      testWidgets('goes bar, the page, then the bottom bar on a phone', (
        tester,
      ) async {
        expect(await tabRound(tester, 420), [
          'Export',
          'Left 1',
          'Left 2',
          'Right 1',
          'Right 2',
          'Platform',
          'Paddocks',
          'About',
        ]);
      });
    });

    group('with secondary destinations', () {
      Finder inBar(String label) => find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      );

      testWidgets('puts them behind More on a compact window', (tester) async {
        await _pumpAtWidth(tester, 420, destinations: _withSecondary);

        for (final label in ['Platform', 'Paddocks', 'About', 'More']) {
          expect(inBar(label), findsOneWidget, reason: label);
        }
        expect(find.text('Templates'), findsNothing);
        expect(find.text('Developer'), findsNothing);
      });

      testWidgets('opens one from the More sheet', (tester) async {
        final tapped = <int>[];
        await _pumpAtWidth(
          tester,
          420,
          destinations: _withSecondary,
          onDestinationSelected: tapped.add,
        );

        await tester.tap(find.text('More'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Developer'));
        await tester.pumpAndSettle();

        expect(tapped, [4]);
        expect(find.byType(BottomSheet), findsNothing);
      });

      testWidgets('selects More while one is showing', (tester) async {
        await _pumpAtWidth(
          tester,
          420,
          destinations: _withSecondary,
          selectedIndex: 3,
        );

        final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
        expect(bar.selectedIndex, 3);
        expect(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.text('Templates'),
          ),
          findsOneWidget,
        );

        await tester.tap(find.text('More'));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<ListTile>(find.widgetWithText(ListTile, 'Templates'))
              .selected,
          isTrue,
        );
      });

      testWidgets('lists them with the rest on the rails', (tester) async {
        for (final width in [700.0, 1000.0]) {
          await _pumpAtWidth(tester, width, destinations: _withSecondary);

          expect(
            find.text('Templates'),
            findsOneWidget,
            reason: 'at ${width}px',
          );
          expect(find.text('More'), findsNothing, reason: 'at ${width}px');
        }
      });
    });
  });
}
