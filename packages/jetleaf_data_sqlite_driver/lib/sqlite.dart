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
/// {@template jetleaf_data_sqlite_driver_sqlite_library}
/// The focused SQLite driver entry point: the connection configuration, the
/// `sqlite3`-backed [DatabaseClient], the connection and pool factories, the
/// dialect contributor, the auto-configuration and the exception translator.
///
/// Import this library when you want SQLite and nothing else:
/// ```dart
/// import 'package:jetleaf_data_sqlite_driver/sqlite.dart';
/// ```
///
/// ### Exported groups
/// - `package:jetleaf_data_sql/sqlite.dart` - the SQLite dialect, type mapper
///   and SQL contracts.
/// - `src/sqlite_connection_config.dart` - [SqliteConnectionConfig].
/// - `src/sqlite_database_client.dart` - [SqliteDatabaseClient].
/// - `src/sqlite_connection_factory.dart` - [SqliteConnectionFactory].
/// - `src/sqlite_connection_pool_factory.dart` -
///   [SqliteConnectionPoolFactory].
/// - `src/sqlite_dialect_contributor.dart` -
///   [SqliteDriverDialectContributor].
/// - `src/sqlite_exception_translator.dart` - [SqliteExceptionTranslator].
/// - `src/sqlite_auto_configuration.dart` - [SqliteAutoConfiguration].
///
/// ### See Also
/// - [SqliteDatabaseClient]
/// - [SqliteConnectionConfig]
/// {@endtemplate}
library;


export './src/sqlite_auto_configuration.dart';
export './src/sqlite_connection_config.dart';
export './src/sqlite_connection_factory.dart';
export './src/sqlite_connection_pool_factory.dart';
export './src/sqlite_database_client.dart';
export './src/sqlite_dialect_contributor.dart';
export './src/sqlite_exception_translator.dart';
