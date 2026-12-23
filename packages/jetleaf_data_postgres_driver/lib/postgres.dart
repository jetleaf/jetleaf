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

/// 🐘 **Jetleaf PostgreSQL Driver**
///
/// {@template jetleaf_data_postgres_driver_postgres_library}
/// The focused PostgreSQL driver library: connection configuration, the
/// `DatabaseClient` implementation, the connection and pool factories, the
/// dialect contributor and the auto-configuration.
///
/// Import it when you want the PostgreSQL driver only. Import the package
/// barrel `jetleaf_data_postgres_driver.dart` when you also want the
/// PostgreSQL SQL dialect re-exported from `jetleaf_data_sql`.
///
/// ### Exported groups
/// - [PostgresConnectionConfig] and [PostgresSslMode] - endpoint, TLS and
///   pool settings.
/// - [PostgresDatabaseClient] - the SQL `DatabaseClient` over a PostgreSQL
///   session.
/// - [PostgresConnectionFactory] and [PostgresConnectionPoolFactory] - the
///   non-pooled and pooled connection factories.
/// - [PostgresDriverDialectContributor] - registers the PostgreSQL dialect.
/// - [PostgresAutoConfiguration] - the pod wiring.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_postgres_driver/postgres.dart';
///
/// const config = PostgresConnectionConfig(database: 'app');
/// final factory = PostgresConnectionFactory(config);
/// ```
///
/// ### See Also
/// - [PostgresDatabaseClient]
/// - [PostgresAutoConfiguration]
/// {@endtemplate}
library;

export './src/postgres_auto_configuration.dart';
export './src/postgres_connection_config.dart';
export './src/postgres_connection_factory.dart';
export './src/postgres_connection_pool_factory.dart';
export './src/postgres_database_client.dart';
export './src/postgres_dialect_contributor.dart';
