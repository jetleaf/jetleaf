// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

/// {@template jetleaf_mongo_driver_library}
/// 🍃 **Jetleaf MongoDB Driver**
///
/// The full public surface of `jetleaf_data_mongo_driver`: the
/// `mongo_dart`-backed client and its connection settings from `mongo.dart`,
/// plus the MongoDB dialect contributor and the driver auto-configuration.
///
/// Import `package:jetleaf_data_mongo_driver/mongo.dart` when you only need to
/// open connections and run document operations; import this library when you
/// also wire dialects or package registration.
///
/// ### Exported groups
/// - Everything in `mongo.dart`.
/// - Dialect wiring - [MongoDriverDialectContributor].
/// - Auto-configuration - [MongoDriverAutoConfiguration].
///
/// ### See Also
/// - `package:jetleaf_data_mongo/mongo.dart` for the MongoDB dialect, criteria,
///   update and template APIs this driver executes against.
/// {@endtemplate}
library;

export './mongo.dart';
export './src/mongo_auto_configuration.dart';
export './src/mongo_dialect_contributor.dart';
