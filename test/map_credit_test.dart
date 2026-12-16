import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:property_management_app/features/map/map_tiles.dart';

void main() {
  Future<void> pumpCredit(WidgetTester tester, MapBase base) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlutterMap(
              options: const MapOptions(
                initialCenter: LatLng(-26.65, 148.61),
                initialZoom: 12,
              ),
              children: [base.attribution()],
            ),
          ),
        ),
      );

  /// What has the focus is in a widget of type [T].
  bool focusIn<T extends Widget>(WidgetTester tester) =>
      tester.binding.focusManager.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<T>() !=
      null;

  testWidgets('shows for six seconds, then folds to its button', (
    tester,
  ) async {
    await pumpCredit(tester, MapBase.streets);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);

    await tester.pump(MapCredit.opening - const Duration(milliseconds: 100));
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('© OpenStreetMap contributors'), findsNothing);
    expect(find.byTooltip('Show credit'), findsOneWidget);
  });

  testWidgets('made again with no time left open, it starts folded', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FlutterMap(
            options: const MapOptions(
              initialCenter: LatLng(-26.65, 148.61),
              initialZoom: 12,
            ),
            children: [
              MapBase.streets.attribution(openFor: const Duration(seconds: -1)),
            ],
          ),
        ),
      ),
    );
    expect(find.text('© OpenStreetMap contributors'), findsNothing);
    expect(find.byTooltip('Show credit'), findsOneWidget);
  });

  testWidgets('its button and link are reached by the keys', (tester) async {
    await pumpCredit(tester, MapBase.streets);
    await tester.pump(MapCredit.opening);
    await tester.pumpAndSettle();

    // The map has the focus first, then its credit's button.
    for (var i = 0; i < 3 && !focusIn<IconButton>(tester); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(focusIn<IconButton>(tester), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);

    // The link, before the button.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(focusIn<TextButton>(tester), isTrue);
    expect(
      tester.getSemantics(find.byType(TextButton)),
      matchesSemantics(
        isLink: true,
        isButton: true,
        isFocusable: true,
        isFocused: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        hasFocusAction: true,
        label: '© OpenStreetMap contributors',
      ),
    );
  });

  testWidgets('the imagery credit names its sources, without a link', (
    tester,
  ) async {
    await pumpCredit(tester, MapBase.satellite);
    expect(find.textContaining('Powered by Esri'), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
    await tester.pump(MapCredit.opening);
    await tester.pumpAndSettle();
  });
}
