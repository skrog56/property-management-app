import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../data/boundary.dart';
import '../../data/boundary_fit.dart';

/// What lies where it shouldn't as a [BoundaryDraft] stands.
class Strays {
  const Strays({
    this.outside = const [],
    this.held = const [],
    this.heldOut = const [],
    this.overlapped = const [],
    this.overlaps = const [],
  });

  /// Its parts outside the property it must lie within.
  final List<List<LatLng>> outside;

  /// Which of the paddocks it must take in are partly outside it, and those
  /// parts.
  final List<int> held;
  final List<List<LatLng>> heldOut;

  /// Which of its neighbours it overlaps, and where.
  final List<int> overlapped;
  final List<List<LatLng>> overlaps;

  List<List<LatLng>> get parts => [...outside, ...heldOut, ...overlaps];

  bool get isEmpty => parts.isEmpty;
}

/// A boundary being drawn: its corners in order, the one chosen, and every
/// earlier state to undo back to.
class BoundaryDraft extends ChangeNotifier {
  BoundaryDraft(
    Iterable<LatLng> corners, {
    this.within,
    this.holds = const [],
    this.neighbours = const [],
    this.nearby = const [],
  }) : _initial = List.unmodifiable(corners),
       _corners = [...corners];

  /// The property's boundary, which a paddock being drawn must lie within.
  final Boundary? within;

  /// Its paddocks' boundaries, which a property being drawn must take in.
  final List<Boundary> holds;

  /// What it shares fences with and must not overlap: the other paddocks
  /// of a paddock's property, or the other properties of a new property.
  final List<Boundary> neighbours;

  /// Anything else drawn, which it only snaps to.
  final List<Boundary> nearby;

  /// What corners snap to, in the order they are tried.
  List<List<LatLng>> get guides => [
    ?within?.corners,
    for (final h in holds) h.corners,
    for (final n in neighbours) n.corners,
    for (final n in nearby) n.corners,
  ];

  final List<LatLng> _initial;
  List<LatLng> _corners;
  int? _selected;
  final _history = <(List<LatLng>, int?)>[];

  List<LatLng> get corners => List.unmodifiable(_corners);

  /// The chosen corner, which a new one follows and *Delete corner* removes.
  int? get selected => _selected;

  bool get canUndo => _history.isNotEmpty;

  /// Whether it differs from the boundary it started as.
  bool get changed => !listEquals(_corners, _initial);

  RingFault? get fault => Boundary.faultIn(_corners);

  double get hectares => Boundary.areaOf(_corners) / 10000;

  /// Metres of fence around it, once it has three corners.
  double get perimeter =>
      _corners.length < 3 ? 0 : Boundary.perimeterOf(_corners);

  /// What saving would store, or null while [fault] stops it.
  Boundary? get boundary => fault == null ? Boundary(_corners) : null;

  /// What lies where it shouldn't: the parts of it outside [within], of
  /// [holds] outside it, and of it over [neighbours]. Nothing while it
  /// can't be a boundary yet.
  Strays get strays => _strays ??= _findStrays();
  Strays? _strays;

  Strays _findStrays() {
    final drawn = boundary;
    if (drawn == null) return const Strays();
    final held = <int>[], heldOut = <List<LatLng>>[];
    for (final (i, paddock) in holds.indexed) {
      final out = paddock.partsOutside(drawn);
      if (out.isEmpty) continue;
      heldOut.addAll(out);
      held.add(i);
    }
    final overlapped = <int>[], overlaps = <List<LatLng>>[];
    for (final (i, neighbour) in neighbours.indexed) {
      final over = drawn.partsInside(neighbour);
      if (over.isEmpty) continue;
      overlaps.addAll(over);
      overlapped.add(i);
    }
    return Strays(
      outside: [
        if (within case final property?) ...drawn.partsOutside(property),
      ],
      held: held,
      heldOut: heldOut,
      overlapped: overlapped,
      overlaps: overlaps,
    );
  }

  @override
  void notifyListeners() {
    _strays = null;
    super.notifyListeners();
  }

  void _remember() => _history.add((List.of(_corners), _selected));

  /// Adds a corner after the chosen one, or at the end, and chooses it.
  void add(LatLng at) {
    _remember();
    final index = _selected == null ? _corners.length : _selected! + 1;
    _corners.insert(index, at);
    _selected = index;
    notifyListeners();
  }

  /// Adds a corner between [index] and the one after it, and chooses it.
  void insertAfter(int index, LatLng at) {
    _remember();
    _corners.insert(index + 1, at);
    _selected = index + 1;
    notifyListeners();
  }

  void select(int? index) {
    if (index == _selected) return;
    _selected = index;
    notifyListeners();
  }

  /// Marks the start of a drag, which [undo] takes back whole.
  void startMove(int index) {
    _remember();
    _selected = index;
    notifyListeners();
  }

  void move(int index, LatLng to) {
    _corners[index] = to;
    notifyListeners();
  }

  void removeSelected() {
    final index = _selected;
    if (index == null) return;
    _remember();
    _corners.removeAt(index);
    _selected = _corners.isEmpty
        ? null
        : (index - 1).clamp(0, _corners.length - 1);
    notifyListeners();
  }

  void clear() {
    if (_corners.isEmpty) return;
    _remember();
    _corners = [];
    _selected = null;
    notifyListeners();
  }

  void undo() {
    if (_history.isEmpty) return;
    final (corners, selected) = _history.removeLast();
    _corners = corners;
    _selected = selected;
    notifyListeners();
  }
}
