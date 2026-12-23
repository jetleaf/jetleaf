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

/// 🗃 **Jetleaf Data SQL**
///
/// {@template jetleaf_data_sql_barrel_library}
/// The relational SQL layer of Jetleaf Data: SQL dialect contracts, statement
/// rendering, DDL/DML generation, type mapping for PostgreSQL, MySQL/MariaDB
/// and SQLite, and the SQL migration machinery (schema snapshot/diff/script
/// generation, schema synchronization and SQL initialization).
///
/// This barrel re-exports the engine-agnostic `package:jetleaf_data` API and
/// every focused sub-library of this package, so one import gives you the
/// complete relational surface. Engine-agnostic contracts such as
/// [DatabaseDialect], entity metadata, repositories, paging and transaction
/// management remain defined in `package:jetleaf_data`.
///
/// ### Exported groups
/// - `package:jetleaf_data_sql/jetleaf_data.dart` - the engine-agnostic data API
///   (dialect contracts, entity metadata, repositories, paging, transactions
///   and document/NoSQL support).
/// - `sql.dart` - SQL dialect contracts, render context, DDL/DML support and
///   join planning.
/// - `postgres.dart` - PostgreSQL dialect, type mapper and dialect contributor.
/// - `mysql.dart` - MySQL / MariaDB dialect, type mapper and dialect
///   contributor.
/// - `sqlite.dart` - SQLite dialect, type mapper and dialect contributor.
/// - `migration.dart` - SQL migration platform, history, locking, schema
///   snapshot/diff/script generation and `schema.sql` / `data.sql`
///   initialization.
/// - `src/configuration/sql_dialect_configurer.dart` - [SqlDialectConfigurer],
///   which registers the SQL dialects with the data layer.
/// - `src/configuration/sql_dialect_auto_configuration.dart` -
///   [SqlDialectAutoConfiguration], which exposes the SQL dialect contributors
///   as pods for the generic contributor configurer.
/// - `src/configuration/sql_migration_auto_configuration.dart` -
///   [SqlMigrationAutoConfiguration], which wires the SQL migration pods.
/// - `src/migration/sql_migration_platform.dart` - [SqlMigrationPlatform], the
///   relational [MigrationPlatform].
///
/// Import a focused sub-library when you only need one engine:
/// - `package:jetleaf_data_sql/sql.dart` - SQL dialect contracts and renderers
/// - `package:jetleaf_data_sql/postgres.dart` - PostgreSQL dialect & type mapper
/// - `package:jetleaf_data_sql/mysql.dart` - MySQL / MariaDB dialect & type mapper
/// - `package:jetleaf_data_sql/sqlite.dart` - SQLite dialect & type mapper
/// - `package:jetleaf_data_sql/migration.dart` - SQL migration machinery
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_sql/jetleaf_data_sql.dart';
///
/// const dialect = PostgreSqlDialect();
/// // `metadata` is the entity's EntityMetadata<dynamic>:
/// // final sql = dialect.buildCreateTableQuery(metadata);
/// ```
///
/// ### See Also
/// - [SqlDialect]
/// - [SqlTypeMapper]
/// - [SqlMigrationPlatform]
/// {@endtemplate}
library;

export './sql.dart';
export './postgres.dart';
export './mysql.dart';
export './sqlite.dart';
export './migration.dart';

export './src/configuration/sql_dialect_configurer.dart';
export './src/configuration/sql_dialect_auto_configuration.dart';
export './src/configuration/sql_migration_auto_configuration.dart';