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

/// {@template jetleaf_data_supabase_core_reexport}
/// Re-export of the engine-agnostic `jetleaf_data` surface.
///
/// Import `package:jetleaf_data_supabase/jetleaf_data.dart` when you want the
/// core contracts and values without pulling in either Supabase surface.
///
/// ### Exported groups
/// - `package:jetleaf_data/jetleaf_data.dart` - annotations, repositories,
///   query derivation, paging, mapping, transactions, migration, dialect
///   contracts, driver pooling, exceptions and [DataPackageNames].
///
/// ### Example
/// ```dart
/// import 'package:jetleaf_data_supabase/jetleaf_data.dart';
///
/// print(DataPackageNames.getKeys());
/// ```
/// {@endtemplate}
library;

export 'package:jetleaf_data/jetleaf_data.dart';
