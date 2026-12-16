import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kDoubleTapSlop, kDoubleTapTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../data/boundary.dart';
import '../../data/app_settings.dart';
import '../../data/boundary_fit.dart';
import '../../data/livestock_repository.dart';
import '../../data/repository_scope.dart';
import '../../shell/breakpoints.dart';
import '../../shell/figure.dart';
import '../../shell/form_dialog.dart';
import '../../shell/full_screen/full_screen.dart';
import '../../shell/search_picker.dart';
import '../properties/name_dialog.dart';
import '../transfers/movement_dialog.dart';
import 'boundary_draft.dart';
import 'boundary_editor.dart';
import 'camera_glide.dart';
import 'colour_by.dart';
import 'farm_map.dart';
import 'import_dialog.dart';
import 'keyboard_in_use.dart';
import 'locator.dart';
import 'map_palette.dart';
import 'map_panel.dart';
import 'map_services.dart';
import 'map_tiles.dart';
import 'paths.dart';
import 'place_finder.dart';

/// Every property and paddock drawn on the ground, each showing its head
/// counts on hover and its details once chosen, on one page with no bar. A
/// link in names what to choose with `?property=` or `?paddock=`, and
/// `&draw=1` to draw its boundary or `&draw=new` a new paddock in it.
class MapPage extends StatefulWidget {
  const MapPage({
    super.key,
    this.propertyId,
    this.paddockId,
    this.draw,
    required this.services,
  });

  final String? propertyId;
  final String? paddockId;
  final MapDraw? draw;
  final MapServices services;

  @override
  State<MapPage> createState() => _MapPageState();
}

/// Where the map starts while nothing is drawn.
final _australia = LatLngBounds(const LatLng(-44, 112), const LatLng(-10, 154));

/// How far the camera fits in to one paddock: the imagery gets no sharper.
const _closest = 17.0;

/// How far out and in the map goes.
const _farthest = 3.0, _deepest = 21.0;

const _panelWidth = 360.0;

/// Whether the panel beside the map on a wide window is put away, kept.
const _panelSetting = 'map.panel';

class _MapPageState extends State<MapPage> with SingleTickerProviderStateMixin {
  LivestockRepository? _repository;
  late Stream<Overview> _overview;
  final _camera = MapController();
  late final _glide = CameraGlide(_camera, this);

  /// The sheet over a narrow map: one for details and one for drawing, so
  /// each starts at its own height.
  final _detailsSheet = DraggableScrollableController();
  final _drawSheet = DraggableScrollableController();
  DraggableScrollableController get _sheet =>
      _drawing ? _drawSheet : _detailsSheet;

  /// Whether a sheet is over the map, and how tall it starts, which is how
  /// tall it is until it has been laid out.
  bool _sheeted = false;
  double _sheetStart = 0;

  /// The sheet's lowest stop, its heading alone, as a fraction of the map.
  double _sheetLowest = 0;

  /// Where the sheet was when a mob began to be dragged from it.
  double? _sheetBeforeDrag;

  void _slideSheet(double to) => _detailsSheet.animateTo(
    to,
    duration: const Duration(milliseconds: 200),
    curve: Curves.easeOut,
  );

  double get _sheetPixels => !_sheeted
      ? 0
      : _sheet.isAttached
      ? _sheet.pixels
      : _sheetStart;

  /// The sheet's heights: its heading alone, which reads as the hover card
  /// does (name, property, head and area), and as it starts, enough to act
  /// on.
  static const _sheetHeading = 116.0, _sheetDetails = 224.0;
  static const _sheetDrawing = 300.0;

  /// Above the whole page, for the keys that end or undo drawing from
  /// anywhere on it.
  final _drawKeys = FocusNode(
    debugLabel: 'Drawing',
    canRequestFocus: false,
    skipTraversal: true,
  );

  /// The map's own, which its keys need.
  final _mapKeys = FocusNode(debugLabel: 'Map');

  /// Shows the crosshair and the map's focus.
  final _keyboard = KeyboardInUse();

  /// Each label's size, as the shapes' style draws it.
  final _measured = <(String, TextStyle), Size>{};
  final LayerHitNotifier<MapItem> _hits = ValueNotifier(null);
  final _hovered = ValueNotifier<({MapItem item, MapItem? next, Offset at})?>(
    null,
  );

  /// What a click where the pointer is would choose, lit on the map. Apart
  /// from [_hovered], so the map redraws only as it changes, not as the
  /// pointer moves.
  final _lit = ValueNotifier<MapItem?>(null);

  /// Where a mob dragged from the details would go, were it dropped now.
  final _dropOn = ValueNotifier<MappedPaddock?>(null);
  final _dropKey = GlobalKey();
  Overview? _seen;
  FarmMap? _latest;

  /// The boundary being drawn, from when the map has loaded until drawing
  /// ends.
  BoundaryDraft? _draft;
  bool _saving = false;

  /// What is measured, while the Measure control is on, and whether as an
  /// area rather than a distance.
  BoundaryDraft? _measure;
  bool _measureArea = false;

  /// The boundary drawn, or else what is measured: whichever a tap on the
  /// map adds a corner to.
  BoundaryDraft? get _editing => _drawing ? _draft : _measure;

  /// Following the device, from the first press of My location, and where
  /// it is once known.
  StreamSubscription<Fix>? _following;
  Fix? _fix;

  /// The map is ready for [_camera] to move it.
  bool _ready = false;

  /// Whether the map made next fits what is chosen, rather than opening
  /// where the last left off.
  bool _fitOnMake = false;

  /// When the map's credit first opened.
  DateTime? _creditFrom;

  /// What is chosen, and whether it is being drawn. Held here rather than in
  /// the URL, which only carries a link from another page in.
  MapItem? _chosen;
  MapDraw? _draw;

  static MapItem? _linked(MapPage page) =>
      switch ((page.paddockId, page.propertyId)) {
        (final id?, _) => PaddockItem(id),
        (_, final id?) => PropertyItem(id),
        _ => null,
      };

  /// What is drawn: the chosen one's boundary, a new paddock in the chosen
  /// property, or a new property, with nothing chosen.
  MapDraw? get _drawn => switch (_draw) {
    MapDraw.boundary when _chosen != null => MapDraw.boundary,
    MapDraw.newPaddock when _chosen is PropertyItem => MapDraw.newPaddock,
    MapDraw.newProperty when _chosen == null => MapDraw.newProperty,
    _ => null,
  };

  bool get _drawing => _drawn != null;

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
  void initState() {
    super.initState();
    _chosen = _linked(widget);
    _draw = widget.draw;
    _forgetLink();
    _hovered.addListener(
      () => _lit.value = switch (_hovered.value) {
        (:final next?, item: _, at: _) => next,
        (:final item, next: _, at: _) => item,
        null => null,
      },
    );
    _mapKeys.addListener(_aimSoon);
    _keyboard.addListener(_aimSoon);
  }

  @override
  void didUpdateWidget(MapPage old) {
    super.didUpdateWidget(old);
    final linked = _linked(widget);
    // Only a link in moves the map; the URL losing it after does not.
    if (linked == null || (linked == _linked(old) && widget.draw == old.draw)) {
      return;
    }
    _go(linked, draw: widget.draw, build: false);
    _forgetLink();
  }

  /// Takes a link's choice out of the URL once it is followed, so the URL
  /// doesn't go on naming what may no longer be chosen.
  void _forgetLink() {
    if (_linked(widget) == null && widget.draw == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Router.neglect(context, () => context.go(mapPath));
    });
  }

  /// Chooses [item], and draws it while [draw], ending whatever drawing it
  /// replaces. The camera goes to it unless [fit] is false, as for a tap on
  /// the map, where it already is.
  void _go(MapItem? item, {MapDraw? draw, bool fit = true, bool build = true}) {
    final moved = item != _chosen;
    final wasEditing = _editing != null;
    void apply() {
      final redraw = draw != _draw;
      _chosen = item;
      _draw = draw;
      if (moved || redraw || !_drawing) _dropDraft();
      if (_drawing) _endMeasure();
    }

    build ? setState(apply) : apply();
    if (moved && fit) {
      // A map made anew for drawing fits itself once it knows its size,
      // under the banner; one fitted now would go by the size it had.
      if (wasEditing != (_drawing || _measure != null)) {
        _fitOnMake = true;
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) => _fitChosen());
      }
    }
    _aimSoon();
  }

  @override
  void dispose() {
    _following?.cancel();
    _draft?.dispose();
    _measure?.dispose();
    _drawKeys.dispose();
    _mapKeys.dispose();
    _keyboard.dispose();
    _detailsSheet.dispose();
    _drawSheet.dispose();
    _glide.dispose();
    _camera.dispose();
    _hits.dispose();
    _hovered.dispose();
    _lit.dispose();
    _dropOn.dispose();
    _doubleTapWindow?.cancel();
    super.dispose();
  }

  /// Around what is chosen: a paddock's own boundary, or its property's while
  /// it has none; a property's; or everything. Null for something with
  /// nothing drawn to go to, which leaves the camera where it is.
  LatLngBounds? _focus(FarmMap map) => switch (_chosen) {
    PaddockItem(:final id) =>
      map.paddock(id)?.extent ?? map.paddock(id)?.property.extent,
    PropertyItem(:final id) => map.property(id)?.extent,
    null => map.extent,
  };

  CameraFit _fit(LatLngBounds? bounds) => CameraFit.bounds(
    bounds: bounds ?? _australia,
    // Clear of the controls down the right.
    padding: EdgeInsetsDirectional.fromSTEB(
      48,
      48,
      96,
      48 + _sheetPixels,
    ).resolve(Directionality.of(context)),
    maxZoom: _closest,
  );

  /// The platform asks for less motion, so the camera cuts rather than
  /// glides.
  bool get _still => MediaQuery.disableAnimationsOf(context);

  bool get _panelShown => _repository!.settings[_panelSetting] != 'hidden';

  void _fitChosen() {
    if (!mounted || !_ready) return;
    if (_latest case final map?) {
      if (_focus(map) case final bounds?) {
        _glide.fit(_fit(bounds), instant: _still);
      }
    }
  }

  void _fitEverything() {
    if (_latest case final map?) {
      _glide.fit(_fit(map.extent), instant: _still);
    }
  }

  /// Chooses [item] from a tap on the map, which leaves the camera alone.
  void _tap(MapItem? item) {
    if (item != _chosen) _go(item, fit: false);
  }

  /// The last tap on a shape, where on the screen and what it chose, while
  /// another there would make it a double tap.
  ({Offset at, MapItem? chose})? _lastTap;
  Timer? _doubleTapWindow;

  /// A tap on a shape at [at], which would choose [item]. A second one soon
  /// after, close by, is a double tap: instead of going a layer deeper it
  /// keeps what the first chose and brings the camera to it. Each tap
  /// chooses as it lands, so a single one never waits to rule out a double.
  void _tapOn(MapItem? item, Offset at) {
    _doubleTapWindow?.cancel();
    if (_lastTap case (
      at: final first,
      :final chose,
    ) when (at - first).distance <= kDoubleTapSlop) {
      _lastTap = null;
      _go(chose, fit: false);
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitChosen());
      return;
    }
    _tap(item);
    _lastTap = (at: at, chose: item);
    _doubleTapWindow = Timer(kDoubleTapTimeout, () => _lastTap = null);
  }

  void _hover(Offset at) => _hovered.value = switch (_hits.value) {
    LayerHitResult(:final hitValues) when hitValues.isNotEmpty => (
      item: hitValues.first,
      next: _tapping(hitValues),
      at: at,
    ),
    _ => null,
  };

  /// What a tap on [hits], top first, chooses. From the bottom up: the
  /// property, then the paddock in it, then the property again. A tap
  /// elsewhere keeps to the depth already chosen, so with a paddock chosen,
  /// a tap on another takes that paddock.
  MapItem? _tapping(List<MapItem> hits) {
    if (hits.isEmpty) return null;
    final up = hits.reversed.toList();
    final i = _chosen == null ? -1 : up.indexOf(_chosen!);
    if (i >= 0) return up[(i + 1) % up.length];
    return up[math.min(_chosen is PaddockItem ? 1 : 0, up.length - 1)];
  }

  /// Whether a tap on [paddock] chooses it, as [_tapping] does, rather than
  /// its property first.
  bool _inReach(MappedPaddock paddock) => switch (_chosen) {
    PaddockItem() => true,
    PropertyItem(:final id) =>
      id == paddock.property.id || paddock.property.shape == null,
    null => paddock.property.shape == null,
  };

  /// Chooses [item] from outside the map, so the camera goes to it.
  void _choose(MapItem? item) => _go(item);

  /// The drawn shapes at [at] on [camera]'s screen, top first, as a tap's
  /// hits are: every property under every paddock.
  static List<MapItem> _hitsAt(FarmMap map, MapCamera camera, Offset at) {
    bool covers(Boundary shape) =>
        (Path()..addPolygon([
              for (final corner in shape.corners)
                camera.latLngToScreenOffset(corner),
            ], true))
            .contains(at);
    return [
      for (final property in map.properties)
        if (property.shape case final shape? when covers(shape)) property.item,
      for (final paddock in map.paddocks)
        if (paddock.shape case final shape? when covers(shape)) paddock.item,
    ].reversed.toList();
  }

  /// The paddock a mob dragged from [drag]'s paddock would go to if dropped
  /// at [at], on the screen: another drawn one in the same property.
  MappedPaddock? _dropTarget(MobDrag drag, Offset at) {
    final map = _latest;
    final box = _dropKey.currentContext?.findRenderObject();
    if (map == null || box is! RenderBox) return null;
    final under = _hitsAt(
      map,
      _camera.camera,
      box.globalToLocal(at),
    ).whereType<PaddockItem>().firstOrNull;
    final to = under == null ? null : map.paddock(under.id);
    return to != null &&
            to.id != drag.from.id &&
            to.property.id == drag.from.property.id
        ? to
        : null;
  }

  void _dragOver(MobDrag? drag, Offset? at) {
    final to = drag == null || at == null ? null : _dropTarget(drag, at);
    _dropOn.value = to;
    _lit.value = to?.item;
  }

  void _drop(MobDrag drag, Offset at) {
    final to = _dropTarget(drag, at);
    _dragOver(null, null);
    if (to == null) return;
    showMoveMobDialog(
      context,
      repository: _repository!,
      from: drag.from.row,
      mob: drag.mob,
      to: to.row,
    );
  }

  /// Every drawn shape in the order [ and ] step through them: each
  /// property, then its paddocks.
  static List<MapItem> _walk(FarmMap map) => [
    for (final property in map.properties) ...[
      if (property.shape != null) property.item,
      for (final paddock in property.paddocks)
        if (paddock.shape != null) paddock.item,
    ],
  ];

  /// Whether the crosshair shows what Space would choose, in [_hovered].
  bool _aiming = false;
  bool _aimDue = false;

  /// [_aim] once this frame is drawn: the camera, the focus or what is
  /// chosen may change while one is being built.
  void _aimSoon() {
    if (_aimDue) return;
    _aimDue = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _aimDue = false;
        if (mounted) _aim();
      })
      ..ensureVisualUpdate();
  }

  /// Lights what Space would choose at the crosshair, with its card, while
  /// the keys have the map and nothing is being drawn or measured.
  void _aim() {
    final map = _latest;
    if (map == null ||
        !_ready ||
        _editing != null ||
        !_mapKeys.hasPrimaryFocus ||
        !_keyboard.value) {
      if (_aiming) {
        _aiming = false;
        _hovered.value = null;
      }
      return;
    }
    final camera = _camera.camera;
    final at = aimPointOf(camera, inset: _sheetPixels);
    final hits = _hitsAt(map, camera, at);
    _aiming = true;
    _hovered.value = hits.isEmpty
        ? null
        : (item: hits.first, next: _tapping(hits), at: at);
  }

  /// Space or Enter chooses what is under the crosshair, as a tap there
  /// would, and [ and ] the shape before or after, which the camera brings
  /// under it.
  bool _chooseKey(LogicalKeyboardKey key) {
    final map = _latest;
    if (map == null) return false;
    switch (key) {
      case LogicalKeyboardKey.space ||
          LogicalKeyboardKey.enter ||
          LogicalKeyboardKey.numpadEnter:
        final camera = _heading;
        _tap(
          _tapping(
            _hitsAt(map, camera, aimPointOf(camera, inset: _sheetPixels)),
          ),
        );
      case LogicalKeyboardKey.bracketLeft || LogicalKeyboardKey.bracketRight:
        final walk = _walk(map);
        if (walk.isEmpty) return true;
        final chosen = _chosen;
        final i = chosen == null ? -1 : walk.indexOf(chosen);
        final next = key == LogicalKeyboardKey.bracketRight
            ? (i + 1) % walk.length
            : (i < 0 ? walk.length - 1 : (i - 1 + walk.length) % walk.length);
        final item = walk[next];
        final (shape, extent) = switch (item) {
          PropertyItem(:final id) => (
            map.property(id)!.shape!,
            map.property(id)!.extent,
          ),
          PaddockItem(:final id) => (
            map.paddock(id)!.shape!,
            map.paddock(id)!.extent,
          ),
        };
        _go(item, fit: false);
        // Where its label goes under the crosshair, not its middle, which
        // may be outside an L-shaped paddock; zoomed out until all of it
        // is in sight around that. Once built, as on a phone choosing it
        // brings up the sheet, and the crosshair rises above it.
        final at = const PolygonLabelPlacementCalculator.polylabel()(
          Polygon(points: shape.corners),
        );
        final e = extent!;
        final around = LatLngBounds.fromPoints([
          e.southWest,
          e.northEast,
          LatLng(2 * at.latitude - e.south, 2 * at.longitude - e.west),
          LatLng(2 * at.latitude - e.north, 2 * at.longitude - e.east),
        ]);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _chosen != item) return;
          _aimAt(at, zoom: _fit(around).fit(_camera.camera).zoom);
        });
      default:
        return false;
    }
    return true;
  }

  /// A property's drawn paddocks, which its boundary must take in, in the
  /// order its draft holds them.
  static List<MappedPaddock> _held(MappedProperty? property) => [
    for (final paddock in property?.paddocks ?? const <MappedPaddock>[])
      if (paddock.shape != null) paddock,
  ];

  /// The drawn paddocks beside [paddock] in its property, which it must
  /// not overlap, in the order its draft keeps them.
  static List<MappedPaddock> _besides(MappedPaddock paddock) => [
    for (final other in _held(paddock.property))
      if (other.id != paddock.id) other,
  ];

  /// Starts drawing what is chosen from its boundary as it stands, or a new
  /// paddock or property from nothing, once the map has loaded. A paddock is
  /// drawn within its property and clear of its neighbours, and a property
  /// around its paddocks and up to its neighbours.
  void _startDraft(FarmMap map) {
    if (!_drawing || _draft != null) return;
    // A link to something since removed shows it gone, not an empty drawing.
    _draft = switch ((_drawn, _chosen)) {
      (MapDraw.newProperty, null) => BoundaryDraft(
        const [],
        neighbours: [for (final (_, shape) in _otherProperties(map)) shape],
      ),
      (MapDraw.newPaddock, PropertyItem(:final id)) => switch (map.property(
        id,
      )) {
        final property? => BoundaryDraft(
          const [],
          within: property.shape,
          neighbours: [for (final k in _held(property)) k.shape!],
        ),
        null => null,
      },
      (_, PaddockItem(:final id)) => switch (map.paddock(id)) {
        final paddock? => BoundaryDraft(
          paddock.shape?.corners ?? const [],
          within: paddock.property.shape,
          neighbours: [for (final k in _besides(paddock)) k.shape!],
        ),
        null => null,
      },
      (_, PropertyItem(:final id)) => switch (map.property(id)) {
        final property? => BoundaryDraft(
          property.shape?.corners ?? const [],
          holds: [for (final paddock in _held(property)) paddock.shape!],
          neighbours: [
            for (final (_, shape) in _otherProperties(map, id)) shape,
          ],
        ),
        null => null,
      },
      _ => null,
    };
    if (_draft != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _draft != null) _mapKeys.requestFocus();
      });
    }
  }

  void _dropDraft() {
    _draft?.dispose();
    _draft = null;
    _saving = false;
  }

  /// Whether drawing may end, asking first if anything is drawn unsaved.
  Future<bool> _mayStopDrawing() async {
    final draft = _draft;
    if (!_drawing || draft == null || !draft.changed) return true;
    final discard = await showFormDialog<bool>(
      context,
      builder: (context) => FormDialog(
        title: 'Discard this boundary?',
        dismissLabel: 'Keep drawing',
        actionLabel: 'Discard',
        onAction: () => Navigator.of(context).pop(true),
        children: const [Text('What you have drawn since opening it is lost.')],
      ),
    );
    return discard ?? false;
  }

  Future<void> _cancelDrawing() async {
    if (await _mayStopDrawing() && mounted) _choose(_chosen);
  }

  /// Saves what is drawn, but a paddock only within its property and clear
  /// of its neighbours, and a property only around its paddocks, or else
  /// fitted to them when asked. A new paddock or property is named last.
  Future<void> _save() async {
    final draft = _draft;
    final drawn = draft?.boundary;
    final map = _latest;
    if (draft == null || drawn == null || map == null) return;
    final repository = _repository!;

    final Future<void> Function() write;
    switch ((_drawn, _chosen)) {
      case (MapDraw.newProperty, null):
        final trimmed = await _trimOff(
          drawn,
          name: 'the new property',
          kind: 'Properties',
          neighbours: _otherProperties(map),
        );
        if (trimmed == null || !mounted) return;
        final name = await promptForName(
          context,
          title: 'Name the new property',
          hint: 'Riverbend Downs',
          askForPic: true,
        );
        if (name == null || !mounted) return;
        setState(() => _saving = true);
        final created = await repository.createProperty(
          name.value,
          pic: name.pic,
          boundary: trimmed,
        );
        if (!mounted) return;
        // It is already in view, where it was drawn.
        _go(PropertyItem(created), fit: false);
        return;
      case (MapDraw.newPaddock, PropertyItem(:final id)):
        final property = map.property(id);
        if (property == null) return;
        final fitted = await _fitPaddock(
          drawn,
          property,
          name: 'the new paddock',
          neighbours: _held(property),
        );
        if (fitted == null || !mounted) return;
        final name = await promptForName(
          context,
          title: 'Name the new paddock',
          hint: 'North Ridge',
        );
        if (name == null || !mounted) return;
        setState(() => _saving = true);
        final [created] = await repository.setBoundaries(
          id,
          property: fitted.widened,
          newPaddocks: [(name.value, fitted.boundary)],
        );
        if (!mounted) return;
        // It is already in view, where it was drawn.
        _go(PaddockItem(created), fit: false);
        return;
      case (_, PaddockItem(:final id)):
        final paddock = map.paddock(id);
        if (paddock == null) return;
        final fitted = await _fitPaddock(
          drawn,
          paddock.property,
          name: paddock.name,
          neighbours: _besides(paddock),
        );
        if (fitted == null) return;
        write = () => repository.setBoundaries(
          paddock.property.id,
          property: fitted.widened,
          paddocks: {id: fitted.boundary},
        );
      case (_, PropertyItem(:final id)):
        final others = _otherProperties(map, id);
        final trimmed = await _trimOff(
          drawn,
          name: map.property(id)?.name ?? 'it',
          kind: 'Properties',
          neighbours: others,
        );
        if (trimmed == null || !mounted) return;
        // Its paddocks as trimmed, which may leave out more than was drawn.
        final out = [
          for (final paddock in _held(map.property(id)))
            if (paddock.shape!.partsOutside(trimmed).isNotEmpty) paddock,
        ];
        if (out.isEmpty) {
          write = () => repository.setPropertyBoundary(id, trimmed);
          break;
        }
        final names = listed([for (final paddock in out) paddock.name]);
        final one = out.length == 1;
        final widened = trimmed.takingIn([
          for (final paddock in out) paddock.shape!,
        ]);
        final over = widened == null
            ? const <String>[]
            : overlapped(widened, others);
        final widen = await showFormDialog<bool>(
          context,
          builder: (_) => WidenDialog(
            title: 'It leaves out part of $names',
            message:
                'A property takes in all its paddocks. Widen what you have '
                'drawn to take ${one ? 'it' : 'them'} in, or keep drawing.',
            widenLabel: 'Take ${one ? 'it' : 'them'} in',
            cannot: widened == null
                ? one
                      ? '$names doesn’t meet it'
                      : 'Not all of them meet it'
                : over.isNotEmpty
                ? 'Taking ${one ? 'it' : 'them'} in would overlap '
                      '${listed(over)}'
                : null,
          ),
        );
        if (widen != true || widened == null || over.isNotEmpty) return;
        write = () => repository.setPropertyBoundary(id, widened);
      case _:
        return;
    }

    if (!mounted) return;
    setState(() => _saving = true);
    await write();
    if (mounted) _choose(_chosen);
  }

  /// [drawn] as a paddock of [property] may be, asking first: trimmed off
  /// the [neighbours] it overlaps, and with the property widened to take
  /// in what lies outside it. Null to keep drawing.
  Future<({Boundary boundary, Boundary? widened})?> _fitPaddock(
    Boundary drawn,
    MappedProperty property, {
    required String name,
    required List<MappedPaddock> neighbours,
  }) async {
    final boundary = await _trimOff(
      drawn,
      name: name,
      kind: 'Paddocks',
      neighbours: [for (final n in neighbours) (n.name, n.shape!)],
    );
    if (boundary == null || !mounted) return null;

    final shape = property.shape;
    if (shape == null || boundary.liesWithin(shape)) {
      return (boundary: boundary, widened: null);
    }
    final widened = shape.takingIn([boundary]);
    final over = switch ((widened, _latest)) {
      (final widened?, final map?) => overlapped(
        widened,
        _otherProperties(map, property.id),
      ),
      _ => const <String>[],
    };
    final widen = await showFormDialog<bool>(
      context,
      builder: (_) => WidenDialog(
        title: 'Part of $name is outside ${property.name}',
        message:
            'A paddock lies within its property. Widen the property’s '
            'boundary to take it in, or keep drawing to bring the '
            'paddock inside.',
        widenLabel: 'Widen property',
        cannot: widened == null
            ? 'It doesn’t meet ${property.name}’s boundary'
            : over.isNotEmpty
            ? 'Widening it would overlap ${listed(over)}'
            : null,
      ),
    );
    if (widen != true || widened == null || over.isNotEmpty) return null;
    return (boundary: boundary, widened: widened);
  }

  /// Every drawn property but [id]'s, by name, as a property being drawn
  /// must keep clear of.
  List<(String, Boundary)> _otherProperties(FarmMap map, [String? id]) => [
    for (final other in map.properties)
      if (other.id != id)
        if (other.shape case final shape?) (other.name, shape),
  ];

  /// [drawn] clear of the [neighbours] it overlaps, trimmed back to their
  /// edges if asked, or as it is if it overlaps none. Null to keep drawing.
  /// [kind] is what doesn't overlap, as "Paddocks".
  Future<Boundary?> _trimOff(
    Boundary drawn, {
    required String name,
    required String kind,
    required List<(String name, Boundary shape)> neighbours,
  }) async {
    final over = [
      for (final neighbour in neighbours)
        if (drawn.partsInside(neighbour.$2).isNotEmpty) neighbour,
    ];
    if (over.isEmpty) return drawn;
    final names = listed([for (final (name, _) in over) name]);
    final trimmed = drawn.trimmedBy([for (final (_, shape) in over) shape]);

    final trim = await showFormDialog<bool>(
      context,
      builder: (_) => WidenDialog(
        title: 'Part of $name overlaps $names',
        message:
            '$kind don’t overlap. Trim it back to the edge of $names, '
            'or keep drawing.',
        widenLabel: 'Trim to fit',
        cannot: trimmed == null ? 'Trimming would leave it in pieces' : null,
      ),
    );
    return trim == true ? trimmed : null;
  }

  /// Every property and paddock, for the search to find as it is typed.
  List<OwnPlace> _ownPlaces(FarmMap map) => [
    for (final property in map.properties) ...[
      (
        name: property.name,
        detail: property.row.pic == null
            ? 'Property'
            : 'Property · PIC ${property.row.pic}',
        icon: Icons.home_work_outlined,
        alsoFoundBy: property.row.pic,
        onChoose: () => _choose(property.item),
      ),
      for (final paddock in property.paddocks)
        (
          name: paddock.name,
          detail: '${property.name} · ${figure(paddock.head)} head',
          icon: Icons.grass,
          alsoFoundBy: property.name,
          onChoose: () => _choose(paddock.item),
        ),
    ],
  ];

  /// Measures from nothing, snapping to everything drawn.
  void _startMeasure(FarmMap map) {
    _measure = BoundaryDraft(
      const [],
      nearby: [
        for (final property in map.properties) ?property.shape,
        for (final paddock in map.paddocks) ?paddock.shape,
      ],
    );
    _mapKeys.requestFocus();
  }

  void _endMeasure() {
    _measure?.dispose();
    _measure = null;
    _measureArea = false;
  }

  /// Goes to where the device is, following it from the first press on.
  void _locate(Locator locator) {
    if (_fix case final fix?) return _goTo(fix);
    if (_following != null) return;
    _following = locator.follow().listen(
      (fix) {
        final first = _fix == null;
        setState(() => _fix = fix);
        if (first) _goTo(fix);
      },
      onError: (Object error) {
        _following = null;
        if (!mounted) return;
        setState(() => _fix = null);
        final problem = error is LocationUnavailable
            ? error.problem
            : LocationProblem.unavailable;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(problem.message)));
      },
      cancelOnError: true,
    );
    setState(() {});
  }

  void _goTo(Fix fix) =>
      _glide.to(fix.at, math.max(_glide.heading.zoom, 15), instant: _still);

  /// The device's place on the map, in the blue of every map's.
  List<Widget> _here(Fix fix) => [
    CircleLayer(
      circles: [
        CircleMarker(
          point: fix.at,
          radius: fix.metres,
          useRadiusInMeter: true,
          color: Colors.blue.withValues(alpha: 0.15),
          borderColor: Colors.blue.withValues(alpha: 0.5),
          borderStrokeWidth: 1,
        ),
      ],
    ),
    MarkerLayer(
      markers: [
        Marker(
          point: fix.at,
          width: 20,
          height: 20,
          child: Semantics(
            // Its own, or it is merged into the map's while the map has the
            // focus.
            container: true,
            label: 'You are here',
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.blue,
                border: Border.all(color: Colors.white, width: 3),
                boxShadow: const [
                  BoxShadow(color: Colors.black38, blurRadius: 3),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  ];

  /// From where the camera is heading, so quick presses add up.
  void _zoomBy(double step) {
    final heading = _glide.heading;
    _glide.to(
      heading.center,
      (heading.zoom + step).clamp(_farthest, _deepest),
      instant: _still,
      duration: const Duration(milliseconds: 250),
    );
  }

  /// From [heading] on, so quick presses add up.
  void _panBy(Offset by) {
    final heading = _glide.heading;
    final crs = _camera.camera.crs;
    _glide.to(
      crs.offsetToLatLng(
        crs.latLngToOffset(heading.center, heading.zoom) + by,
        heading.zoom,
      ),
      heading.zoom,
      instant: _still,
      duration: const Duration(milliseconds: 150),
    );
  }

  /// Brings [at] under the crosshair, at [zoom] or the zoom it is going to.
  void _aimAt(LatLng at, {double? zoom}) {
    final to = zoom ?? _glide.heading.zoom;
    final crs = _camera.camera.crs;
    _glide.to(
      crs.offsetToLatLng(
        crs.latLngToOffset(at, to) + Offset(0, _sheetPixels / 2),
        to,
      ),
      to,
      instant: _still,
      duration: zoom == null ? const Duration(milliseconds: 250) : null,
    );
  }

  /// The camera where it is heading.
  MapCamera get _heading {
    final heading = _glide.heading;
    return _camera.camera.withPosition(
      center: heading.center,
      zoom: heading.zoom,
    );
  }

  /// The map's keys, while it has the focus: the arrows pan it, by a little
  /// with Shift, and + and − zoom. Otherwise [_chooseKey]. Drawing or
  /// measuring, Space puts a corner
  /// at the crosshair, [ and ] choose the one before or after and bring it
  /// there, and M moves the chosen one to it.
  bool _mapKey(KeyEvent event) {
    if (event is KeyUpEvent) return false;
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isMetaPressed || keys.isAltPressed) {
      return false;
    }
    final key = event.logicalKey;
    final step = keys.isShiftPressed ? 4.0 : 64.0;
    final pan = switch (key) {
      LogicalKeyboardKey.arrowLeft => Offset(-step, 0),
      LogicalKeyboardKey.arrowRight => Offset(step, 0),
      LogicalKeyboardKey.arrowUp => Offset(0, -step),
      LogicalKeyboardKey.arrowDown => Offset(0, step),
      _ => null,
    };
    if (pan != null) {
      _panBy(pan);
      return true;
    }
    if (key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.add ||
        key == LogicalKeyboardKey.numpadAdd) {
      _zoomBy(1);
      return true;
    }
    if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      _zoomBy(-1);
      return true;
    }

    if (event is KeyRepeatEvent) return false;
    final editing = _editing;
    if (editing == null) return _chooseKey(key);
    // Where a step still gliding will leave it, so a quick Space lands
    // where the crosshair is going.
    final camera = _heading;
    LatLng aimed() => snapToGuides(
      editing.guides,
      aimOf(camera, inset: _sheetPixels),
      camera,
    );
    final count = editing.corners.length;
    final chosen = editing.selected;
    switch (key) {
      case LogicalKeyboardKey.space:
        editing.add(aimed());
      case LogicalKeyboardKey.bracketLeft || LogicalKeyboardKey.bracketRight
          when count > 0:
        final next = key == LogicalKeyboardKey.bracketRight
            ? (chosen == null ? 0 : (chosen + 1) % count)
            : (chosen == null ? count - 1 : (chosen - 1 + count) % count);
        editing.select(next);
        _aimAt(editing.corners[next]);
      case LogicalKeyboardKey.keyM when chosen != null:
        editing
          ..startMove(chosen)
          ..move(chosen, aimed());
      default:
        return false;
    }
    return true;
  }

  /// Esc, Enter, Delete and undo while drawing, and all but Enter while
  /// measuring.
  KeyEventResult _drawKey(FocusNode node, KeyEvent event) {
    if (_mapKeys.hasPrimaryFocus && _mapKey(event)) {
      return KeyEventResult.handled;
    }
    final draft = _drawing ? _draft : null;
    final editing = draft ?? _measure;
    if (editing == null &&
        event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        (_fullScreen?.on ?? false)) {
      _fullScreen!.on = false;
      return KeyEventResult.handled;
    }
    if (editing == null || event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final keys = HardwareKeyboard.instance;

    if (key == LogicalKeyboardKey.keyZ &&
        (keys.isControlPressed || keys.isMetaPressed) &&
        !keys.isShiftPressed) {
      editing.undo();
      return KeyEventResult.handled;
    }
    if (event is KeyRepeatEvent) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.escape) {
      if (draft != null) {
        _cancelDrawing();
      } else {
        setState(_endMeasure);
      }
      return KeyEventResult.handled;
    }
    // Enter and Delete belong to a button that has the focus.
    if (!_mapKeys.hasPrimaryFocus) return KeyEventResult.ignored;
    if (draft != null &&
        (key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter)) {
      if (draftBlocker(draft) == null && !_saving) _save();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.delete ||
        key == LogicalKeyboardKey.backspace) {
      editing.removeSelected();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// The shell's, which the map offers and puts away again.
  FullScreen? get _fullScreen => FullScreenScope.maybeOf(context);

  @override
  Widget build(BuildContext context) {
    final settings = _repository!.settings;
    final fullScreen = _fullScreen;
    // Left for another page, by a link from the details, the map gives the
    // whole screen back.
    if (fullScreen != null &&
        fullScreen.on &&
        !TickerMode.valuesOf(context).enabled) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => fullScreen.on = false,
      );
    }

    return StreamBuilder<Overview>(
      stream: _overview,
      builder: (context, snapshot) {
        final overview = snapshot.data;
        if (overview != null && !identical(overview, _seen)) {
          _seen = overview;
          _latest = FarmMap(overview.properties);
        }
        final map = overview == null ? null : _latest;
        if (map != null) _startDraft(map);

        // No bar: the rail or bottom bar says where this is, and the map
        // has the room.
        final page = Scaffold(
          body: map == null
              ? const Center(child: CircularProgressIndicator())
              : SafeArea(
                  bottom: false,
                  child: ListenableBuilder(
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
                ),
        );

        final keyed = Focus(
          focusNode: _drawKeys,
          includeSemantics: false,
          onKeyEvent: _drawKey,
          child: page,
        );
        // The system's back undoes what the map is doing before it leaves:
        // drawing, then measuring, then what is chosen, then full screen.
        return PopScope(
          canPop:
              !_drawing &&
              _measure == null &&
              _chosen == null &&
              !(fullScreen?.on ?? false),
          onPopInvokedWithResult: (popped, _) async {
            if (popped) return;
            if (_drawing) {
              if (await _mayStopDrawing() && mounted) _go(_chosen);
            } else if (_measure != null) {
              setState(_endMeasure);
            } else if (_chosen != null) {
              _go(null, fit: false);
            } else {
              fullScreen?.on = false;
            }
          },
          child: keyed,
        );
      },
    );
  }

  /// The property a new paddock goes in: that of what is chosen, or the
  /// only one. Null to ask which.
  MappedProperty? _paddockGoesIn(FarmMap map) => switch (_chosen) {
    PaddockItem(:final id) => map.paddock(id)?.property,
    PropertyItem(:final id) => map.property(id),
    null => map.properties.length == 1 ? map.properties.single : null,
  };

  /// Draws a new paddock in [_paddockGoesIn], or else the property asked for.
  Future<void> _newPaddock(BuildContext context, FarmMap map) async {
    final propertyId =
        _paddockGoesIn(map)?.id ??
        await showFormDialog<String>(
          context,
          builder: (_) => _WhichPropertyDialog(map: map),
        );
    if (propertyId == null || !context.mounted) return;
    _go(PropertyItem(propertyId), draw: MapDraw.newPaddock);
  }

  Future<void> _import(
    BuildContext context,
    FarmMap map,
    FileChooser chooseFile,
  ) async {
    final propertyId = await showFormDialog<String>(
      context,
      builder: (_) => ImportDialog(
        map: map,
        chooseFile: chooseFile,
        propertyId: switch (_chosen) {
          PaddockItem(:final id) => map.paddock(id)?.property.id,
          PropertyItem(:final id) => id,
          null => null,
        },
      ),
    );
    if (propertyId == null) return;
    // Around its new shapes, which the page's own stream may not have yet.
    final fresh = FarmMap(
      (await _repository!.watchOverview().first).properties,
    );
    if (!context.mounted) return;
    // Left to the fit below, around what the stream may not have yet.
    _go(PropertyItem(propertyId), fit: false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_ready) return;
      final bounds = fresh.property(propertyId)?.extent ?? fresh.extent;
      _glide.fit(_fit(bounds), instant: _still);
    });
  }

  Widget _layout(FarmMap map, MapBase base, {required bool wide}) {
    final chosen = _chosen;
    final draft = _drawing ? _draft : null;
    final colors = Theme.of(context).colorScheme;
    final paddock = switch (chosen) {
      PaddockItem(:final id) => map.paddock(id),
      _ => null,
    };
    final property = switch (chosen) {
      PropertyItem(:final id) => map.property(id),
      _ => null,
    };
    final name = paddock?.name ?? property?.name ?? '';
    final fresh = _drawn == MapDraw.newPaddock;
    final newProperty = _drawn == MapDraw.newProperty;
    final measure = _drawing ? null : _measure;
    _sheeted = !wide && (draft != null || chosen != null);

    Widget view() => Stack(
      children: [
        Positioned.fill(child: _map(map, base)),
        PositionedDirectional(
          top: 12,
          start: 12,
          // Clear of the controls.
          end: 76,
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (measure != null)
                    ListenableBuilder(
                      listenable: Listenable.merge([measure, _keyboard]),
                      builder: (context, _) => MeasurePanel(
                        draft: measure,
                        keyboard: _keyboard.value,
                        area: _measureArea,
                        unit: _repository!.settings.areaUnit,
                        onArea: (area) => setState(() => _measureArea = area),
                        onDone: () => setState(_endMeasure),
                      ),
                    )
                  else if (widget.services.places case final places?
                      when draft == null)
                    PlaceFinder(
                      search: places,
                      own: _ownPlaces(map),
                      near: () => _camera.camera.visibleBounds,
                      onFound: (place) => _glide.fit(
                        CameraFit.bounds(
                          bounds: place.bounds,
                          padding: const EdgeInsets.all(48),
                          maxZoom: 15,
                        ),
                        instant: _still,
                      ),
                    ),
                  if (widget.services.tileClient case final client?)
                    ValueListenableBuilder(
                      valueListenable: client.offline,
                      builder: (context, offline, _) => offline
                          ? Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: _OfflineNotice(
                                keepsTiles: client.keepsTiles,
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
          ),
        ),
        PositionedDirectional(
          top: 12,
          end: 12,
          child: _MapControls(
            layers: _LayersButton(
              base: base,
              onBase: (next) => next.keep(_repository!.settings),
              placeNames: MapBase.placeNamesOf(_repository!.settings),
              onPlaceNames: (on) =>
                  MapBase.keepPlaceNames(_repository!.settings, on),
              colourBy: ColourBy.of(_repository!.settings),
              onColourBy: (by) => by.keep(_repository!.settings),
              unit: _repository!.settings.areaUnit,
            ),
            onZoomIn: () => _zoomBy(1),
            onZoomOut: () => _zoomBy(-1),
            onFitEverything: map.extent == null ? null : _fitEverything,
            onLocate: switch (widget.services.locator) {
              final locator? => () => _locate(locator),
              null => null,
            },
            located: _fix != null,
            onMeasure: _drawing
                ? null
                : () => setState(
                    () => _measure == null ? _startMeasure(map) : _endMeasure(),
                  ),
            measuring: _measure != null,
            panel: wide ? _panelShown : null,
            onPanel: () => _repository!.settings.put(
              _panelSetting,
              _panelShown ? 'hidden' : 'shown',
            ),
            fullScreen: _fullScreen?.on,
            onFullScreen: () {
              final fullScreen = _fullScreen;
              if (fullScreen != null) fullScreen.on = !fullScreen.on;
            },
            actions: [
              if (!_drawing)
                _AddButton(
                  map: map,
                  chosen: chosen != null,
                  paddockGoesIn: _paddockGoesIn(map),
                  // Kept where it is, where the user has gone to draw it.
                  onNewProperty: () =>
                      _go(null, draw: MapDraw.newProperty, fit: false),
                  onNewPaddock: () => _newPaddock(context, map),
                  onImport: switch (widget.services.chooseFile) {
                    final chooseFile? => () => _import(
                      context,
                      map,
                      chooseFile,
                    ),
                    null => null,
                  },
                ),
            ],
          ),
        ),
        if (draft != null)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: colors.tertiary, width: 4),
                ),
              ),
            ),
          ),
        // The map's focus, inside drawing's frame.
        Positioned.fill(
          child: IgnorePointer(
            child: ListenableBuilder(
              listenable: Listenable.merge([_mapKeys, _keyboard]),
              builder: (context, _) =>
                  _mapKeys.hasPrimaryFocus && _keyboard.value
                  ? Padding(
                      key: const ValueKey('map focus'),
                      padding: EdgeInsets.all(draft != null ? 4 : 0),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(color: colors.primary, width: 3),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(color: colors.onPrimary),
                            ),
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ),
      ],
    );

    final Widget details;
    if (draft != null) {
      details = DrawPanel(
        draft: draft,
        keyboard: _keyboard,
        title: newProperty
            ? 'New property'
            : fresh
            ? 'New paddock in $name'
            : 'Boundary of $name',
        unit: _repository!.settings.areaUnit,
        hectaresNow: paddock?.row.hectares,
        within: fresh ? property?.name : paddock?.property.name,
        held: fresh ? const [] : [for (final k in _held(property)) k.name],
        neighbours: newProperty || (property != null && !fresh)
            ? [
                for (final (name, _) in _otherProperties(map, property?.id))
                  name,
              ]
            : [
                for (final k in switch (paddock) {
                  final paddock? => _besides(paddock),
                  null when fresh => _held(property),
                  null => const <MappedPaddock>[],
                })
                  k.name,
              ],
      );
    } else {
      details = MapDetails(
        map: map,
        chosen: chosen,
        dense: !wide,
        onChoose: _choose,
        onDraw: (item) => _go(item, draw: MapDraw.boundary),
        dropOn: _dropOn,
        // Out of the way of the paddocks a mob can be dropped on, and back
        // once it has been.
        onDragStarted: () {
          if (!_sheeted || !_detailsSheet.isAttached) return;
          _sheetBeforeDrag = _detailsSheet.size;
          _slideSheet(_sheetLowest);
        },
        onDragEnd: () {
          final before = _sheetBeforeDrag;
          _sheetBeforeDrag = null;
          if (before != null && _detailsSheet.isAttached) _slideSheet(before);
        },
      );
    }

    // The banner and frame that set drawing apart. The map keeps its key, so
    // the banner arriving above it doesn't rebuild it from scratch.
    final framed = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (draft != null)
          DrawBanner(
            draft: draft,
            title: newProperty
                ? 'Drawing a new property'
                : fresh
                ? 'Drawing a new paddock'
                : 'Drawing $name',
            onCancel: _cancelDrawing,
            onSave: _saving ? null : _save,
          ),
        Expanded(
          key: const ValueKey('map'),
          child: _sheeted
              ? _underSheet(view, details, drawing: draft != null)
              : view(),
        ),
      ],
    );

    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // A group, or Tab goes row by row across the map's controls and
          // the panel.
          Expanded(child: FocusTraversalGroup(child: framed)),
          _SidePanel(shown: _panelShown, still: _still, child: details),
        ],
      );
    }

    return framed;
  }

  /// [view] with [details] in a sheet over it, which drags between showing
  /// only its heading, enough to act on, and the whole map's height.
  Widget _underSheet(
    Widget Function() view,
    Widget details, {
    required bool drawing,
  }) => LayoutBuilder(
    builder: (context, box) {
      final height = box.maxHeight;
      final heading = (_sheetHeading / height).clamp(0.1, 0.3);
      final start = ((drawing ? _sheetDrawing : _sheetDetails) / height).clamp(
        heading + 0.05,
        0.6,
      );
      _sheetStart = start * height;
      _sheetLowest = heading;
      final controller = _sheet;

      return Stack(
        children: [
          Positioned.fill(child: view()),
          DraggableScrollableSheet(
            // Its own each, so each starts at its own height.
            key: ValueKey(drawing),
            controller: controller,
            minChildSize: heading,
            initialChildSize: start,
            snap: true,
            snapSizes: [start],
            builder: (context, scroll) => Material(
              elevation: 3,
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _Grabber(sheet: controller, stops: [heading, start, 1]),
                  Expanded(
                    child: PrimaryScrollController(
                      controller: scroll,
                      // On every platform: the details' list drags the sheet.
                      automaticallyInheritForPlatforms: TargetPlatform.values
                          .toSet(),
                      child: details,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );

  /// [layer] lifted clear of the sheet as it moves, as the tile servers'
  /// credit must be.
  Widget _clearOfSheet(Widget layer) => !_sheeted
      ? layer
      : ListenableBuilder(
          listenable: _sheet,
          builder: (context, child) => Padding(
            padding: EdgeInsets.only(bottom: _sheetPixels),
            child: child,
          ),
          child: layer,
        );

  Widget _map(FarmMap map, MapBase base) {
    final theme = Theme.of(context);
    final palette = MapPalette(theme, base);
    final chosen = _chosen;
    final draft = _drawing ? _draft : null;
    final editing = _editing;
    final settings = _repository!.settings;
    final shading = Shading(
      ColourBy.of(settings),
      [
        for (final k in map.paddocks)
          if (k.shape != null) k,
      ],
      dark: base.isDark,
      unit: settings.areaUnit,
      stockedFill: palette.fill,
      now: DateTime.now(),
    );

    // The property a paddock being drawn must lie within, which stays in
    // sight to draw up to, though it is what is chosen for a new paddock.
    final bound = switch ((_drawn, chosen)) {
      (MapDraw.newPaddock, PropertyItem(:final id)) => id,
      (MapDraw.boundary, PaddockItem(:final id)) =>
        map.paddock(id)?.property.id,
      _ => null,
    };

    // Rebuilt as the camera moves, for the labels that fit at its zoom.
    List<Polygon<MapItem>> shapes(MapCamera camera) => [
      for (final property in map.properties)
        if (property.shape case final shape?
            when draft == null ||
                property.item != chosen ||
                property.id == bound)
          palette.property(
            shape.corners,
            item: property.item,
            chosen: property.item == chosen,
            guide: draft != null,
            bound: property.id == bound,
          ),
      for (final paddock in map.paddocks)
        if (paddock.shape case final shape?
            when draft == null || paddock.item != chosen)
          palette.paddock(
            shape.corners,
            item: paddock.item,
            chosen: paddock.item == chosen,
            fill: shading.fillOf(paddock),
            label: draft == null
                ? _labelFor(paddock, camera, palette, shading)
                : null,
            faint: !_inReach(paddock),
            guide: draft != null,
          ),
    ];

    // Made anew as drawing or measuring starts and ends: flutter_map loses
    // taps once its double-tap delay changes under it. Each after the first
    // opens where the last left off, or the first size it is given, with
    // the banner's height taken off, fits it back to where the page opened.
    final fitting = !_ready || _fitOnMake;
    final flutterMap = FlutterMap(
      key: ValueKey(editing != null),
      mapController: _camera,
      options: MapOptions(
        initialCameraFit: fitting ? _fit(_focus(map) ?? map.extent) : null,
        initialCenter: fitting
            ? const MapOptions().initialCenter
            : _camera.camera.center,
        initialZoom: fitting
            ? const MapOptions().initialZoom
            : _camera.camera.zoom,
        minZoom: _farthest,
        maxZoom: _deepest,
        backgroundColor: palette.background,
        interactionOptions: InteractionOptions(
          // North stays up, as a farm map is read. While drawing or
          // measuring, a second tap is another corner rather than a zoom.
          flags: editing == null
              ? InteractiveFlag.all & ~InteractiveFlag.rotate
              : InteractiveFlag.all &
                    ~InteractiveFlag.rotate &
                    ~InteractiveFlag.doubleTapZoom &
                    ~InteractiveFlag.doubleTapDragZoom,
          // Its node, for the page's keys, which step rather than glide.
          keyboardOptions: KeyboardOptions(
            enableArrowKeysPanning: false,
            performLeapTriggerDuration: null,
            focusNode: _mapKeys,
          ),
        ),
        onTap: (_, at) {
          final editing = _editing;
          if (editing == null) return _tap(null);
          editing.add(snapToGuides(editing.guides, at, _camera.camera));
        },
        onMapReady: () {
          _ready = true;
          _fitOnMake = false;
        },
        // A hand on the map takes over from a glide.
        onMapEvent: (event) {
          if (event.source != MapEventSource.mapController) _glide.stop();
          _aimSoon();
        },
      ),
      children: [
        if (widget.services.tiles)
          ...base.layers(
            client: widget.services.tileClient,
            reset: widget.services.tileClient?.reconnected,
            placeNames: MapBase.placeNamesOf(_repository!.settings),
          ),
        Builder(
          // A tap on a shape while drawing or measuring is a corner on it.
          builder: (context) => editing != null
              ? PolygonLayer<MapItem>(polygons: shapes(MapCamera.of(context)))
              : MouseRegion(
                  hitTestBehavior: HitTestBehavior.deferToChild,
                  cursor: SystemMouseCursors.click,
                  onHover: (event) => _hover(event.localPosition),
                  onExit: (_) => _hovered.value = null,
                  child: GestureDetector(
                    onTapUp: (details) {
                      _tapOn(
                        _tapping(_hits.value?.hitValues ?? []),
                        details.globalPosition,
                      );
                      // The pointer hasn't moved, but what a click chooses has.
                      if (_hovered.value case (:final at, item: _, next: _)) {
                        _hover(at);
                      }
                    },
                    child: PolygonLayer<MapItem>(
                      hitNotifier: _hits,
                      polygons: shapes(MapCamera.of(context)),
                    ),
                  ),
                ),
        ),
        // What a click would choose, under the chosen outline where they
        // share an edge. It takes no taps.
        if (editing == null)
          ValueListenableBuilder(
            valueListenable: _lit,
            builder: (context, lit, _) => switch (lit == chosen
                ? null
                : switch (lit) {
                    PropertyItem(:final id) => map.property(id)?.shape,
                    PaddockItem(:final id) => map.paddock(id)?.shape,
                    null => null,
                  }) {
              final shape? => IgnorePointer(
                child: PolygonLayer(
                  key: const ValueKey('lit'),
                  polygons: [
                    palette.lit(shape.corners, property: lit is PropertyItem),
                  ],
                ),
              ),
              null => const SizedBox.shrink(),
            },
          ),
        // The chosen outline again, over the shapes that share its edges: a
        // property's paddocks are drawn above it. It takes no taps, so a tap
        // still finds the shape beneath.
        if (draft == null)
          if (switch (chosen) {
                PropertyItem(:final id) => map.property(id)?.shape,
                PaddockItem(:final id) => map.paddock(id)?.shape,
                null => null,
              }
              case final shape?)
            PolylineLayer(
              polylines: [
                Polyline(
                  points: [...shape.corners, shape.corners.first],
                  color: palette.chosenLine,
                  strokeWidth: 4,
                  pattern: chosen is PropertyItem
                      ? StrokePattern.dashed(segments: const [12, 8])
                      : const StrokePattern.solid(),
                ),
              ],
            ),
        if (editing != null) ...[
          Positioned.fill(
            child: ListenableBuilder(
              listenable: editing,
              builder: (context, _) => Stack(
                children: draftLayers(
                  editing,
                  theme.colorScheme,
                  base,
                  closed: draft != null || _measureArea,
                  unit: _repository!.settings.areaUnit,
                ),
              ),
            ),
          ),
          ListenableBuilder(
            listenable: Listenable.merge([
              editing,
              _mapKeys,
              _keyboard,
              if (_sheeted) _sheet,
            ]),
            builder: (context, _) => _mapKeys.hasPrimaryFocus && _keyboard.value
                ? AimLayer(
                    draft: editing,
                    colors: theme.colorScheme,
                    base: base,
                    closed: draft != null || _measureArea,
                    inset: _sheetPixels,
                  )
                : const SizedBox.shrink(),
          ),
        ] else ...[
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
                        measure: _textSize,
                        onTap: (at) => _tapOn(property.item, at),
                        onHover: (at) => _hovered.value = at == null
                            ? null
                            : (item: property.item, next: null, at: at),
                      ),
                    ),
                  ),
            ],
          ),
          ListenableBuilder(
            listenable: Listenable.merge([
              _mapKeys,
              _keyboard,
              if (_sheeted) _sheet,
            ]),
            builder: (context, _) => _mapKeys.hasPrimaryFocus && _keyboard.value
                ? AimLayer(
                    colors: theme.colorScheme,
                    base: base,
                    inset: _sheetPixels,
                  )
                : const SizedBox.shrink(),
          ),
        ],
        if (_fix case final fix?) ..._here(fix),
        // In the map, so it goes where the camera takes what it points at.
        if (editing == null)
          ValueListenableBuilder(
            valueListenable: _hovered,
            builder: (context, hovered, _) {
              if (hovered == null) return const SizedBox.shrink();
              // What a click would choose, as lit: the property before the
              // paddock under the pointer.
              final item = hovered.next ?? hovered.item;
              final target = _pinTarget(
                item,
                map,
                MapCamera.of(context),
                palette,
                shading,
              );
              if (target == null) return const SizedBox.shrink();
              return _Pin(
                target: target,
                child: HoverCard(
                  map: map,
                  item: item,
                  hint: _aiming ? 'Press Space to choose' : null,
                ),
              );
            },
          ),
        // It paints over the map, so it must not take a tap meant for it.
        _clearOfSheet(
          IgnorePointer(
            child: Scalebar(
              alignment: AlignmentDirectional.bottomStart.resolve(
                Directionality.of(context),
              ),
              textStyle: palette.scaleStyle,
              lineColor: palette.scaleStyle.color!,
              padding: const EdgeInsets.all(12),
            ),
          ),
        ),
        if (draft == null && shading.legend.isNotEmpty)
          _clearOfSheet(
            Align(
              alignment: AlignmentDirectional.bottomStart,
              child: Padding(
                // Above the scale bar.
                padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 44),
                child: MapLegend(
                  title: shading.by.label(settings.areaUnit),
                  entries: shading.legend,
                  outline: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        if (widget.services.tiles)
          _clearOfSheet(
            base.attribution(
              placeNames: MapBase.placeNamesOf(_repository!.settings),
              // Only what is left of its time open: the map made anew
              // doesn't open it again.
              openFor:
                  MapCredit.opening -
                  DateTime.now().difference(_creditFrom ??= DateTime.now()),
            ),
          ),
      ],
    );

    if (editing == null) {
      // A mob dragged from the details is dropped on its new paddock here.
      return DragTarget<MobDrag>(
        onMove: (details) => _dragOver(details.data, details.offset),
        onLeave: (_) => _dragOver(null, null),
        onAcceptWithDetails: (details) => _drop(details.data, details.offset),
        builder: (context, _, _) =>
            KeyedSubtree(key: _dropKey, child: flutterMap),
      );
    }
    return Listener(
      // Back to the map's keys from a button that took them.
      onPointerDown: (_) => _mapKeys.requestFocus(),
      child: MouseRegion(cursor: SystemMouseCursors.precise, child: flutterMap),
    );
  }

  /// [text]'s size as [style] lays it out, kept for the next frame.
  Size _textSize(String text, TextStyle style) {
    if (_measured.length > 500) _measured.clear();
    return _measured.putIfAbsent((text, style), () {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      final size = painter.size;
      painter.dispose();
      return size;
    });
  }

  /// Where on the screen a pin about [item] points: at its label, a
  /// paddock's in its middle or a property's above its north edge, or,
  /// with that out of sight, at the middle of what can be seen of it.
  Rect? _pinTarget(
    MapItem item,
    FarmMap map,
    MapCamera camera,
    MapPalette palette,
    Shading shading,
  ) {
    final view = (Offset.zero & camera.size).deflate(8);
    final Boundary? shape;
    final Rect? label;
    switch (item) {
      case PaddockItem(:final id):
        final paddock = map.paddock(id);
        shape = paddock?.shape;
        if (paddock == null || shape == null) return null;
        final middle = camera.latLngToScreenOffset(
          const PolygonLabelPlacementCalculator.polylabel()(
            Polygon(points: shape.corners),
          ),
        );
        final text = _labelFor(paddock, camera, palette, shading);
        final size = text == null
            ? Size.zero
            : _textSize(text, palette.labelStyle);
        label = Rect.fromCenter(
          center: middle,
          width: size.width,
          height: size.height,
        );
      case PropertyItem(:final id):
        final property = map.property(id);
        final extent = property?.extent;
        if (property == null || extent == null) return null;
        shape = property.shape;
        final foot = camera.latLngToScreenOffset(
          LatLng(extent.north, extent.center.longitude),
        );
        // The label is a pill of one line, centred above its foot.
        final height =
            _textSize(
              property.name,
              Theme.of(context).textTheme.labelLarge!,
            ).height +
            12;
        label = Rect.fromLTRB(foot.dx, foot.dy - height, foot.dx, foot.dy);
    }
    if (view.contains(label.center) || shape == null) return label;
    final seen = _clipped([
      for (final corner in shape.corners) camera.latLngToScreenOffset(corner),
    ], view);
    if (seen.length < 3) return null;
    // Polylabel works in any plane, so the screen's will do, to a pixel:
    // its default, meant for degrees, took a second a frame.
    final middle = const PolygonLabelPlacementCalculator.polylabel(
      precision: 1,
    )(Polygon(points: [for (final p in seen) LatLng(p.dy, p.dx)]));
    return Rect.fromCenter(
      center: Offset(middle.longitude, middle.latitude),
      width: 0,
      height: 0,
    );
  }

  /// What of [ring] lies within [box], by Sutherland–Hodgman.
  static List<Offset> _clipped(List<Offset> ring, Rect box) {
    var out = ring;
    for (final (inside, cross)
        in <(bool Function(Offset), Offset Function(Offset, Offset))>[
          (
            (p) => p.dx >= box.left,
            (a, b) => _at(a, b, (box.left - a.dx) / (b.dx - a.dx)),
          ),
          (
            (p) => p.dx <= box.right,
            (a, b) => _at(a, b, (box.right - a.dx) / (b.dx - a.dx)),
          ),
          (
            (p) => p.dy >= box.top,
            (a, b) => _at(a, b, (box.top - a.dy) / (b.dy - a.dy)),
          ),
          (
            (p) => p.dy <= box.bottom,
            (a, b) => _at(a, b, (box.bottom - a.dy) / (b.dy - a.dy)),
          ),
        ]) {
      if (out.isEmpty) break;
      final input = out;
      out = [];
      for (var i = 0; i < input.length; i++) {
        final a = input[(i + input.length - 1) % input.length];
        final b = input[i];
        if (inside(b)) {
          if (!inside(a)) out.add(cross(a, b));
          out.add(b);
        } else if (inside(a)) {
          out.add(cross(a, b));
        }
      }
    }
    return out;
  }

  static Offset _at(Offset a, Offset b, double t) => a + (b - a) * t;

  /// What of [paddock]'s name and head fits inside it on the screen: both,
  /// its name alone, or nothing. The layer itself leaves out a label wider
  /// than the shape, but not one taller, and drops the whole of it.
  String? _labelFor(
    MappedPaddock paddock,
    MapCamera camera,
    MapPalette palette,
    Shading shading,
  ) {
    final extent = paddock.extent;
    if (extent == null) return null;
    final room =
        camera.projectAtZoom(extent.southEast) -
        camera.projectAtZoom(extent.northWest);
    final name = _textSize(paddock.name, palette.labelStyle);
    final headLine =
        '${figure(paddock.head)} ${shading.headWord?.call(paddock) ?? 'head'}';
    final head = _textSize(headLine, palette.labelStyle);

    bool fits(double width, double height) =>
        room.dx >= width + 16 && room.dy >= height + 8;
    if (fits(math.max(name.width, head.width), name.height + head.height)) {
      return '${paddock.name}\n$headLine';
    }
    if (fits(name.width, name.height)) return paddock.name;
    return null;
  }
}

/// A property's name and head, over the middle of its north edge.
class _PropertyLabel extends StatelessWidget {
  const _PropertyLabel({
    required this.property,
    required this.chosen,
    required this.measure,
    required this.onTap,
    required this.onHover,
  });

  final MappedProperty property;
  final bool chosen;
  final Size Function(String text, TextStyle style) measure;

  /// Where it was tapped, on the screen.
  final ValueChanged<Offset> onTap;

  /// Where the pointer is, in the map's own coordinates, or null once it has
  /// left.
  final ValueChanged<Offset?> onHover;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final camera = MapCamera.of(context);
    final style = theme.textTheme.labelLarge!.copyWith(
      color: chosen ? Colors.black : colors.onSurface,
    );
    final extent = property.extent!;
    final across =
        camera.projectAtZoom(extent.northEast).dx -
        camera.projectAtZoom(extent.northWest).dx;
    final full = '${property.name} · ${figure(property.head)} head';
    // Its name alone while the property is narrower than the whole label,
    // as it is when zoomed out among its neighbours.
    final text = across >= measure(full, style).width + 24
        ? full
        : property.name;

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
        onTapUp: (details) => onTap(details.globalPosition),
        child: Material(
          shape: const StadiumBorder(),
          elevation: 2,
          color: chosen ? chosenOverImagery : colors.surfaceContainer,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ),
      ),
    );
  }
}

/// Says the tile server can't be reached, and what that leaves showing.
class _OfflineNotice extends StatelessWidget {
  const _OfflineNotice({required this.keepsTiles});

  /// Whether tiles already seen are kept, as they are but in a browser.
  final bool keepsTiles;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      liveRegion: true,
      child: Material(
        shape: const StadiumBorder(),
        elevation: 2,
        color: colors.surfaceContainer,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(10, 6, 14, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off, size: 18, color: colors.onSurfaceVariant),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  keepsTiles
                      ? 'Offline: showing imagery already seen'
                      : 'Offline: imagery can’t load',
                  style: theme.textTheme.labelLarge,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A card pinned to [target], a label or a point on the screen: above it,
/// or below it where there is no room above, with a point reaching to it.
/// It takes no pointer, so the shape beneath keeps the hover.
class _Pin extends StatelessWidget {
  const _Pin({required this.target, required this.child});

  final Rect target;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colour = Theme.of(context).colorScheme.surfaceContainer;
    return Positioned.fill(
      child: IgnorePointer(
        child: CustomMultiChildLayout(
          delegate: _PinLayout(target),
          children: [
            // A square on its corner, half under the card, is the point.
            LayoutId(
              id: _PinLayout.point,
              child: Transform.rotate(
                angle: math.pi / 4,
                child: Material(
                  color: colour,
                  elevation: 4,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            LayoutId(
              id: _PinLayout.card,
              child: Material(
                key: const ValueKey('pin'),
                color: colour,
                elevation: 4,
                borderRadius: BorderRadius.circular(_PinLayout.corner),
                child: child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PinLayout extends MultiChildLayoutDelegate {
  _PinLayout(this.target);

  final Rect target;

  static const card = #card, point = #point;
  static const corner = 12.0;

  /// The point's side, and how far its tip reaches past the card.
  static const _side = 14.0;
  static const _reach = _side * math.sqrt2 / 2;
  static const _margin = 8.0;

  @override
  void performLayout(Size size) {
    final box = layoutChild(
      card,
      BoxConstraints.loose(
        Size(
          math.max(0, math.min(280, size.width - 2 * _margin)),
          math.max(0, size.height - 2 * _margin),
        ),
      ),
    );
    final roomAbove = target.top - _reach - _margin;
    final roomBelow = size.height - target.bottom - _reach - _margin;
    final above = box.height <= roomAbove || roomAbove >= roomBelow;
    double within(double value, double low, double high) =>
        value.clamp(low, math.max(low, high));
    final left = within(
      target.center.dx - box.width / 2,
      _margin,
      size.width - _margin - box.width,
    );
    final top = within(
      above ? target.top - _reach - box.height : target.bottom + _reach,
      _margin,
      size.height - _margin - box.height,
    );
    positionChild(card, Offset(left, top));

    layoutChild(point, BoxConstraints.tight(const Size.square(_side)));
    // Along the card's edge clear of its rounded corners.
    final x = within(
      target.center.dx,
      left + corner + _reach,
      left + box.width - corner - _reach,
    );
    final y = above ? top + box.height : top;
    positionChild(point, Offset(x - _side / 2, y - _side / 2));
  }

  @override
  bool shouldRelayout(_PinLayout old) => old.target != target;
}

class _MapControls extends StatelessWidget {
  const _MapControls({
    required this.layers,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onFitEverything,
    required this.onLocate,
    required this.located,
    required this.onMeasure,
    required this.measuring,
    required this.panel,
    required this.onPanel,
    required this.fullScreen,
    required this.onFullScreen,
    required this.actions,
  });

  final Widget layers;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback? onFitEverything;

  /// Null where the device can't be located.
  final VoidCallback? onLocate;
  final bool located;

  /// Null while drawing, which measures as it goes.
  final VoidCallback? onMeasure;
  final bool measuring;

  /// Whether the panel beside the map is shown, or null where there is
  /// none, as on a narrow window.
  final bool? panel;
  final VoidCallback onPanel;

  /// Null where the page can't have the whole screen.
  final bool? fullScreen;
  final VoidCallback onFullScreen;

  /// What adds to the farm, apart from what moves the view.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    Widget group(List<Widget> buttons) => Material(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      color: Theme.of(context).colorScheme.surfaceContainer,
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: buttons),
    );

    // What gives the map the screen, apart from what moves within it.
    final room = [
      if (panel case final shown?)
        IconButton(
          tooltip: shown ? 'Hide panel' : 'Show panel',
          isSelected: shown,
          icon: const Icon(Icons.view_sidebar_outlined),
          selectedIcon: const Icon(Icons.view_sidebar),
          onPressed: onPanel,
        ),
      if (fullScreen case final on?)
        IconButton(
          tooltip: on ? 'Exit full screen (Esc)' : 'Full screen',
          icon: Icon(on ? Icons.fullscreen_exit : Icons.fullscreen),
          onPressed: onFullScreen,
        ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (room.isNotEmpty) ...[group(room), const SizedBox(height: 12)],
        group([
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
          if (onLocate != null)
            IconButton(
              tooltip: 'My location',
              icon: Icon(
                located ? Icons.my_location : Icons.location_searching,
              ),
              onPressed: onLocate,
            ),
          layers,
          IconButton(
            tooltip: measuring ? 'Stop measuring' : 'Measure',
            isSelected: measuring,
            icon: const Icon(Icons.straighten),
            onPressed: onMeasure,
          ),
        ]),
        if (actions.isNotEmpty) ...[const SizedBox(height: 12), group(actions)],
      ],
    );
  }
}

/// What adds to the farm: a new property, a new paddock, or what a file
/// holds. A paddock goes in [paddockGoesIn], named, and comes first while
/// something is [chosen]. With no property yet, a property is all that can
/// be added, so the button draws one without a menu.
class _AddButton extends StatelessWidget {
  const _AddButton({
    required this.map,
    required this.chosen,
    required this.paddockGoesIn,
    required this.onNewProperty,
    required this.onNewPaddock,
    required this.onImport,
  });

  final FarmMap map;
  final bool chosen;
  final MappedProperty? paddockGoesIn;
  final VoidCallback onNewProperty;
  final VoidCallback onNewPaddock;

  /// Null where no file can be chosen.
  final VoidCallback? onImport;

  static const _icon = Icon(Icons.add_location_alt_outlined);

  @override
  Widget build(BuildContext context) {
    if (map.properties.isEmpty) {
      return IconButton(
        tooltip: 'New property',
        icon: _icon,
        onPressed: onNewProperty,
      );
    }

    Widget item(String label, IconData icon, VoidCallback? onPressed) =>
        MenuItemButton(
          leadingIcon: Icon(icon),
          onPressed: onPressed,
          child: ConstrainedBox(
            // A long name is cut short rather than the menu running wide.
            constraints: const BoxConstraints(maxWidth: 280),
            child: Text(label, overflow: TextOverflow.ellipsis),
          ),
        );

    final property = item(
      'New property',
      Icons.home_work_outlined,
      onNewProperty,
    );
    final paddock = item(
      switch (paddockGoesIn) {
        final property? => 'New paddock in ${property.name}',
        null => 'New paddock…',
      },
      Icons.grass,
      onNewPaddock,
    );

    return MenuAnchor(
      menuChildren: [
        ...chosen ? [paddock, property] : [property, paddock],
        if (onImport case final onImport?) ...[
          const Divider(height: 1),
          item('Import from file…', Icons.upload_file_outlined, onImport),
        ],
      ],
      builder: (context, menu, _) => IconButton(
        tooltip: 'Add',
        icon: _icon,
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

/// The panel beside the map on a wide window, which slides away to give the
/// map its width. Put away, nothing in it takes a tap, the focus or a
/// screen reader's attention.
class _SidePanel extends StatelessWidget {
  const _SidePanel({
    required this.shown,
    required this.still,
    required this.child,
  });

  final bool shown;
  final bool still;
  final Widget child;

  static const _width = _panelWidth + 1;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: still ? Duration.zero : const Duration(milliseconds: 250),
      curve: Curves.easeInOutCubic,
      width: shown ? _width : 0,
      child: ClipRect(
        child: OverflowBox(
          alignment: AlignmentDirectional.centerStart,
          minWidth: _width,
          maxWidth: _width,
          child: ExcludeFocus(
            excluding: !shown,
            child: ExcludeSemantics(
              excluding: !shown,
              child: IgnorePointer(
                ignoring: !shown,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const VerticalDivider(width: 1, thickness: 1),
                    SizedBox(width: _panelWidth, child: child),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The top of the sheet, which drags it between [stops], from its heading
/// alone to the map's whole height, and steps it on a tap. From the keys,
/// Enter or Space steps it as a tap does, and the arrows a stop up or down.
class _Grabber extends StatefulWidget {
  const _Grabber({required this.sheet, required this.stops});

  final DraggableScrollableController sheet;
  final List<double> stops;

  @override
  State<_Grabber> createState() => _GrabberState();
}

class _GrabberState extends State<_Grabber> {
  bool _ringed = false;

  DraggableScrollableController get _sheet => widget.sheet;
  List<double> get _stops => widget.stops;

  void _go(double to) => _sheet.animateTo(
    to,
    duration: const Duration(milliseconds: 200),
    curve: Curves.easeOut,
  );

  double? get _up => _stops.where((s) => s > _sheet.size + 0.01).firstOrNull;

  double? get _down => _stops.where((s) => s < _sheet.size - 0.01).lastOrNull;

  void _settle(double velocity) {
    final size = _sheet.size;
    _go(switch (velocity) {
      < -300 => _up ?? _stops.last,
      > 300 => _down ?? _stops.first,
      _ => _stops.reduce(
        (a, b) => (a - size).abs() <= (b - size).abs() ? a : b,
      ),
    });
  }

  /// The next stop up, or back to the heading from the top.
  void _step() => _go(_up ?? _stops.first);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FocusableActionDetector(
      onShowFocusHighlight: (on) => setState(() => _ringed = on),
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.arrowUp): _StepIntent(up: true),
        SingleActivator(LogicalKeyboardKey.arrowDown): _StepIntent(up: false),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => _step(),
        ),
        _StepIntent: CallbackAction<_StepIntent>(
          onInvoke: (intent) {
            if ((intent.up ? _up : _down) case final to?) _go(to);
            return null;
          },
        ),
      },
      child: Semantics(
        button: true,
        label: 'Resize details',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _step,
          onVerticalDragUpdate: (drag) => _sheet.jumpTo(
            (_sheet.size - drag.delta.dy / _sheet.sizeToPixels(1)).clamp(
              _stops.first,
              _stops.last,
            ),
          ),
          onVerticalDragEnd: (drag) =>
              _settle(drag.velocity.pixelsPerSecond.dy),
          child: SizedBox(
            height: 24,
            child: Center(
              child: DecoratedBox(
                key: const ValueKey('grabber'),
                decoration: BoxDecoration(
                  border: _ringed
                      ? Border.all(color: colors.primary, width: 2)
                      : null,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Container(
                    width: 32,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.onSurfaceVariant.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepIntent extends Intent {
  const _StepIntent({required this.up});

  final bool up;
}

/// What the map shows: its base, the names over it, and what colours the
/// paddocks.
class _LayersButton extends StatelessWidget {
  const _LayersButton({
    required this.base,
    required this.onBase,
    required this.placeNames,
    required this.onPlaceNames,
    required this.colourBy,
    required this.onColourBy,
    required this.unit,
  });

  final MapBase base;
  final ValueChanged<MapBase> onBase;
  final bool placeNames;
  final ValueChanged<bool> onPlaceNames;
  final ColourBy colourBy;
  final ValueChanged<ColourBy> onColourBy;
  final AreaUnit unit;

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      menuChildren: [
        for (final option in MapBase.values)
          RadioMenuButton<MapBase>(
            value: option,
            groupValue: base,
            onChanged: (chosen) => onBase(chosen!),
            trailingIcon: Icon(option.icon),
            child: Text(option.label),
          ),
        const Divider(height: 1),
        CheckboxMenuButton(
          value: placeNames,
          // Streets carry their own.
          onChanged: base.labelsUrl == null
              ? null
              : (on) => onPlaceNames(on ?? false),
          child: const Text('Place names'),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 4),
          child: Text(
            'Colour paddocks by',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        for (final option in ColourBy.values)
          RadioMenuButton<ColourBy>(
            value: option,
            groupValue: colourBy,
            onChanged: (chosen) => onColourBy(chosen!),
            child: Text(option.label(unit)),
          ),
      ],
      builder: (context, menu, _) => IconButton(
        tooltip: 'Layers',
        icon: const Icon(Icons.layers_outlined),
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

/// Which property a new paddock is drawn in, from all of them.
class _WhichPropertyDialog extends StatefulWidget {
  const _WhichPropertyDialog({required this.map});

  final FarmMap map;

  @override
  State<_WhichPropertyDialog> createState() => _WhichPropertyDialogState();
}

class _WhichPropertyDialogState extends State<_WhichPropertyDialog> {
  String? _propertyId;

  @override
  Widget build(BuildContext context) {
    return FormDialog(
      title: 'New paddock',
      actionLabel: 'Draw',
      onAction: () => Navigator.of(context).pop(_propertyId),
      blocker: _propertyId == null ? 'Choose its property' : null,
      children: [
        SearchPicker<String>(
          label: 'Property',
          emptyHint: 'No properties yet',
          value: _propertyId,
          onChanged: (id) => setState(() => _propertyId = id),
          entries: [
            for (final property in widget.map.properties)
              SearchEntry(
                property.id,
                property.name,
                icon: const Icon(Icons.home_work_outlined),
                alsoFoundBy: property.row.pic,
              ),
          ],
        ),
      ],
    );
  }
}
