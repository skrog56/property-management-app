import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:property_management_app/data/app_database.dart';
import 'package:property_management_app/data/livestock_repository.dart';
import 'package:property_management_app/features/map/map_services.dart';
import 'package:property_management_app/features/map/place_search.dart';

import 'support.dart';

final _roma = {
  'place_id': 1,
  'lat': '-26.5727',
  'lon': '148.7876',
  'name': 'Roma',
  'display_name': 'Roma, Maranoa Regional, Queensland, 4455, Australia',
  'boundingbox': ['-26.7327', '-26.4127', '148.6276', '148.9476'],
};

class _FakeSearch implements PlaceSearch {
  _FakeSearch(this.answer);

  final Future<List<Place>> Function(String query) answer;
  final asked = <String>[];

  @override
  Future<List<Place>> find(String query, {LatLngBounds? near}) {
    asked.add(query);
    return answer(query);
  }

  @override
  String get credit => 'Search by OpenStreetMap Nominatim';

  @override
  Uri get creditLink => Uri.parse('https://www.openstreetmap.org/copyright');
}

void main() {
  group('Nominatim', () {
    test('asks for Australian places near the view, as the app', () async {
      late http.Request sent;
      final search = NominatimSearch(
        client: MockClient((request) async {
          sent = request;
          return http.Response(jsonEncode([_roma]), 200);
        }),
      );

      final places = await search.find(
        ' Roma ',
        near: LatLngBounds(const LatLng(-27, 148), const LatLng(-26, 149)),
      );

      expect(sent.url.host, 'nominatim.openstreetmap.org');
      expect(sent.url.queryParameters, {
        'q': 'Roma',
        'format': 'jsonv2',
        'limit': '5',
        'countrycodes': 'au',
        'viewbox': '148.0,-26.0,149.0,-27.0',
      });
      expect(sent.headers['User-Agent'], contains('PropertyManagementApp'));

      expect(places, hasLength(1));
      expect(places.single.name, 'Roma');
      expect(
        places.single.detail,
        'Maranoa Regional, Queensland, 4455, Australia',
      );
      expect(places.single.bounds.south, -26.7327);
      expect(places.single.bounds.east, 148.9476);
    });

    test('keeps what it found, and waits a second between asking', () async {
      var requests = 0;
      final waits = <Duration>[];
      final search = NominatimSearch(
        client: MockClient((_) async {
          requests++;
          return http.Response(jsonEncode([_roma]), 200);
        }),
        delay: (wait) async => waits.add(wait),
      );

      await search.find('Roma');
      await search.find('roma');
      expect(requests, 1);
      expect(waits, isEmpty);

      await search.find('Injune');
      expect(requests, 2);
      expect(waits.single, greaterThan(Duration.zero));
      expect(waits.single, lessThanOrEqualTo(const Duration(seconds: 1)));
    });

    for (final (what, client) in [
      ('a refusal', MockClient((_) async => http.Response('', 503))),
      (
        'no connection',
        MockClient((_) async => throw http.ClientException('')),
      ),
      ('nonsense', MockClient((_) async => http.Response('<html>', 200))),
    ]) {
      test('fails plainly on $what', () async {
        final search = NominatimSearch(client: client);
        await expectLater(
          search.find('Roma'),
          throwsA(isA<PlaceSearchFailed>()),
        );
      });
    }
  });

  group('Find a place', () {
    late AppDatabase db;
    late LivestockRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = LivestockRepository(db);
    });

    tearDown(() => db.close());

    final roma = Place(
      name: 'Roma',
      detail: 'Maranoa Regional, Queensland',
      bounds: LatLngBounds(
        const LatLng(-26.7327, 148.6276),
        const LatLng(-26.4127, 148.9476),
      ),
    );

    Future<void> open(WidgetTester tester, PlaceSearch search) => pumpRouted(
      tester,
      repository: repo,
      location: '/map',
      width: 1300,
      mapServices: MapServices(tiles: false, places: search),
    );

    final field = find.widgetWithText(TextField, 'Find a place');

    testPage('searches when asked, not as it is typed', (tester) async {
      final search = _FakeSearch((_) async => [roma]);
      await open(tester, search);

      await tester.enterText(field, 'Roma');
      await drain(tester);
      expect(search.asked, isEmpty);

      await tester.testTextInput.receiveAction(TextInputAction.search);
      await drain(tester);
      expect(search.asked, ['Roma']);
      expect(find.text('Maranoa Regional, Queensland'), findsOneWidget);
      expect(find.text('Search by OpenStreetMap Nominatim'), findsOneWidget);

      await tester.tap(find.text('Roma').last);
      // The camera glides there.
      await settle(tester);

      final camera = MapCamera.of(tester.element(find.byType(MarkerLayer)));
      expect(roma.bounds.contains(camera.center), isTrue);
      expect(find.text('Maranoa Regional, Queensland'), findsNothing);
    });

    testPage('says when nothing is found', (tester) async {
      await open(tester, _FakeSearch((_) async => []));

      await tester.enterText(field, 'Nowhere');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await drain(tester);

      expect(find.text('Nothing found for “Nowhere”.'), findsOneWidget);
    });

    testPage('says when the search cannot be reached', (tester) async {
      await open(
        tester,
        _FakeSearch((_) async => throw const PlaceSearchFailed()),
      );

      await tester.enterText(field, 'Roma');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await drain(tester);

      expect(find.textContaining('couldn’t be reached'), findsOneWidget);
    });

    testPage('is not offered without a search', (tester) async {
      await pumpRouted(tester, repository: repo, location: '/map');
      expect(field, findsNothing);
    });
  });
}
