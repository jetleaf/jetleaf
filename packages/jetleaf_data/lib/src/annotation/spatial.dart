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

import 'package:jetleaf_core/lang.dart';
import 'package:meta/meta_meta.dart';

/// {@template jetleaf_spatial_annotation}
/// Marks a field as a **spatial geometry** column.
///
/// A field of type `GeoPoint` or `GeoPolygon` is already mapped as geometry;
/// this annotation adds engine options and makes the intent explicit:
/// - [columnDefinition] overrides the rendered SQL type (for example
///   `geometry(Point, 4326)` on PostGIS);
/// - [indexed] adds a spatial index to the entity's index list (2dsphere on
///   MongoDB, a normal index on SQL engines);
/// - [srid] documents the coordinate reference system (WGS 84 by default).
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// class Place {
///   @Id()
///   String? id;
///
///   @Spatial(indexed: true)
///   GeoPoint? location;
/// }
/// ```
///
/// ### See Also
/// - `GeoPoint`
/// - `GeoPolygon`
/// - [GeoSpatialIndexed] for the MongoDB-specific index marker
/// {@endtemplate}
@Target({TargetKind.field})
final class Spatial extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_Spatial_class}
  /// Reflective [Class] handle for [Spatial].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<Spatial> CLASS = Class<Spatial>(null, PackageNames.DATA);

  /// {@template jetleaf_spatial_srid}
  /// Spatial reference system id; 4326 (WGS 84) by default.
  ///
  /// It documents the coordinate reference system the stored geometry uses.
  /// {@endtemplate}
  final int srid;

  /// {@template jetleaf_spatial_column_definition}
  /// Optional SQL type override for the geometry column.
  ///
  /// For example `geometry(Point, 4326)` on PostGIS. `null` keeps the type the
  /// dialect renders for the field.
  /// {@endtemplate}
  final String? columnDefinition;

  /// {@template jetleaf_spatial_indexed}
  /// Whether to add a spatial index for this field; defaults to `false`.
  ///
  /// When `true`, an index entry is added to the entity's index list (a 2dsphere
  /// index on MongoDB, a normal index on SQL engines).
  /// {@endtemplate}
  final bool indexed;

  /// {@macro jetleaf_spatial_annotation}
  const Spatial({this.srid = 4326, this.columnDefinition, this.indexed = false});

  @override
  Type get annotationType => Spatial;

  @override
  List<Object?> equalizedProperties() => [srid, columnDefinition, indexed];
}
