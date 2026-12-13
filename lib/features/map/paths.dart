const mapPath = '/map';

/// What is drawn on the map: the chosen one's boundary, or a new paddock in
/// the chosen property.
enum MapDraw { boundary, newPaddock }

/// The map with a property or a paddock chosen, or nothing, and [draw] to draw
/// the chosen one's boundary, or [newPaddock] a new paddock in the chosen
/// property.
String mapLocation({
  String? propertyId,
  String? paddockId,
  bool draw = false,
  bool newPaddock = false,
}) {
  assert(propertyId == null || paddockId == null);
  assert(!draw || propertyId != null || paddockId != null);
  assert(!newPaddock || (propertyId != null && !draw));
  final query = {
    'property': ?propertyId,
    'paddock': ?paddockId,
    if (draw) 'draw': '1',
    if (newPaddock) 'draw': 'new',
  };
  return query.isEmpty
      ? mapPath
      : Uri(path: mapPath, queryParameters: query).toString();
}

/// What `draw=` in the map's URL asks for.
MapDraw? mapDrawOf(String? query) => switch (query) {
  '1' => MapDraw.boundary,
  'new' => MapDraw.newPaddock,
  _ => null,
};
