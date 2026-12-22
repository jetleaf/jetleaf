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

/// 🌐 **JetLeaf Spatial Support**
///
/// Geometry value objects shared by SQL and document dialects:
/// - [Geometry], [GeoPoint], [GeoPolygon]
/// - [GeoCircle], [GeoBox] for `Near` / `Within` queries
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data/geo.dart';
///
/// final office = GeoPoint(13.4050, 52.5200);
/// final area = GeoCircle(office, 5000);
/// ```
library;

export './src/geo/geometry.dart';
