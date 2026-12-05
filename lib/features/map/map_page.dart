import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../data/livestock_repository.dart';
import '../../data/repository_scope.dart';
import '../../shell/breakpoints.dart';
import '../../shell/trail_bar.dart';
import 'farm_map.dart';
import 'map_panel.dart';
import 'map_services.dart';
import 'map_tiles.dart';
import 'paths.dart';

/// Every property and paddock drawn on the ground, each showing its head
/// counts on hover and its details once chosen. What is chosen is in the URL,
/// as `?property=` or `?paddock=`.
class MapPage extends StatefulWidget {
  const MapPage({
    super.key,
    required this.trail,
    this.propertyId,
    this.paddockId,
    this.services = const MapServices(),
  });

  /// The steps to the map, which the chosen property and paddock extend.
  final List<Crumb> trail;

  final String? propertyId;
  final String? paddockId;
  final MapServices services;

  @override
  State<MapPage> createState() => _MapPageState();
}

/// Where the map starts while nothing is drawn.
final _australia = LatLngBounds(const LatLng(-44, 112), const LatLng(-10, 154));

/// How far the camera fits in to one paddock: the imagery gets no sharper.
const _closest = 17.0;

const _panelWidth = 360.0;

class _MapPageState extends State<MapPage> {
  LivestockRepository? _repository;
  late Stream<Overview> _overview;
  final _camera = MapController();
  final LayerHitNotifier<MapItem> _hits = ValueNotifier(null);
  final _hovered = ValueNotifier<({MapItem item, Offset at})?>(null);
  FarmMap? _latest;

  /// The map is ready for [_camera] to move it.
  bool _ready = false;

  /// Set while the URL changes because something on the map itself was
  /// tapped, which leaves the camera where it is.
  bool _tapping = false;

  MapItem? get _chosen => switch ((widget.paddockId, widget.propertyId)) {
    (final id?, _) => PaddockItem(id),
    (_, final id?) => PropertyItem(id),
    _ => null,
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final repository = RepositoryScope.of(context);
    if (repository != _repository) {
      _repository = repository;
      _overview = repository.watchOverview();
    }
  }

  @override
  void didUpdateWidget(MapPage old) {
    super.didUpdateWidget(old);
    final chosen = _chosen;
    final before = switch ((old.paddockId, old.propertyId)) {
      (final id?, _) => PaddockItem(id),
      (_, final id?) => PropertyItem(id),
      _ => null,
    };
    if (chosen != before && !_tapping) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitChosen());
    }
    _tapping = false;
  }

  @override
  void dispose() {
    _camera.dispose();
    _hits.dispose();
    _hovered.dispose();
    super.dispose();
  }

  /// Around what is chosen: a paddock's own boundary, or its property's while
  /// it has none; a property's; or everything.
  LatLngBounds? _focus(FarmMap map) =>
      switch (_chosen) {
        PaddockItem(:final id) =>
          map.paddock(id)?.extent ?? map.paddock(id)?.property.extent,
        PropertyItem(:final id) => map.property(id)?.extent,
        null => null,
      } ??
      map.extent;

  CameraFit _fit(LatLngBounds? bounds) => CameraFit.bounds(
    bounds: bounds ?? _australia,
    padding: const EdgeInsets.all(48),
    maxZoom: _closest,
  );

  void _fitChosen() {
    if (!mounted || !_ready) return;
    if (_latest case final map?) _camera.fitCamera(_fit(_focus(map)));
  }

  void _fitEverything() {
    if (_latest case final map?) _camera.fitCamera(_fit(map.extent));
  }

  /// Chooses [item] from a tap on the map, which leaves the camera alone.
  void _tap(MapItem? item) {
    if (item == _chosen) return;
    _tapping = true;
    context.go(_locationOf(item));
  }

  /// Chooses [item] from outside the map, so the camera goes to it.
  void _choose(MapItem? item) => context.go(_locationOf(item));

  static String _locationOf(MapItem? item) => switch (item) {
    PropertyItem(:final id) => mapLocation(propertyId: id),
    PaddockItem(:final id) => mapLocation(paddockId: id),
    null => mapPath,
  };

  void _zoomBy(double step) {
    final camera = _camera.camera;
    _camera.move(camera.center, camera.zoom + step);
  }

  @override
  Widget build(BuildContext context) {
    final settings = _repository!.settings;

    return StreamBuilder<Overview>(
      stream: _overview,
      builder: (context, snapshot) {
        final overview = snapshot.data;
        final map = overview == null ? null : FarmMap(overview.properties);
        if (map != null) _latest = map;

        return Scaffold(
          appBar: TrailBar([...widget.trail, ..._crumbs(map)]),
          body: map == null
              ? const Center(child: CircularProgressIndicator())
              : ListenableBuilder(
                  listenable: settings,
                  builder: (context, _) => LayoutBuilder(
                    builder: (context, constraints) => _layout(
                      map,
                      MapBase.of(settings),
                      wide:
                          WindowSizeClass.fromWidth(
                            constraints.maxWidth,
                          ).panes >
                          1,
                    ),
                  ),
                ),
        );
      },
    );
  }

  List<Crumb> _crumbs(FarmMap? map) {
    final paddock = map?.paddock(widget.paddockId);
    final propertyId = paddock?.property.id ?? widget.propertyId;
    final property = map?.property(propertyId);
    return [
      if (propertyId != null)
        Crumb(
          icon: Icons.home_work_outlined,
          label: Text(
            property?.name ?? 'Property',
            overflow: TextOverflow.ellipsis,
          ),
          path: mapLocation(propertyId: propertyId),
        ),
      if (widget.paddockId case final id?)
        Crumb(
          icon: Icons.grass,
          label: Text(
            paddock?.name ?? 'Paddock',
            overflow: TextOverflow.ellipsis,
          ),
          path: mapLocation(paddockId: id),
        ),
    ];
  }

  Widget _layout(FarmMap map, MapBase base, {required bool wide}) {
    final chosen = _chosen;
    final view = Stack(
      children: [
        Positioned.fill(child: _map(map, base)),
        PositionedDirectional(
          top: 12,
          end: 12,
          child: _MapControls(
            base: base,
            onZoomIn: () => _zoomBy(1),
            onZoomOut: () => _zoomBy(-1),
            onFitEverything: map.extent == null ? null : _fitEverything,
            onBase: (next) => next.keep(_repository!.settings),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: _hovered,
          builder: (context, hovered, _) => hovered == null
              ? const SizedBox.shrink()
              : _HoverCardAt(
                  at: hovered.at,
                  child: HoverCard(map: map, item: hovered.item),
                ),
        ),
      ],
    );

    final details = MapDetails(
      map: map,
      chosen: chosen,
      dense: !wide,
      onChoose: _choose,
    );

    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: view),
          const VerticalDivider(width: 1, thickness: 1),
          SizedBox(width: _panelWidth, child: details),
        ],
      );
    }

    // Below the map rather than over it, where it would hide the credit the
    // tile servers' terms ask for.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: view),
        if (chosen != null)
          LayoutBuilder(
            builder: (context, _) => ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.4,
              ),
              child: Material(
                elevation: 3,
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                child: details,
              ),
            ),
          ),
      ],
    );
  }

  Widget _map(FarmMap map, MapBase base) {
    final theme = Theme.of(context);
    final palette = _Palette(theme, base);
    final chosen = _chosen;

    return FlutterMap(
      mapController: _camera,
      options: MapOptions(
        initialCameraFit: _fit(_focus(map)),
        minZoom: 3,
        maxZoom: 21,
        backgroundColor: palette.background,
        interactionOptions: const InteractionOptions(
          // North stays up, as a farm map is read.
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        onTap: (_, _) => _tap(null),
        onMapReady: () => _ready = true,
      ),
      children: [
        if (widget.services.tiles) base.layer(),
        MouseRegion(
          hitTestBehavior: HitTestBehavior.deferToChild,
          cursor: SystemMouseCursors.click,
          onHover: (event) => _hovered.value = switch (_hits.value) {
            LayerHitResult(:final hitValues) when hitValues.isNotEmpty => (
              item: hitValues.first,
              at: event.localPosition,
            ),
            _ => null,
          },
          onExit: (_) => _hovered.value = null,
          child: GestureDetector(
            onTap: () => _tap(_hits.value?.hitValues.firstOrNull),
            child: PolygonLayer<MapItem>(
              hitNotifier: _hits,
              polygons: [
                for (final property in map.properties)
                  if (property.shape case final shape?)
                    palette.property(
                      shape.corners,
                      item: property.item,
                      chosen: property.item == chosen,
                    ),
                for (final paddock in map.paddocks)
                  if (paddock.shape case final shape?)
                    palette.paddock(
                      shape.corners,
                      item: paddock.item,
                      chosen: paddock.item == chosen,
                      empty: paddock.summary.isEmpty,
                      label: '${paddock.name}\n${paddock.head} head',
                    ),
              ],
            ),
          ),
        ),
        MarkerLayer(
          markers: [
            for (final property in map.properties)
              if (property.extent case final extent?)
                Marker(
                  point: LatLng(extent.north, extent.center.longitude),
                  width: 280,
                  height: 44,
                  // Above its north edge, clear of its paddocks' labels.
                  alignment: Alignment.topCenter,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: _PropertyLabel(
                      property: property,
                      chosen: property.item == chosen,
                      onTap: () => _tap(property.item),
                      onHover: (at) => _hovered.value = at == null
                          ? null
                          : (item: property.item, at: at),
                    ),
                  ),
                ),
          ],
        ),
        if (widget.services.tiles) base.attribution(),
      ],
    );
  }
}

/// The shapes' colours, light over imagery and dark over streets, from the
/// scheme's fixed colours, which stay the same in a dark theme as the
/// background does.
class _Palette {
  _Palette(ThemeData theme, MapBase base)
    : background = base.isDark
          // Until the imagery arrives, or without a connection, light shapes
          // need something dark behind them.
          ? const Color(0xFF2E322C)
          : theme.colorScheme.surfaceContainerHighest,
      line = base.isDark
          ? theme.colorScheme.primaryFixed
          : theme.colorScheme.onPrimaryFixedVariant,
      chosenLine = base.isDark
          ? theme.colorScheme.tertiaryFixed
          : theme.colorScheme.onTertiaryFixedVariant,
      fill = theme.colorScheme.primaryFixed,
      // The layer paints its labels itself, so nothing is inherited.
      labelStyle = theme.textTheme.labelLarge!.copyWith(
        color: base.isDark ? Colors.white : theme.colorScheme.onPrimaryFixed,
        height: 1.2,
        shadows: [
          Shadow(
            color: base.isDark ? Colors.black : Colors.white,
            blurRadius: 3,
          ),
        ],
      );

  final Color background;
  final Color line;
  final Color chosenLine;
  final Color fill;
  final TextStyle labelStyle;

  Polygon<MapItem> property(
    List<LatLng> corners, {
    required MapItem item,
    required bool chosen,
  }) => Polygon(
    points: corners,
    color: fill.withValues(alpha: chosen ? 0.16 : 0.06),
    borderColor: chosen ? chosenLine : line,
    borderStrokeWidth: chosen ? 4 : 3,
    pattern: StrokePattern.dashed(segments: const [12, 8]),
    hitValue: item,
  );

  Polygon<MapItem> paddock(
    List<LatLng> corners, {
    required MapItem item,
    required bool chosen,
    required bool empty,
    required String label,
  }) => Polygon(
    points: corners,
    color: fill.withValues(alpha: (empty ? 0.12 : 0.35) + (chosen ? 0.2 : 0)),
    borderColor: chosen ? chosenLine : line,
    borderStrokeWidth: chosen ? 4 : 2,
    label: label,
    labelStyle: labelStyle,
    labelPlacementCalculator: const PolygonLabelPlacementCalculator.polylabel(),
    hitValue: item,
  );
}

/// A property's name and head, over the middle of its north edge.
class _PropertyLabel extends StatelessWidget {
  const _PropertyLabel({
    required this.property,
    required this.chosen,
    required this.onTap,
    required this.onHover,
  });

  final MappedProperty property;
  final bool chosen;
  final VoidCallback onTap;

  /// Where the pointer is, in the map's own coordinates, or null once it has
  /// left.
  final ValueChanged<Offset?> onHover;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final camera = MapCamera.of(context);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onHover: (event) {
        final box = context.findRenderObject()! as RenderBox;
        final anchor = camera.latLngToScreenOffset(
          LatLng(property.extent!.north, property.extent!.center.longitude),
        );
        // The label sits centred above its anchor.
        onHover(
          anchor +
              event.localPosition -
              Offset(box.size.width / 2, box.size.height),
        );
      },
      onExit: (_) => onHover(null),
      child: GestureDetector(
        onTap: onTap,
        child: Material(
          shape: const StadiumBorder(),
          elevation: 2,
          color: chosen ? colors.tertiaryContainer : colors.surfaceContainer,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              '${property.name} · ${property.head} head',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelLarge?.copyWith(
                color: chosen ? colors.onTertiaryContainer : colors.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Keeps a hover card beside the pointer and inside the map.
class _HoverCardAt extends StatelessWidget {
  const _HoverCardAt({required this.at, required this.child});

  final Offset at;
  final Widget child;

  static const _gap = 16.0;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: CustomSingleChildLayout(
          delegate: _BesidePointer(at, _gap),
          child: child,
        ),
      ),
    );
  }
}

class _BesidePointer extends SingleChildLayoutDelegate {
  _BesidePointer(this.at, this.gap);

  final Offset at;
  final double gap;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(
        Size(
          constraints.maxWidth.clamp(0, 280),
          (constraints.maxHeight - 2 * gap).clamp(0, double.infinity),
        ),
      );

  @override
  Offset getPositionForChild(Size size, Size child) {
    // Right of and below the pointer, unless that runs off the map.
    var x = at.dx + gap;
    if (x + child.width > size.width) x = at.dx - gap - child.width;
    var y = at.dy + gap;
    if (y + child.height > size.height) y = at.dy - gap - child.height;
    return Offset(
      x.clamp(0, (size.width - child.width).clamp(0, double.infinity)),
      y.clamp(0, (size.height - child.height).clamp(0, double.infinity)),
    );
  }

  @override
  bool shouldRelayout(_BesidePointer old) => old.at != at || old.gap != gap;
}

class _MapControls extends StatelessWidget {
  const _MapControls({
    required this.base,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onFitEverything,
    required this.onBase,
  });

  final MapBase base;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback? onFitEverything;
  final ValueChanged<MapBase> onBase;

  @override
  Widget build(BuildContext context) {
    final next = base == MapBase.satellite
        ? MapBase.streets
        : MapBase.satellite;

    return Material(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      color: Theme.of(context).colorScheme.surfaceContainer,
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Zoom in',
            icon: const Icon(Icons.add),
            onPressed: onZoomIn,
          ),
          IconButton(
            tooltip: 'Zoom out',
            icon: const Icon(Icons.remove),
            onPressed: onZoomOut,
          ),
          IconButton(
            tooltip: 'Show everything drawn',
            icon: const Icon(Icons.fit_screen_outlined),
            onPressed: onFitEverything,
          ),
          IconButton(
            tooltip: 'Show ${next.label.toLowerCase()}',
            icon: Icon(next.icon),
            onPressed: () => onBase(next),
          ),
        ],
      ),
    );
  }
}
