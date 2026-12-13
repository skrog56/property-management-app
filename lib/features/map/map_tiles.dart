import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' show Client;
import 'package:url_launcher/url_launcher.dart';

import '../../data/app_settings.dart';

/// What the shapes are drawn over. Both servers are public and keyless, which
/// suits an app nobody uses yet: Esri's terms want an account once it has real
/// users, so the satellite source moves to a keyed plan before then.
enum MapBase {
  satellite(
    label: 'Satellite',
    icon: Icons.satellite_alt_outlined,
    url:
        'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/'
        'MapServer/tile/{z}/{y}/{x}',
    // Deeper, rural imagery runs out, and Esri sends a grey "Map data not yet
    // available" tile rather than an error, so the zoom past this stretches.
    maxNativeZoom: 18,
    // Towns and localities over the imagery, as Esri's own hybrid has them.
    // Its roads layer is left out: major roads are drawn in the amber that
    // marks what is chosen.
    labelsUrl:
        'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/'
        'World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}',
  ),
  streets(
    label: 'Streets',
    icon: Icons.map_outlined,
    url: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    maxNativeZoom: 19,
  );

  const MapBase({
    required this.label,
    required this.icon,
    required this.url,
    required this.maxNativeZoom,
    this.labelsUrl,
  });

  final String label;
  final IconData icon;
  final String url;
  final int maxNativeZoom;

  /// Place names drawn over it, where it has none of its own.
  final String? labelsUrl;

  /// Whether the background is mostly dark, so shapes are drawn light on it.
  bool get isDark => this == satellite;

  static const _setting = 'map.base';

  static MapBase of(AppSettings settings) =>
      values.asNameMap()[settings[_setting]] ?? satellite;

  Future<void> keep(AppSettings settings) => settings.put(_setting, name);

  static const _placeNamesSetting = 'map.placeNames';

  /// Whether place names are drawn over a base without its own: on unless
  /// turned off.
  static bool placeNamesOf(AppSettings settings) =>
      settings[_placeNamesSetting] != 'off';

  static Future<void> keepPlaceNames(AppSettings settings, bool on) =>
      settings.put(_placeNamesSetting, on ? 'on' : 'off');

  /// OpenStreetMap blocks requests from a native app that does not name
  /// itself. A browser sends its own User-Agent whatever this says.
  /// Fetched through [client], and fetched again on each [reset], with
  /// [placeNames] over it where it has none of its own.
  List<Widget> layers({
    Client? client,
    Stream<void>? reset,
    bool placeNames = true,
  }) => [
    TileLayer(
      urlTemplate: url,
      userAgentPackageName: 'com.skrog.propertyManagementApp',
      maxNativeZoom: maxNativeZoom,
      tileProvider: NetworkTileProvider(httpClient: client),
      reset: reset,
    ),
    if (labelsUrl case final labels? when placeNames)
      TileLayer(
        urlTemplate: labels,
        userAgentPackageName: 'com.skrog.propertyManagementApp',
        // Its tiles run deeper than the imagery's, so names stay sharp.
        maxNativeZoom: 20,
        tileProvider: NetworkTileProvider(httpClient: client),
        reset: reset,
      ),
  ];

  /// The credit each server's terms ask for, left open for at least the five
  /// seconds OpenStreetMap's do, naming the place names' sources while
  /// [placeNames] are drawn.
  Widget attribution({bool placeNames = true}) => ExpandableAttributionLayer(
    initialExpansionDuration: const Duration(seconds: 6),
    expandedBuilder: (context) => switch (this) {
      satellite => Text(
        'Powered by Esri · Imagery: Esri, Vantor, Earthstar Geographics, '
        'and the GIS User Community'
        '${placeNames ? ' · Places: Esri, HERE, Garmin, '
                  '© OpenStreetMap contributors' : ''}',
      ),
      streets => GestureDetector(
        onTap: () =>
            launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
        child: const Text(
          '© OpenStreetMap contributors',
          style: TextStyle(decoration: TextDecoration.underline),
        ),
      ),
    },
  );
}
