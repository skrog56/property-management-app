import 'package:flutter/foundation.dart' show immutable;

/// Everything the map reaches outside the app for, in one place, so tests can
/// replace all of it, as `ExportSaver` replaces file_picker.
@immutable
class MapServices {
  const MapServices({this.tiles = true});

  /// Nothing reaches outside the app: no tiles behind the shapes.
  static const offline = MapServices(tiles: false);

  /// Whether the background is fetched from its tile server.
  final bool tiles;
}
