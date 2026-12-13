import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'locator.dart';
import 'place_search.dart';
import 'tile_client.dart';

/// A file chosen to read, by its name and what it holds.
typedef ChosenFile = ({String name, Uint8List bytes});

/// Asks for a file, null if none was chosen.
typedef FileChooser = Future<ChosenFile?> Function();

/// Any file at all: a phone's picker can't filter by KML or GeoJSON, and the
/// importer tells them apart by what they hold.
Future<ChosenFile?> chooseWithPicker() async {
  final file = await FilePicker.pickFile(dialogTitle: 'Import boundaries');
  if (file == null) return null;
  return (name: file.name, bytes: await file.readAsBytes());
}

/// Everything the map reaches outside the app for, in one place, so tests can
/// replace all of it, as `ExportSaver` replaces file_picker.
class MapServices {
  MapServices({
    this.tiles = true,
    this.tileClient,
    this.places,
    this.locator,
    this.chooseFile,
  });

  /// The real ones, kept for the app's life so searches stay cached.
  factory MapServices.online() => MapServices(
    tileClient: TileClient(),
    places: NominatimSearch(),
    locator: DeviceLocator(),
    chooseFile: chooseWithPicker,
  );

  /// Nothing reaches outside the app: no tiles behind the shapes, no search.
  static final offline = MapServices(tiles: false);

  /// Whether the background is fetched from its tile server.
  final bool tiles;

  /// What fetches the tiles, and says when it can't. Without it there is
  /// no offline notice.
  final TileClient? tileClient;

  /// Finds a place by name. Without it there is no search field, as there
  /// would be if Nominatim asked the app to stop.
  final PlaceSearch? places;

  /// Where the device is. Without it there is no My location.
  final Locator? locator;

  /// A file of boundaries to import. Without it there is no Import.
  final FileChooser? chooseFile;
}
