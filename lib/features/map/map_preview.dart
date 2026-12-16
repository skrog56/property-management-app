import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../data/repository_scope.dart';
import '../../shell/focus_ring.dart';
import 'colour_by.dart';
import 'farm_map.dart';
import 'map_palette.dart';
import 'map_services.dart';
import 'map_tiles.dart';

/// Every drawn property and paddock, held still over the chosen base, which
/// opens the map when tapped. Paddocks are filled stocked or empty whatever
/// the map is coloured by, so it needs no legend.
class MapPreview extends StatefulWidget {
  const MapPreview({
    super.key,
    required this.map,
    required this.services,
    required this.onOpen,
  });

  /// Something in it must be drawn.
  final FarmMap map;
  final MapServices services;
  final VoidCallback onOpen;

  @override
  State<MapPreview> createState() => _MapPreviewState();
}

class _MapPreviewState extends State<MapPreview> {
  // flutter_map's own, which would otherwise be a second stop beside the
  // preview's link.
  final _mapNode = FocusNode(skipTraversal: true, canRequestFocus: false);

  @override
  void dispose() {
    _mapNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final MapPreview(:map, :services, :onOpen) = widget;
    final extent = map.extent!;
    final settings = RepositoryScope.of(context).settings;
    final base = MapBase.of(settings);
    final placeNames = MapBase.placeNamesOf(settings);
    final palette = MapPalette(Theme.of(context), base);
    final drawn = [
      for (final k in map.paddocks)
        if (k.shape != null) k,
    ];
    final shading = Shading(
      ColourBy.stocked,
      drawn,
      dark: base.isDark,
      unit: settings.areaUnit,
      stockedFill: palette.fill,
      now: DateTime.now(),
    );

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: FlutterMap(
          // The camera is placed only as the map is made, so it is made again
          // when what is drawn grows or shrinks.
          key: ValueKey(extent),
          options: MapOptions(
            initialCameraFit: CameraFit.bounds(
              bounds: extent,
              padding: const EdgeInsets.all(16),
              maxZoom: 17,
            ),
            backgroundColor: palette.background,
            // Still, so a drag scrolls Home rather than the map.
            interactionOptions: InteractionOptions(
              flags: InteractiveFlag.none,
              keyboardOptions: KeyboardOptions(
                enableArrowKeysPanning: false,
                performLeapTriggerDuration: null,
                autofocus: false,
                focusNode: _mapNode,
              ),
            ),
          ),
          children: [
            if (services.tiles)
              ...base.layers(
                client: services.tileClient,
                reset: services.tileClient?.reconnected,
                placeNames: placeNames,
              ),
            PolygonLayer<MapItem>(
              polygons: [
                for (final property in map.properties)
                  if (property.shape case final shape?)
                    palette.property(
                      shape.corners,
                      item: property.item,
                      chosen: false,
                    ),
                for (final paddock in drawn)
                  palette.paddock(
                    paddock.shape!.corners,
                    item: paddock.item,
                    chosen: false,
                    fill: shading.fillOf(paddock),
                    label: null,
                  ),
              ],
            ),
            Positioned.fill(
              child: Semantics(
                button: true,
                label: 'Open the map',
                child: Material(
                  type: MaterialType.transparency,
                  child: Ringed(halo: true, child: InkWell(onTap: onOpen)),
                ),
              ),
            ),
            // Above the tap, so the credit's own link still opens.
            if (services.tiles) base.attribution(placeNames: placeNames),
          ],
        ),
      ),
    );
  }
}
