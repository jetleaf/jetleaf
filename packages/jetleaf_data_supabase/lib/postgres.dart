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

/// 🐘 **Jetleaf Supabase Postgres Support**
///
/// {@template jetleaf_data_supabase_postgres_library}
/// The direct-Postgres surface for Supabase: a [DatabaseClient] over the
/// `postgres` wire protocol, a bounded [ConnectionFactory], the shared
/// [SupabaseConfig], a Postgres dialect contributor and an error translator.
///
/// Use it when you need SQL, transactions, joins, `LISTEN`/`NOTIFY`, extensions
/// or the full power of Postgres. Use `package:jetleaf_data_supabase/postgrest.dart`
/// instead when HTTP access through PostgREST and Row Level Security is enough.
///
/// ### Exported groups
/// - `package:jetleaf_data/jetleaf_data.dart` - the core data contracts.
/// - `package:postgres/postgres.dart` (selected) - [Session], [Connection],
///   [TxSession], [Endpoint], [ConnectionSettings] and [SslMode], which appear
///   in this surface's public signatures.
/// - `src/config/supabase_config.dart` - [SupabaseConfig].
/// - `src/postgres/supabase_postgres_database_client.dart` -
///   [SupabasePostgresDatabaseClient] and
///   [DefaultSupabasePostgresDatabaseClient].
/// - `src/postgres/supabase_postgres_database_client_factory.dart` -
///   [SupabasePostgresDatabaseClientFactory] and
///   [DefaultSupabasePostgresDatabaseClientFactory].
/// - `src/postgres/supabase_postgres_connection_factory.dart` -
///   [SupabasePostgresConnectionFactory] and
///   [SupabasePostgresConnectionOpener].
/// - `src/postgres/supabase_postgres_dialect_contributor.dart` -
///   [SupabasePostgresDialectContributor].
/// - `src/postgres/supabase_postgres_data_configurer.dart` -
///   [SupabasePostgresDataConfigurer].
/// - `src/postgres/supabase_postgres_exception_translator.dart` -
///   [SupabasePostgresExceptionTranslator].
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_supabase/postgres.dart';
///
/// final factory = SupabasePostgresConnectionFactory(
///   const SupabaseConfig(
///     host: 'db.ref.supabase.co',
///     database: 'postgres',
///     username: 'postgres',
///     password: 'secret',
///   ),
/// );
/// final lease = await factory.getConnection();
/// final rows = await lease.query(r'SELECT now() AS server_time');
/// print(rows.getSingle());
/// await lease.close();
/// await factory.close();
/// ```
///
/// ### See Also
/// - [SupabasePostgresDatabaseClient]
/// - [SupabasePostgresConnectionFactory]
/// - [SupabaseConfig]
/// {@endtemplate}
library;

export 'package:postgres/postgres.dart'
    show Connection, ConnectionSettings, Endpoint, Session, SslMode, TxSession;

export './src/config/supabase_config.dart';
export './src/postgres/supabase_postgres_connection_factory.dart';
export './src/postgres/supabase_postgres_database_client.dart';
export './src/postgres/supabase_postgres_database_client_factory.dart';
export './src/postgres/supabase_postgres_data_configurer.dart';
export './src/postgres/supabase_postgres_dialect_contributor.dart';
export './src/postgres/supabase_postgres_exception_translator.dart';
