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

/// 🍃 **Jetleaf Data Supabase**
///
/// {@template jetleaf_data_supabase_library}
/// Supabase support for Jetleaf Data through two independent surfaces.
///
/// - **Direct Postgres** (`postgres.dart`): SQL over the `postgres` wire
///   protocol, with transactions, isolation levels and savepoints.
/// - **PostgREST** (`postgrest.dart`): document-style CRUD over Supabase's REST
///   API, honouring Row Level Security.
///
/// Both surfaces share [SupabaseConfig] and the auto-configuration that wires
/// them from application properties. Import a focused sub-library when you only
/// need one surface:
/// - `package:jetleaf_data_supabase/postgres.dart`
/// - `package:jetleaf_data_supabase/postgrest.dart`
///
/// ### Exported groups
/// - `jetleaf_data.dart` - the engine-agnostic data API.
/// - `postgres.dart` - the direct Postgres surface.
/// - `postgrest.dart` - the PostgREST surface.
/// - `src/config/supabase_auto_configuration.dart` -
///   [SupabaseAutoConfiguration].
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_supabase/jetleaf_data_supabase.dart';
///
/// const config = SupabaseConfig(url: 'https://ref.supabase.co', anonKey: 'key');
/// config.validateForPostgrest();
/// ```
///
/// ### See Also
/// - [SupabaseConfig]
/// - [SupabaseAutoConfiguration]
/// {@endtemplate}
library;

export './postgres.dart';
export './postgrest.dart';
export './src/config/supabase_auto_configuration.dart';
export './src/supabase_package_names.dart';
