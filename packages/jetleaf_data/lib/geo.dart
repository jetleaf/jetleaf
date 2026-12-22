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

/// {@template jetleaf_data_geo_library}
/// 🌐 **JetLeaf Spatial Support**
///
/// Geometry value objects shared by SQL and document dialects:
/// - [Geometry] - the common spatial value contract.
/// - [GeoPoint], [GeoPolygon] - point and polygon shapes.
/// - [GeoCircle], [GeoBox] - radius and bounding-box shapes used by
///   `Near` / `Within` queries.
///
/// Dialects render these values into their native spatial syntax, so the same
/// geometry works against any engine that supports spatial predicates.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data/geo.dart';
///
/// final office = GeoPoint(13.4050, 52.5200);
/// final area = GeoCircle(office, 5000);
/// ```
/// {@endtemplate}
library;

export './src/geo/geometry.dart';
