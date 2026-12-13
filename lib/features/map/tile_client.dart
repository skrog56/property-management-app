import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart';
import 'package:http/retry.dart';

/// Fetches map tiles, and answers for a server that can't be reached.
///
/// flutter_map keeps the tiles it is shown, but once a kept tile is past the
/// freshness its server gave it, it asks again, and when that fails the tile
/// is drawn blank. This answers such a failure with "not modified", which
/// has flutter_map draw its kept copy however old, as HTTP's
/// `stale-if-error` would. A tile never kept still fails, as it must.
class TileClient extends BaseClient {
  TileClient([Client? inner]) : _inner = inner ?? RetryClient(Client());

  final Client _inner;

  /// Whether the last tile asked for couldn't be fetched.
  final offline = ValueNotifier(false);

  /// Whether tiles are kept on this platform: not in a browser, which has
  /// only its own HTTP cache.
  bool get keepsTiles => !kIsWeb;

  /// Once the server can be reached again, so tiles drawn blank while it
  /// couldn't be are fetched.
  Stream<void> get reconnected => _reconnected.stream;
  final _reconnected = StreamController<void>.broadcast();

  @override
  Future<StreamedResponse> send(BaseRequest request) async {
    final StreamedResponse response;
    try {
      response = await _inner.send(request);
    } on RequestAbortedException {
      // The tile was no longer wanted, which says nothing of the network.
      rethrow;
    } on ClientException {
      offline.value = true;
      return StreamedResponse(
        const Stream.empty(),
        304,
        request: request,
        headers: {
          // Stale at once, so it is asked for again once there is a
          // connection, with what it was asked with.
          'cache-control': 'max-age=0',
          'age': '0',
          'etag': ?request.headers['if-none-match'],
          'last-modified': ?request.headers['if-modified-since'],
        },
      );
    }
    if (offline.value) {
      offline.value = false;
      _reconnected.add(null);
    }
    return response;
  }

  @override
  void close() {
    _inner.close();
    _reconnected.close();
    offline.dispose();
  }
}
