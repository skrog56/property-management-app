import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:property_management_app/features/map/tile_client.dart';

/// A one-pixel PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

final _down = MockClient((_) async => throw ClientException('No route'));

/// Holds at most one tile, as kept a week ago and stale since yesterday.
class _Kept implements MapCachingProvider {
  _Kept({this.bytes});

  final Uint8List? bytes;

  @override
  bool get isSupported => true;

  @override
  Future<CachedMapTile?> getTile(String url) async => switch (bytes) {
    final bytes? => (
      bytes: bytes,
      metadata: CachedMapTileMetadata(
        staleAt: DateTime.timestamp().subtract(const Duration(days: 1)),
        lastModified: DateTime.utc(2026, 12, 6),
        etag: '"week-old"',
      ),
    ),
    null => null,
  };

  @override
  Future<void> putTile({
    required String url,
    required CachedMapTileMetadata metadata,
    Uint8List? bytes,
  }) async {}
}

void main() {
  test(
    "a tile the server can't be reached for is answered 'not modified'",
    () async {
      final client = TileClient(_down);
      final request = Request('GET', Uri.parse('https://tiles.example/1/2/3'))
        ..headers['if-none-match'] = '"week-old"'
        ..headers['if-modified-since'] = 'Sun, 06 Dec 2026 00:00:00 GMT';

      final response = await client.send(request);

      expect(response.statusCode, 304);
      expect(response.headers['etag'], '"week-old"');
      expect(
        response.headers['last-modified'],
        'Sun, 06 Dec 2026 00:00:00 GMT',
      );
      expect(response.headers['cache-control'], 'max-age=0');
      expect(client.offline.value, isTrue);
    },
  );

  test('says when the server is back, once', () async {
    var up = false;
    final client = TileClient(
      MockClient((_) async {
        if (!up) throw ClientException('No route');
        return Response.bytes(_png, 200);
      }),
    );
    final back = <void>[];
    client.reconnected.listen(back.add);

    await client.get(Uri.parse('https://tiles.example/1/2/3'));
    expect(client.offline.value, isTrue);
    up = true;
    await client.get(Uri.parse('https://tiles.example/1/2/3'));
    await client.get(Uri.parse('https://tiles.example/1/2/4'));
    await pumpEventQueue();

    expect(client.offline.value, isFalse);
    expect(back, hasLength(1));
  });

  test('a tile no longer wanted says nothing of the network', () async {
    final client = TileClient(
      MockClient((request) async => throw RequestAbortedException(request.url)),
    );

    await expectLater(
      client.get(Uri.parse('https://tiles.example/1/2/3')),
      throwsA(isA<RequestAbortedException>()),
    );
    expect(client.offline.value, isFalse);
  });

  group("flutter_map's tile loader, without a connection", () {
    /// Whether the tile at [x] loads through [cache]. Each test asks for
    /// its own, as the image cache would otherwise answer the second.
    Future<bool> loads(
      WidgetTester tester,
      MapCachingProvider cache, {
      required int x,
    }) async {
      final provider = NetworkTileProvider(
        httpClient: TileClient(_down),
        cachingProvider: cache,
      );
      final image = provider.getImageWithCancelLoadingSupport(
        TileCoordinates(x, 3, 4),
        TileLayer(urlTemplate: 'https://tiles.example/{z}/{x}/{y}.png'),
        Completer<void>().future,
      );
      // Made and awaited in the real zone, where the loading runs.
      final loaded = await tester.runAsync(() {
        final loaded = Completer<bool>();
        image
            .resolve(ImageConfiguration.empty)
            .addListener(
              ImageStreamListener((info, _) {
                loaded.complete(true);
                info.dispose();
              }, onError: (_, _) => loaded.complete(false)),
            );
        return loaded.future.timeout(const Duration(seconds: 5));
      });
      return loaded!;
    }

    testWidgets('draws a stale tile it kept', (tester) async {
      expect(await loads(tester, _Kept(bytes: _png), x: 1), isTrue);
    });

    testWidgets('still draws nothing for a tile it never kept', (tester) async {
      expect(await loads(tester, _Kept(), x: 2), isFalse);
    });
  });
}
