import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:property_management_app/app/theme.dart';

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
}
