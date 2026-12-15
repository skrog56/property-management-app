import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:property_management_app/data/app_database.dart';
import 'package:property_management_app/data/livestock_repository.dart';

import 'support.dart';

// Widths mean nothing in the test font, so this loads the one the app
// bundles, and keeps to a file of its own, where the font lasts.
Future<void> _loadRoboto() async {
  final bytes = await File('assets/fonts/Roboto-Medium.ttf').readAsBytes();
  await (FontLoader(
    'Roboto',
  )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

void main() {
  setUpAll(_loadRoboto);

  testPage('every reading while measuring fits on one line on a 320 dp phone', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await pumpRouted(
      tester,
      repository: LivestockRepository(db),
      location: '/map',
      width: 320,
    );
    await drain(tester);

    void fits(String reading) {
      final p = tester.renderObject<RenderParagraph>(find.text(reading));
      expect(
        p.getMaxIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(p.constraints.maxWidth),
        reason: reading,
      );
    }

    Future<void> key(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await settle(tester);
    }

    await tester.tap(find.byTooltip('Measure'));
    await drain(tester);
    fits('Tap the map to measure');
    await key(LogicalKeyboardKey.arrowDown);
    fits('Press Space to measure');
    await key(LogicalKeyboardKey.space);
    fits('Move, then press Space');

    await tester.tap(find.text('Area'));
    await drain(tester);
    fits('Tap at least three points');
    await key(LogicalKeyboardKey.arrowDown);
    fits('Press Space at three points');
  });
}
