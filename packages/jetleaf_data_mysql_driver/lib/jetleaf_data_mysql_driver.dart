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

/// 🐬 **Jetleaf Data MySQL Driver**
///
/// {@template jetleaf_data_mysql_driver_library}
/// MySQL and MariaDB support for Jetleaf Data: a `DatabaseClient` over
/// `mysql1`, connection configuration and pooling, the MySQL dialect
/// contributor and the driver auto-configuration.
///
/// This is the umbrella barrel. It re-exports the engine-agnostic contracts of
/// `package:jetleaf_data` together with the MySQL driver surface, so an
/// application can import one library. Use
/// `package:jetleaf_data_mysql_driver/mysql.dart` when you want the driver
/// types without the rest of Jetleaf Data.
///
/// ### Exported groups
/// - `package:jetleaf_data/jetleaf_data.dart` - annotations, exceptions,
///   repositories, query derivation, mapping, transactions, pooling and
///   migration contracts.
/// - `mysql.dart` - [MySqlConnectionConfig], [MySqlDatabaseClient],
///   [MySqlConnectionFactory], [MySqlConnectionPoolFactory],
///   [MySqlDriverDialectContributor] and [MySqlAutoConfiguration].
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_mysql_driver/jetleaf_data_mysql_driver.dart';
///
/// final pool = const MySqlConnectionPoolFactory().createFor(config);
/// ```
///
/// ### See Also
/// - `package:jetleaf_data_sql/mysql.dart` for the MySQL dialect and type
///   mapper.
/// {@endtemplate}
library;

export './mysql.dart';
