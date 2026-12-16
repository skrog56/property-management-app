import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:property_management_app/shell/focus_order.dart';

/// Arrows as a browser has them, where Flutter makes them scroll.
final _webArrows = {
  ...WidgetsApp.defaultShortcuts,
  const SingleActivator(LogicalKeyboardKey.arrowDown): const ScrollIntent(
    direction: AxisDirection.down,
  ),
  const SingleActivator(LogicalKeyboardKey.arrowUp): const ScrollIntent(
    direction: AxisDirection.up,
  ),
};

Future<void> _pump(WidgetTester tester, Widget home) => tester.pumpWidget(
  MaterialApp(shortcuts: _webArrows, actions: appActions, home: home),
);

void main() {
  testWidgets('Up and Down go through a menu opened with the mouse', (
    tester,
  ) async {
    String? chosen;
    await _pump(
      tester,
      Scaffold(
        body: Center(
          child: PopupMenuButton<String>(
            onSelected: (value) => chosen = value,
            itemBuilder: (context) => [
              for (final item in ['Move…', 'Record death', 'Add tags'])
                PopupMenuItem(value: item, child: Text(item)),
            ],
          ),
        ),
      ),
    );

    final mouse = await tester.startGesture(
      tester.getCenter(find.byType(PopupMenuButton<String>)),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await mouse.up();
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(chosen, 'Record death');
  });

  testWidgets('elsewhere they still scroll', (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await _pump(
      tester,
      Scaffold(
        body: ListView(
          controller: scroll,
          children: [
            for (var i = 0; i < 50; i++)
              TextButton(onPressed: () {}, child: Text('Row $i')),
          ],
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();

    expect(scroll.offset, greaterThan(0));
  });

  testWidgets('and in a dialog too', (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await _pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (context) => Dialog(
              child: ListView(
                controller: scroll,
                children: [
                  for (var i = 0; i < 50; i++)
                    TextButton(onPressed: () {}, child: Text('Row $i')),
                ],
              ),
            ),
          ),
          child: const Text('Open'),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();

    expect(scroll.offset, greaterThan(0));
  });
}
