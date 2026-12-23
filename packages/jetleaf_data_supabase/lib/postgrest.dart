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

/// 🌐 **Jetleaf Supabase PostgREST Support**
///
/// {@template jetleaf_data_supabase_postgrest_library}
/// The REST surface for Supabase: a document-oriented [DatabaseClient] over
/// PostgREST, the filter and sort translators, the gateway seam, the shared
/// [SupabaseConfig] and an error translator.
///
/// Use it when HTTP access, Row Level Security and edge-friendly connectivity
/// matter more than SQL. Use `package:jetleaf_data_supabase/postgres.dart`
/// instead when you need transactions, joins or session features.
///
/// ### Exported groups
/// - `package:jetleaf_data/jetleaf_data.dart` - the core data contracts.
/// - `package:supabase/supabase.dart` (selected) - [PostgrestClient], which
///   appears in the gateway's public constructor.
/// - `src/config/supabase_config.dart` - [SupabaseConfig].
/// - `src/postgrest/postgrest_filter.dart` - [PostgrestFilter].
/// - `src/postgrest/postgrest_sort.dart` - [PostgrestSort].
/// - `src/postgrest/postgrest_filter_encoder.dart` -
///   [PostgrestFilterEncoder].
/// - `src/postgrest/postgrest_count_mode.dart` - [PostgrestCountMode].
/// - `src/postgrest/postgrest_gateway.dart` - [PostgrestGateway].
/// - `src/postgrest/postgrest_rpc_result.dart` - [PostgrestRpcResult] and
///   [PostgrestRpcShape].
/// - `src/postgrest/supabase_postgrest_gateway.dart` -
///   [SupabasePostgrestGateway].
/// - `src/postgrest/supabase_postgrest_database_client.dart` -
///   [SupabasePostgrestDatabaseClient] and
///   [DefaultSupabasePostgrestDatabaseClient].
/// - `src/postgrest/supabase_postgrest_connection_factory.dart` -
///   [SupabasePostgrestConnectionFactory].
/// - `src/postgrest/supabase_postgrest_exception_translator.dart` -
///   [SupabasePostgrestExceptionTranslator].
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_supabase/postgrest.dart';
///
/// final client = SupabasePostgrestDatabaseClient(
///   SupabasePostgrestGateway(
///     const SupabaseConfig(
///       url: 'https://ref.supabase.co',
///       anonKey: 'anon-key',
///     ),
///   ),
/// );
/// final rows = await client.findDocuments('todos', {'done': false}, limit: 10);
/// print(rows);
/// await client.close();
/// ```
///
/// ### See Also
/// - [SupabasePostgrestDatabaseClient]
/// - [PostgrestGateway]
/// - [SupabaseConfig]
/// {@endtemplate}
library;

export 'package:supabase/supabase.dart' show PostgrestClient;

export './src/config/supabase_config.dart';
export './src/postgrest/postgrest_count_mode.dart';
export './src/postgrest/postgrest_filter.dart';
export './src/postgrest/postgrest_filter_encoder.dart';
export './src/postgrest/postgrest_gateway.dart';
export './src/postgrest/postgrest_rpc_result.dart';
export './src/postgrest/postgrest_sort.dart';
export './src/postgrest/supabase_postgrest_connection_factory.dart';
export './src/postgrest/supabase_postgrest_database_client.dart';
export './src/postgrest/supabase_postgrest_exception_translator.dart';
export './src/postgrest/supabase_postgrest_gateway.dart';
