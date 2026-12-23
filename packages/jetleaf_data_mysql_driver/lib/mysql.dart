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

/// 🐬 **Jetleaf MySQL / MariaDB Driver**
///
/// {@template jetleaf_data_mysql_driver_mysql_library}
/// The MySQL-facing surface of the driver: connection settings, the
/// `DatabaseClient` over `mysql1`, the connection and pool factories, the
/// dialect contributor and the auto-configuration.
///
/// Import this library when you configure a MySQL or MariaDB data source and
/// want only the driver types, or import
/// `package:jetleaf_data_mysql_driver/jetleaf_data_mysql_driver.dart` for the
/// engine-agnostic data contracts as well.
///
/// ### Exported groups
/// - [MySqlConnectionConfig] - immutable connection and pool settings.
/// - [MySqlDatabaseClient] - the `DatabaseClient` implementation.
/// - [MySqlConnectionFactory] and [MySqlConnectionPoolFactory] - connection
///   lifecycle.
/// - [MySqlDriverDialectContributor] - registers `MySqlDialect`.
/// - [MySqlAutoConfiguration] - pod wiring for `jetleaf.data.mysql.*` properties.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_mysql_driver/mysql.dart';
///
/// final config = MySqlConnectionConfig.fromEnvironment(
///   Platform.environment,
/// );
/// final client = await MySqlDatabaseClient.connect(config);
/// ```
///
/// ### See Also
/// - [MySqlDatabaseClient]
/// - [MySqlConnectionConfig]
/// - `package:jetleaf_data_sql/mysql.dart` for `MySqlDialect` and the type
///   mapper.
/// {@endtemplate}
library;

export './src/mysql_auto_configuration.dart';
export './src/mysql_connection_config.dart';
export './src/mysql_connection_factory.dart';
export './src/mysql_connection_pool_factory.dart';
export './src/mysql_database_client.dart';
export './src/mysql_dialect_contributor.dart';
