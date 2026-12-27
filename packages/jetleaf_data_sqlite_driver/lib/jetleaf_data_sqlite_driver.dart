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

/// 🪶 **Jetleaf SQLite Driver**
///
/// {@template jetleaf_data_sqlite_driver_library}
/// Umbrella barrel for the SQLite driver package. It re-exports
/// `sqlite.dart`, which is the focused entry point, so importing this library
/// gives the full driver surface without pulling in other engines.
///
/// ```dart
/// import 'package:jetleaf_data_sqlite_driver/jetleaf_data_sqlite_driver.dart';
/// ```
///
/// ### See Also
/// - `sqlite.dart`
/// - [SqliteDatabaseClient]
/// {@endtemplate}
library;

export './sqlite.dart';
