import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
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
  });

  final String label;
  final IconData icon;
  final String url;
  final int maxNativeZoom;

  /// Whether the background is mostly dark, so shapes are drawn light on it.
  bool get isDark => this == satellite;

  static const _setting = 'map.base';

  static MapBase of(AppSettings settings) =>
      values.asNameMap()[settings[_setting]] ?? satellite;

  Future<void> keep(AppSettings settings) => settings.put(_setting, name);

  /// OpenStreetMap blocks requests from a native app that does not name
  /// itself. A browser sends its own User-Agent whatever this says.
  Widget layer() => TileLayer(
    urlTemplate: url,
    userAgentPackageName: 'com.skrog.propertyManagementApp',
    maxNativeZoom: maxNativeZoom,
  );

  /// The credit each server's terms ask for, left open for at least the five
  /// seconds OpenStreetMap's do.
  Widget attribution() => ExpandableAttributionLayer(
    initialExpansionDuration: const Duration(seconds: 6),
    expandedBuilder: (context) => switch (this) {
      satellite => const Text(
        'Powered by Esri · Esri, Vantor, Earthstar Geographics, '
        'and the GIS User Community',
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
