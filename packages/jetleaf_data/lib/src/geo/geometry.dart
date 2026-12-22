// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

/// Spatial value objects used by geometry columns and geo query operators.
///
/// GeoJSON is the interchange format: SQL dialects render it through their
/// spatial functions, and the MongoDB dialect embeds it directly. Coordinates
/// are `[longitude, latitude]` in WGS 84 (SRID 4326).
///
/// ### See Also
/// - `PartOperator.near`
/// - `PartOperator.within`
/// - `GeoSpatialIndexed`
library;

import 'dart:convert';

import 'package:jetleaf_core/lang.dart';

import '../exception/mapping_exception.dart';
/// Base type for stored geometries.
///
/// A geometry knows its GeoJSON representation (a `Map` ready for a document
/// store) and its Well-Known Text representation (for SQL spatial functions).
abstract class Geometry {
  /// Creates a geometry.
  const Geometry();

  /// Returns the GeoJSON object for this geometry.
  Map<String, Object?> toGeoJson();

  /// Returns [toGeoJson] encoded as a JSON string.
  String toGeoJsonString() => jsonEncode(toGeoJson());

  /// Returns the Well-Known Text representation.
  String toWkt();

  /// Returns the GeoJSON `type` name (`Point`, `Polygon`, ...).
  String getType() => toGeoJson()['type']! as String;
}

/// A WGS 84 point.
final class GeoPoint extends Geometry with EqualsAndHashCode {
  /// Longitude (x) in degrees.
  final double longitude;

  /// Latitude (y) in degrees.
  final double latitude;

  /// Creates a point from [longitude] and [latitude].
  const GeoPoint(this.longitude, this.latitude);

  /// Creates a point from a GeoJSON `Point` object.
  ///
  /// ### Throws
  /// [EntityMappingException] when the object is not a `Point` with two
  /// coordinates.
  factory GeoPoint.fromGeoJson(Map<String, Object?> json) {
    if (json['type'] != 'Point' || json['coordinates'] is! List) {
      throw EntityMappingException('Expected a GeoJSON Point');
    }
    final coordinates = (json['coordinates']! as List).cast<num>();
    if (coordinates.length < 2) {
      throw EntityMappingException('A Point needs two coordinates');
    }
    return GeoPoint(coordinates[0].toDouble(), coordinates[1].toDouble());
  }

  @override
  Map<String, Object?> toGeoJson() => {
    'type': 'Point',
    'coordinates': [longitude, latitude],
  };

  @override
  String toWkt() => 'POINT($longitude $latitude)';

  @override
  List<Object?> equalizedProperties() => [longitude, latitude];
}

/// A polygon described by its exterior ring.
///
/// The ring is closed automatically when the last point differs from the first.
final class GeoPolygon extends Geometry with EqualsAndHashCode {
  /// Exterior ring, in order.
  final List<GeoPoint> points;

  /// Creates a polygon from an exterior [points] ring.
  GeoPolygon(List<GeoPoint> points) : points = List.unmodifiable(_close(points));

  /// Creates a polygon from a GeoJSON `Polygon` object.
  ///
  /// Only the exterior ring is read.
  factory GeoPolygon.fromGeoJson(Map<String, Object?> json) {
    if (json['type'] != 'Polygon' || json['coordinates'] is! List) {
      throw EntityMappingException('Expected a GeoJSON Polygon');
    }
    final rings = json['coordinates']! as List;
    if (rings.isEmpty || rings.first is! List) {
      throw EntityMappingException('A Polygon needs an exterior ring');
    }
    return GeoPolygon([
      for (final pair in rings.first as List)
        if (pair is List && pair.length >= 2)
          GeoPoint((pair[0] as num).toDouble(), (pair[1] as num).toDouble()),
    ]);
  }

  static List<GeoPoint> _close(List<GeoPoint> ring) {
    if (ring.isEmpty) return ring;
    return ring.first == ring.last ? ring : [...ring, ring.first];
  }

  @override
  Map<String, Object?> toGeoJson() => {
    'type': 'Polygon',
    'coordinates': [
      [
        for (final point in points) [point.longitude, point.latitude],
      ],
    ],
  };

  @override
  String toWkt() =>
      'POLYGON((${points.map((point) => '${point.longitude} ${point.latitude}').join(', ')}))';

  @override
  List<Object?> equalizedProperties() => [points];
}

/// A circular search area: a center and a radius in meters.
///
/// It is the argument of a `Near` derived query. MongoDB consumes it as
/// `$near` with `$maxDistance`, SQL dialects as a distance predicate.
final class GeoCircle with EqualsAndHashCode {
  /// Circle center.
  final GeoPoint center;

  /// Radius in meters.
  final double radiusMeters;

  /// Creates a circle.
  const GeoCircle(this.center, this.radiusMeters);

  @override
  List<Object?> equalizedProperties() => [center, radiusMeters];
}

/// A rectangular search area aligned with latitude/longitude.
final class GeoBox with EqualsAndHashCode {
  /// South-west corner.
  final GeoPoint southWest;

  /// North-east corner.
  final GeoPoint northEast;

  /// Creates a box.
  const GeoBox(this.southWest, this.northEast);

  /// Returns the GeoJSON polygon of this box.
  Map<String, Object?> toGeoJson() => GeoPolygon([
    southWest,
    GeoPoint(northEast.longitude, southWest.latitude),
    northEast,
    GeoPoint(southWest.longitude, northEast.latitude),
  ]).toGeoJson();

  @override
  List<Object?> equalizedProperties() => [southWest, northEast];
}

/// Decodes a stored GeoJSON value into the requested geometry [targetType].
///
/// [value] may be a JSON string or an already-decoded map.
///
/// ### Throws
/// [FormatException] for invalid JSON, a non-object document, or an
/// unsupported [targetType].
Geometry geometryFromJson(Object? value, Type targetType) {
  final Object? decoded;
  try {
    decoded = value is String ? jsonDecode(value) : value;
  } on FormatException catch (error) {
    throw EntityMappingException('Invalid GeoJSON: $error');
  }
  if (decoded is! Map) {
    throw EntityMappingException('Expected a GeoJSON object, got ${decoded.runtimeType}');
  }
  final json = decoded.cast<String, Object?>();

  if (targetType == GeoPoint) return GeoPoint.fromGeoJson(json);
  if (targetType == GeoPolygon) return GeoPolygon.fromGeoJson(json);
  throw EntityMappingException('Unsupported geometry type $targetType');
}
