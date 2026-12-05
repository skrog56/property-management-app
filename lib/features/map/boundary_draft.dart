import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../data/boundary.dart';

/// A boundary being drawn: its corners in order, the one chosen, and every
/// earlier state to undo back to.
class BoundaryDraft extends ChangeNotifier {
  BoundaryDraft([Iterable<LatLng> corners = const []])
    : _initial = List.unmodifiable(corners),
      _corners = [...corners];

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

  /// What saving would store, or null while [fault] stops it.
  Boundary? get boundary => fault == null ? Boundary(_corners) : null;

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
