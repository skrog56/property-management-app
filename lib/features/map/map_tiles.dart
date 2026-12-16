import 'dart:async';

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
  Widget attribution({
    bool placeNames = true,
    Duration openFor = MapCredit.opening,
  }) => MapCredit(base: this, placeNames: placeNames, openFor: openFor);
}

/// [MapBase.attribution]: flutter_map's `ExpandableAttributionLayer` as it
/// looks and behaves, but with a button and link the keys can reach, which
/// its own are not.
class MapCredit extends StatefulWidget {
  const MapCredit({
    super.key,
    required this.base,
    this.placeNames = true,
    this.openFor = opening,
  });

  final MapBase base;
  final bool placeNames;

  /// How long it stays open at first, or folded from the start if none.
  final Duration openFor;

  /// How long it stays open at first, whatever the map does.
  static const opening = Duration(seconds: 6);

  @override
  State<MapCredit> createState() => _MapCreditState();
}

class _MapCreditState extends State<MapCredit> {
  late bool _open = widget.openFor > Duration.zero;
  Timer? _opening;
  StreamSubscription<MapEvent>? _moves;

  @override
  void initState() {
    super.initState();
    if (_open) _opening = Timer(widget.openFor, () => _show(false));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Once open long enough, a hand on the map puts it away.
    _moves ??= MapController.maybeOf(context)?.mapEventStream.listen((event) {
      if (_open &&
          !(_opening?.isActive ?? false) &&
          ExpandableAttributionLayer.defaultMinimizeOnMapEvent(event)) {
        _show(false);
      }
    });
  }

  @override
  void dispose() {
    _opening?.cancel();
    _moves?.cancel();
    super.dispose();
  }

  void _show(bool open) {
    if (mounted && open != _open) setState(() => _open = open);
  }

  @override
  Widget build(BuildContext context) {
    final background =
        MapOptions.maybeOf(context)?.backgroundColor ?? const Color(0xFFE0E0E0);
    final foreground = HSLColor.fromColor(background).lightness > 0.5
        ? Colors.black
        : Colors.white;
    final ring = WidgetStateBorderSide.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? BorderSide(color: Theme.of(context).colorScheme.primary, width: 2)
          : BorderSide.none,
    );

    final credit = switch (widget.base) {
      MapBase.satellite => Text(
        'Powered by Esri · Imagery: Esri, Vantor, Earthstar Geographics, '
        'and the GIS User Community'
        '${widget.placeNames ? ' · Places: Esri, HERE, Garmin, '
                  '© OpenStreetMap contributors' : ''}',
      ),
      // One node, a link that is a button, rather than a link around one.
      MapBase.streets => MergeSemantics(
        child: Semantics(
          link: true,
          child: TextButton(
            onPressed: () =>
                launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
            style: TextButton.styleFrom(
              foregroundColor: foreground,
              textStyle: const TextStyle(
                fontSize: 13,
                decoration: TextDecoration.underline,
              ),
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 2),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              side: ring,
            ),
            child: const Text('© OpenStreetMap contributors'),
          ),
        ),
      ),
    };

    return DefaultTextStyle.merge(
      style: TextStyle(fontSize: 13, color: foreground),
      child: Align(
        alignment: AlignmentDirectional.bottomEnd,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(14),
            ),
            child: AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeInOut,
              alignment: AlignmentDirectional.centerEnd,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (_open)
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 3, 6, 3),
                        child: credit,
                      ),
                    ),
                  IconButton(
                    onPressed: () => _show(!_open),
                    tooltip: _open ? 'Hide credit' : 'Show credit',
                    icon: Icon(_open ? Icons.info_outline : Icons.info),
                    iconSize: 20,
                    color: foreground,
                    padding: const EdgeInsets.all(4),
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 28,
                    ),
                    style: IconButton.styleFrom(side: ring),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
