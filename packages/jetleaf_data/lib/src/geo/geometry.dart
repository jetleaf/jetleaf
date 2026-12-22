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
/// {@template jetleaf_data_geometry_geometry}
/// Base type for stored geometries.
///
/// A geometry knows its GeoJSON representation (a `Map` ready for a document
/// store) and its Well-Known Text representation (for SQL spatial functions).
/// It is the common contract of [GeoPoint] and [GeoPolygon], and the return
/// type of [geometryFromJson].
///
/// ### Contract and invariants
/// - [toGeoJson] returns a map with a `type` key naming the GeoJSON geometry
///   and a `coordinates` key shaped for that type.
/// - [toWkt] returns the same shape as Well-Known Text, with
///   `longitude latitude` coordinate pairs.
/// - Coordinates are `[longitude, latitude]` in WGS 84 (SRID 4326).
///
/// ### See Also
/// - [GeoPoint]
/// - [GeoPolygon]
/// - [geometryFromJson]
/// {@endtemplate}
abstract class Geometry {
  /// {@macro jetleaf_data_geometry_geometry}
  const Geometry();

  /// {@template jetleaf_data_geometry_geometry_to_geo_json}
  /// Returns the GeoJSON object for this geometry.
  ///
  /// The map is ready to embed in a document store or to serialize with
  /// [toGeoJsonString]. Implementations set `type` to their GeoJSON name and
  /// `coordinates` to the matching coordinate shape.
  ///
  /// ### Returns
  /// A new map describing this geometry; callers may mutate it.
  ///
  /// ### See Also
  /// - [toWkt]
  /// - [getType]
  /// {@endtemplate}
  Map<String, Object?> toGeoJson();

  /// {@template jetleaf_data_geometry_geometry_to_geo_json_string}
  /// Returns [toGeoJson] encoded as a JSON string.
  ///
  /// This is the form stored in text columns and sent over the wire. Encoding
  /// is delegated to `jsonEncode`, so the result is compact and contains no
  /// insignificant whitespace.
  ///
  /// ### Returns
  /// The JSON text of [toGeoJson].
  ///
  /// ### See Also
  /// - [geometryFromJson]
  /// {@endtemplate}
  String toGeoJsonString() => jsonEncode(toGeoJson());

  /// {@template jetleaf_data_geometry_geometry_to_wkt}
  /// Returns the Well-Known Text representation.
  ///
  /// SQL dialects use WKT when they hand a geometry to a spatial function such
  /// as `ST_GeomFromText`. Coordinates are written as `longitude latitude`,
  /// separated by spaces.
  ///
  /// ### Returns
  /// The WKT text of this geometry, for example `POINT(1.0 2.0)`.
  ///
  /// ### See Also
  /// - [toGeoJson]
  /// {@endtemplate}
  String toWkt();

  /// {@template jetleaf_data_geometry_geometry_get_type}
  /// Returns the GeoJSON `type` name (`Point`, `Polygon`, ...).
  ///
  /// It reads the `type` entry of [toGeoJson] instead of storing a separate
  /// name, so it always agrees with the serialized form. The entry is cast to
  /// [String] without a null check, so an implementation whose map lacks a
  /// `type` key fails with a [TypeError].
  ///
  /// ### Returns
  /// The GeoJSON type name.
  /// {@endtemplate}
  String getType() => toGeoJson()['type']! as String;
}

/// {@template jetleaf_data_geometry_geo_point}
/// A WGS 84 point.
///
/// It stores a longitude and a latitude in degrees. It is the element type of
/// [GeoPolygon] rings and the center of [GeoCircle]. Equality and hashCode are
/// derived from both coordinates through `EqualsAndHashCode`.
///
/// ### Contract and invariants
/// - Coordinates are decimal degrees in WGS 84 (SRID 4326).
/// - Longitude comes first in GeoJSON and WKT output.
///
/// ### See Also
/// - [GeoPolygon]
/// - [GeoCircle]
/// {@endtemplate}
final class GeoPoint extends Geometry with EqualsAndHashCode {
  /// {@template jetleaf_data_geometry_geo_point_longitude}
  /// Longitude (x) in degrees.
  ///
  /// Ranges from -180 to 180 in WGS 84. It is the first coordinate written by
  /// [toGeoJson] and [toWkt].
  /// {@endtemplate}
  final double longitude;

  /// {@template jetleaf_data_geometry_geo_point_latitude}
  /// Latitude (y) in degrees.
  ///
  /// Ranges from -90 to 90 in WGS 84. It is the second coordinate written by
  /// [toGeoJson] and [toWkt].
  /// {@endtemplate}
  final double latitude;

  /// {@template jetleaf_data_geometry_geo_point_constructor}
  /// Creates a point from [longitude] and [latitude].
  ///
  /// The arguments are stored as given; no range validation is performed, so
  /// out-of-range coordinates are accepted and only fail later in the
  /// database.
  ///
  /// ### Parameters
  /// - [longitude]: x in degrees.
  /// - [latitude]: y in degrees.
  /// {@endtemplate}
  const GeoPoint(this.longitude, this.latitude);

  /// {@template jetleaf_data_geometry_geo_point_from_geo_json}
  /// Creates a point from a GeoJSON `Point` object.
  ///
  /// The object must have `type` equal to `Point` and a list `coordinates`
  /// with at least two numbers. Extra coordinate values beyond the first two
  /// are ignored.
  ///
  /// ### Parameters
  /// - [json]: a decoded GeoJSON object.
  ///
  /// ### Returns
  /// A [GeoPoint] built from the first two coordinates.
  ///
  /// ### Throws
  /// - [EntityMappingException] when the object is not a `Point` with two
  ///   coordinates.
  /// - A cast error when a coordinate entry is not a number.
  /// {@endtemplate}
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

/// {@template jetleaf_data_geometry_geo_polygon}
/// A polygon described by its exterior ring.
///
/// The ring is closed automatically when the last point differs from the first.
/// Only the exterior ring is represented; interior rings (holes) are not
/// supported. Equality is based on the closed point list.
///
/// ### Contract and invariants
/// - [points] is unmodifiable.
/// - A non-empty [points] ring is closed: its first and last points are equal.
///
/// ### See Also
/// - [GeoPoint]
/// - [GeoBox]
/// {@endtemplate}
final class GeoPolygon extends Geometry with EqualsAndHashCode {
  /// {@template jetleaf_data_geometry_geo_polygon_points}
  /// Exterior ring, in order.
  ///
  /// The list is unmodifiable and closed (first equals last for a non-empty
  /// ring). It is read by [toGeoJson], [toWkt] and equality.
  /// {@endtemplate}
  final List<GeoPoint> points;

  /// {@template jetleaf_data_geometry_geo_polygon_constructor}
  /// Creates a polygon from an exterior ring [points].
  ///
  /// The ring is copied into an unmodifiable list. When the last point is not
  /// equal to the first, the first point is appended to close it; an empty ring
  /// stays empty.
  ///
  /// ### Parameters
  /// - [points]: the exterior ring, in order.
  /// {@endtemplate}
  GeoPolygon(List<GeoPoint> points) : points = List.unmodifiable(_close(points));

  /// {@template jetleaf_data_geometry_geo_polygon_from_geo_json}
  /// Creates a polygon from a GeoJSON `Polygon` object.
  ///
  /// Only the exterior ring is read. Entries of that ring that are not lists
  /// with at least two values are skipped; the first two values of each kept
  /// pair are cast to numbers.
  ///
  /// ### Parameters
  /// - [json]: a decoded GeoJSON object.
  ///
  /// ### Returns
  /// A [GeoPolygon] whose ring is closed by the constructor.
  ///
  /// ### Throws
  /// - [EntityMappingException] when `type` is not `Polygon`, when
  ///   `coordinates` is not a list, or when there is no exterior ring.
  /// - A cast error when a kept coordinate pair does not contain numbers.
  /// {@endtemplate}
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

  /// {@template jetleaf_data_geometry_geo_polygon_close}
  /// Closes [ring] by appending its first point when needed.
  ///
  /// Closure is decided with [GeoPoint] equality, so two points with the same
  /// coordinates count as equal even when they are different instances.
  ///
  /// ### Parameters
  /// - [ring]: the ring to close.
  ///
  /// ### Returns
  /// [ring] itself when it is empty or already closed, otherwise a new list
  /// with the first point appended.
  /// {@endtemplate}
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

/// {@template jetleaf_data_geometry_geo_circle}
/// A circular search area: a center and a radius in meters.
///
/// It is the argument of a `Near` derived query. MongoDB consumes it as
/// `$near` with `$maxDistance`, SQL dialects as a distance predicate.
///
/// ### See Also
/// - [GeoBox]
/// - [GeoPoint]
/// {@endtemplate}
final class GeoCircle with EqualsAndHashCode {
  /// {@template jetleaf_data_geometry_geo_circle_center}
  /// Circle center.
  ///
  /// The origin of the radius search. It is also part of equality.
  /// {@endtemplate}
  final GeoPoint center;

  /// {@template jetleaf_data_geometry_geo_circle_radius_meters}
  /// Radius in meters.
  ///
  /// Distances are measured from [center]. The value is not validated, so a
  /// negative radius is stored as given.
  /// {@endtemplate}
  final double radiusMeters;

  /// {@macro jetleaf_data_geometry_geo_circle}
  const GeoCircle(this.center, this.radiusMeters);

  @override
  List<Object?> equalizedProperties() => [center, radiusMeters];
}

/// {@template jetleaf_data_geometry_geo_box}
/// A rectangular search area aligned with latitude/longitude.
///
/// The rectangle is described by two opposite corners and is used by `Within`
/// style queries. [toGeoJson] turns it into the polygon a geometry column
/// expects.
///
/// ### See Also
/// - [GeoCircle]
/// - [GeoPolygon]
/// {@endtemplate}
final class GeoBox with EqualsAndHashCode {
  /// {@template jetleaf_data_geometry_geo_box_south_west}
  /// South-west corner.
  ///
  /// The lower-left corner of the rectangle. The constructor does not check
  /// that it is actually south-west of [northEast].
  /// {@endtemplate}
  final GeoPoint southWest;

  /// {@template jetleaf_data_geometry_geo_box_north_east}
  /// North-east corner.
  ///
  /// The upper-right corner of the rectangle. The constructor does not check
  /// that it is actually north-east of [southWest].
  /// {@endtemplate}
  final GeoPoint northEast;

  /// {@macro jetleaf_data_geometry_geo_box}
  const GeoBox(this.southWest, this.northEast);

  /// {@template jetleaf_data_geometry_geo_box_to_geo_json}
  /// Returns the GeoJSON polygon of this box.
  ///
  /// The ring is built from [southWest], the south-east corner, [northEast] and
  /// the north-west corner; [GeoPolygon] then closes it. The result has `type`
  /// `Polygon`.
  ///
  /// ### Returns
  /// A GeoJSON `Polygon` map.
  ///
  /// ### See Also
  /// - [GeoPolygon.toGeoJson]
  /// {@endtemplate}
  Map<String, Object?> toGeoJson() => GeoPolygon([
    southWest,
    GeoPoint(northEast.longitude, southWest.latitude),
    northEast,
    GeoPoint(southWest.longitude, northEast.latitude),
  ]).toGeoJson();

  @override
  List<Object?> equalizedProperties() => [southWest, northEast];
}

/// {@template jetleaf_data_geometry_geometry_from_json}
/// Decodes a stored GeoJSON value into the requested geometry [targetType].
///
/// [value] may be a JSON string or an already-decoded map. A string is parsed
/// with `jsonDecode`; anything else is used as is.
///
/// ### Parameters
/// - [value]: a JSON string, a decoded map, or any other value to reject.
/// - [targetType]: [GeoPoint] or [GeoPolygon].
///
/// ### Returns
/// A [Geometry] of [targetType].
///
/// ### Throws
/// - [EntityMappingException] for invalid JSON, a non-object document, or an
///   unsupported [targetType].
/// {@endtemplate}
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
