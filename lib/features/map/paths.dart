const mapPath = '/map';

/// The map with a property or a paddock chosen, or nothing, and [draw] to draw
/// the chosen one's boundary.
String mapLocation({String? propertyId, String? paddockId, bool draw = false}) {
  assert(propertyId == null || paddockId == null);
  assert(!draw || propertyId != null || paddockId != null);
  final query = {
    'property': ?propertyId,
    'paddock': ?paddockId,
    if (draw) 'draw': '1',
  };
  return query.isEmpty
      ? mapPath
      : Uri(path: mapPath, queryParameters: query).toString();
}
