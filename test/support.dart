import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:property_management_app/app/theme.dart';
import 'package:property_management_app/app/locale.dart';
import 'package:property_management_app/app/router.dart';
import 'package:property_management_app/data/app_database.dart';
import 'package:property_management_app/data/livestock_repository.dart';
import 'package:property_management_app/data/repository_scope.dart';
import 'package:property_management_app/features/map/map_services.dart';

/// Disposing a drift `StreamBuilder` schedules a zero-duration timer, and
/// `testWidgets` fails a body that ends with one pending. Tearing the tree down
/// here — inside the body, before that check runs — drains it.
void testPage(String description, Future<void> Function(WidgetTester) body) {
  testWidgets(description, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}

Future<void> pumpPage(
  WidgetTester tester,
  Widget child, {
  double width = 420,
  double height = 900,
  LivestockRepository? repository,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.reset);

  // The scope sits above the navigator, as it does in the real app, so pages
  // pushed by a drill-down can still reach it.
  final app = MaterialApp(
    theme: buildTheme(Brightness.light),
    locale: appLocale,
    supportedLocales: const [appLocale],
    localizationsDelegates: appLocalizations,
    home: Scaffold(body: child),
  );

  await tester.pumpWidget(
    repository == null
        ? app
        : RepositoryScope(repository: repository, child: app),
  );

  // Not pumpAndSettle: these pages show a CircularProgressIndicator while their
  // stream is still cold, and a running animation means the tree never goes
  // idle. Bounded pumping lets the database queries land instead.
  await drain(tester);
}

/// The real shell and routes, starting at [location], for anything that
/// navigates.
Future<GoRouter> pumpRouted(
  WidgetTester tester, {
  required LivestockRepository repository,
  String location = '/properties',
  double width = 420,
  bool developer = false,
  MapServices? mapServices,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = Size(width, 900);
  addTearDown(tester.view.reset);

  final router = buildRouter(
    initialLocation: location,
    developer: developer,
    mapServices: mapServices ?? MapServices.offline,
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    RepositoryScope(
      repository: repository,
      child: MaterialApp.router(
        theme: buildTheme(Brightness.light),
        routerConfig: router,
        locale: appLocale,
        supportedLocales: const [appLocale],
        localizationsDelegates: appLocalizations,
      ),
    ),
  );
  await settle(tester);
  return router;
}

/// Long enough for a page transition to finish, so the page beneath it is
/// offstage again.
Future<void> settle(WidgetTester tester) => drain(tester, frames: 50);

Future<void> drain(WidgetTester tester, {int frames = 20}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

/// A template with two classes, the first ageing into the second.
Future<void> seedBeefTemplate(AppDatabase db) async {
  final now = DateTime.now().toUtc();

  await db
      .into(db.templates)
      .insert(
        TemplatesCompanion.insert(
          id: 'beef',
          createdAt: now,
          updatedAt: now,
          name: 'Beef',
        ),
      );

  for (final (id, kind, age, next, order) in [
    ('calves', 'Calves', 'under 6 months', 'weaners', 0),
    ('weaners', 'Weaners', '6-12 months', null, 1),
  ]) {
    await db
        .into(db.livestockClasses)
        .insert(
          LivestockClassesCompanion.insert(
            id: id,
            createdAt: now,
            updatedAt: now,
            templateId: 'beef',
            kind: kind,
            ageBand: Value(age),
            agesIntoClassId: Value(next),
            sortOrder: Value(order),
          ),
        );
  }
}

/// Like `find.textContaining`, but reads inline widgets such as links back
/// into the line, where it would only see a placeholder.
Finder findRichText(String pattern) => find.byElementPredicate((element) {
  final widget = element.widget;
  if (widget is! Text || widget.textSpan == null) return false;

  final inline = <String>[];
  void collect(Element e) {
    if (e.widget case Text(:final data?)) inline.add(data);
    e.visitChildElements(collect);
  }

  element.visitChildElements(collect);

  final buffer = StringBuffer();
  var next = 0;
  widget.textSpan!.visitChildren((span) {
    if (span is TextSpan) buffer.write(span.text ?? '');
    if (span is WidgetSpan && next < inline.length) {
      buffer.write(inline[next++]);
    }
    return true;
  });
  return buffer.toString().contains(pattern);
});
