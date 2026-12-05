import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:latlong2/latlong.dart';
import 'package:xml/xml.dart';

import '../../data/boundary.dart';

/// A shape read from a file, under the name the file gives it.
@immutable
class ImportedShape {
  const ImportedShape(this.name, this.boundary);

  final String name;
  final Boundary boundary;
}

/// What a file holds: its shapes, and how many it had that are not one,
/// which crossed themselves or had too few corners.
@immutable
class ImportedFile {
  const ImportedFile(this.shapes, {this.leftOut = 0});

  final List<ImportedShape> shapes;
  final int leftOut;
}

/// Why a file could not be read at all.
class ImportFailed implements Exception {
  const ImportFailed(this.reason);

  final String reason;
}

/// Reads [bytes] as GeoJSON, KML or KMZ, told apart by what they hold, since
/// a phone's picker often can't filter by those extensions. Each polygon's
/// outer ring is a shape, its holes dropped; a multipolygon's parts are a
/// shape each.
ImportedFile readBoundaries(Uint8List bytes) {
  if (bytes.length > 1 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
    return _kml(_unzipKml(bytes));
  }
  final String text;
  try {
    text = utf8.decode(bytes).replaceFirst('﻿', '').trimLeft();
  } on FormatException {
    throw const ImportFailed(_notReadable);
  }
  if (text.startsWith('{')) return _geoJson(text);
  if (text.startsWith('<')) return _kml(text);
  throw const ImportFailed(_notReadable);
}

const _notReadable = 'This isn’t a GeoJSON, KML or KMZ file.';
const _outOfRange =
    'Its coordinates aren’t longitude and latitude in degrees (WGS 84).';

String _unzipKml(Uint8List bytes) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } on Object {
    throw const ImportFailed(_notReadable);
  }
  final kml = archive.files
      .where((f) => f.isFile && f.name.toLowerCase().endsWith('.kml'))
      .toList();
  if (kml.isEmpty) throw const ImportFailed(_notReadable);
  // Google Earth names the main one doc.kml; anything else is an extra.
  final main = kml.firstWhere(
    (f) => f.name.toLowerCase() == 'doc.kml',
    orElse: () => kml.first,
  );
  return utf8.decode(main.content, allowMalformed: true);
}

/// Collects shapes, numbering the unnamed and the parts of one.
class _Shapes {
  final shapes = <ImportedShape>[];
  var leftOut = 0;

  void add(String? name, List<List<LatLng>> rings) {
    final base = (name == null || name.trim().isEmpty)
        ? 'Shape ${shapes.length + leftOut + 1}'
        : name.trim();
    for (final (i, ring) in rings.indexed) {
      if (Boundary.faultIn(ring) != null) {
        leftOut++;
        continue;
      }
      final named = rings.length == 1 ? base : '$base, part ${i + 1}';
      shapes.add(ImportedShape(named, Boundary(ring)));
    }
  }

  ImportedFile get file => ImportedFile(shapes, leftOut: leftOut);
}

LatLng _corner(double longitude, double latitude) =>
    latLngOrNull(latitude, longitude) ??
    (throw const ImportFailed(_outOfRange));

ImportedFile _geoJson(String text) {
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    throw const ImportFailed(_notReadable);
  }
  final found = _Shapes();

  List<LatLng> ring(Object? positions) => [
    if (positions is List)
      for (final position in positions)
        if (position case [final num lng, final num lat, ...])
          _corner(lng.toDouble(), lat.toDouble()),
  ];

  // Only the first ring of each polygon: the rest are its holes.
  List<List<LatLng>> outerRings(Object? geometry) => switch (geometry) {
    {'type': 'Polygon', 'coordinates': [final outer, ...]} => [ring(outer)],
    {'type': 'MultiPolygon', 'coordinates': final List<Object?> polygons} => [
      for (final polygon in polygons)
        if (polygon case [final outer, ...]) ring(outer),
    ],
    {'type': 'GeometryCollection', 'geometries': final List<Object?> parts} => [
      for (final part in parts) ...outerRings(part),
    ],
    _ => const [],
  };

  String? nameOf(Object? properties) => switch (properties) {
    {'name': final String name} ||
    {'Name': final String name} ||
    {'NAME': final String name} => name,
    _ => null,
  };

  void read(Object? object) {
    switch (object) {
      case {'type': 'FeatureCollection', 'features': final List<Object?> all}:
        all.forEach(read);
      case {'type': 'Feature', 'geometry': final geometry}:
        final rings = outerRings(geometry);
        if (rings.isNotEmpty) found.add(nameOf(object['properties']), rings);
      case {'type': _}:
        final rings = outerRings(object);
        if (rings.isNotEmpty) found.add(null, rings);
      default:
        throw const ImportFailed(_notReadable);
    }
  }

  read(json);
  return found.file;
}

ImportedFile _kml(String text) {
  final XmlDocument document;
  try {
    document = XmlDocument.parse(text);
  } on XmlException {
    throw const ImportFailed(_notReadable);
  }
  if (document.rootElement.localName != 'kml') {
    throw const ImportFailed(_notReadable);
  }
  final found = _Shapes();

  // "lon,lat[,alt]" separated by any whitespace.
  List<LatLng> ring(XmlElement coordinates) => [
    for (final tuple in coordinates.innerText.trim().split(RegExp(r'\s+')))
      if (tuple.split(',') case [final lng, final lat, ...])
        _corner(
          double.tryParse(lng) ?? (throw const ImportFailed(_notReadable)),
          double.tryParse(lat) ?? (throw const ImportFailed(_notReadable)),
        ),
  ];

  for (final placemark in document.findAllElements(
    'Placemark',
    namespaceUri: '*',
  )) {
    final name = placemark
        .findElements('name', namespaceUri: '*')
        .firstOrNull
        ?.innerText;
    final rings = [
      for (final polygon in placemark.findAllElements(
        'Polygon',
        namespaceUri: '*',
      ))
        for (final outer in polygon.findElements(
          'outerBoundaryIs',
          namespaceUri: '*',
        ))
          for (final coordinates in outer.findAllElements(
            'coordinates',
            namespaceUri: '*',
          ))
            ring(coordinates),
    ];
    if (rings.isNotEmpty) found.add(name, rings);
  }
  return found.file;
}
