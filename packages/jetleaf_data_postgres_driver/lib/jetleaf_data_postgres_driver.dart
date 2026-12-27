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

/// 🐘 **Jetleaf PostgreSQL Driver Package**
///
/// {@template jetleaf_data_postgres_driver_library}
/// The umbrella barrel of `jetleaf_data_postgres_driver`: it re-exports the
/// focused driver library and the PostgreSQL dialect from
/// `jetleaf_data_sql`, so an application can import one package to get both a
/// working driver and the dialect that renders its queries.
///
/// ### Exported groups
/// - `postgres.dart` - configuration, client, factories, dialect contributor
///   and auto-configuration.
/// - `package:jetleaf_data_sql/postgres.dart` - [PostgreSqlDialect],
///   [PostgresTypeMapper] and the shared SQL contracts.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_postgres_driver/jetleaf_data_postgres_driver.dart';
///
/// const config = PostgresConnectionConfig(host: 'localhost');
/// const dialect = PostgreSqlDialect();
/// ```
///
/// ### See Also
/// - [PostgresDatabaseClient]
/// - [PostgreSqlDialect]
/// {@endtemplate}
library;

export './postgres.dart';
