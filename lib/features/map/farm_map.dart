import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_map/flutter_map.dart' show LatLngBounds;
import 'package:latlong2/latlong.dart';

import '../../data/app_database.dart';
import '../../data/boundary.dart';
import '../../data/livestock_repository.dart';

/// A property or a paddock, as the map's shapes and the URL name them.
@immutable
sealed class MapItem {
  const MapItem(this.id);

  final String id;
}

final class PropertyItem extends MapItem {
  const PropertyItem(super.id);

  @override
  bool operator ==(Object other) => other is PropertyItem && other.id == id;

  @override
  int get hashCode => Object.hash(PropertyItem, id);
}

final class PaddockItem extends MapItem {
  const PaddockItem(super.id);

  @override
  bool operator ==(Object other) => other is PaddockItem && other.id == id;

  @override
  int get hashCode => Object.hash(PaddockItem, id);
}

/// Every property and paddock with its shape, if drawn, and its head counts.
class FarmMap {
  FarmMap(Iterable<PropertyStock> stock)
    : properties = [for (final s in stock) MappedProperty._(s)];

  final List<MappedProperty> properties;

  late final _propertiesById = {for (final p in properties) p.id: p};

  late final _paddocksById = {
    for (final p in properties)
      for (final k in p.paddocks) k.id: k,
  };

  MappedProperty? property(String? id) => _propertiesById[id];

  MappedPaddock? paddock(String? id) => _paddocksById[id];

  Iterable<MappedPaddock> get paddocks => _paddocksById.values;

  /// Around everything drawn, or null while nothing is.
  LatLngBounds? get extent => _around([
    for (final p in properties) ?p.shape,
    for (final k in paddocks) ?k.shape,
  ]);
}

class MappedProperty {
  MappedProperty._(this.stock) : shape = stock.property.shape {
    paddocks = [
      for (final summary in stock.paddocks) MappedPaddock._(summary, this),
    ];
  }

  final PropertyStock stock;
  final Boundary? shape;
  late final List<MappedPaddock> paddocks;

  Property get row => stock.property;
  String get id => row.id;
  String get name => row.name;
  int get head => stock.head;
  MapItem get item => PropertyItem(id);

  /// Around its boundary, or its drawn paddocks without one.
  LatLngBounds? get extent => shape == null
      ? _around([for (final k in paddocks) ?k.shape])
      : _around([shape!]);
}

class MappedPaddock {
  MappedPaddock._(this.summary, this.property) : shape = summary.paddock.shape;

  final PaddockSummary summary;
  final MappedProperty property;
  final Boundary? shape;

  Paddock get row => summary.paddock;
  String get id => row.id;
  String get name => row.name;
  int get head => summary.head;
  MapItem get item => PaddockItem(id);

  LatLngBounds? get extent => shape == null ? null : _around([shape!]);
}

LatLngBounds? _around(List<Boundary> shapes) {
  final corners = <LatLng>[for (final s in shapes) ...s.corners];
  return corners.isEmpty ? null : LatLngBounds.fromPoints(corners);
}
