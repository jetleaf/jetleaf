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

/// 🐘 **Jetleaf PostgreSQL Data Support**
///
/// {@template jetleaf_data_sql_postgres_library}
/// The PostgreSQL adapter: re-exports `sql.dart` plus the PostgreSQL dialect,
/// its type mapper and its dialect contributor. Use it when configuring a
/// PostgreSQL (or CockroachDB) data source so your application only imports
/// the PostgreSQL types and the shared SQL abstractions.
///
/// ### Exported groups
/// - `sql.dart` - the shared SQL contracts and renderers.
/// - `src/dialect/postgres/postgres_dialect.dart` - [PostgreSqlDialect], the
///   PostgreSQL DDL/DML renderer.
/// - `src/dialect/postgres/postgres_type_mapper.dart` - [PostgresTypeMapper],
///   which maps Dart values to PostgreSQL column types.
/// - `src/dialect/postgres/postgres_dialect_contributor.dart` -
///   [SqlPostgresDialectContributor], which registers the dialect.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_sql/postgres.dart';
///
/// const dialect = PostgreSqlDialect();
/// // `metadata` is the entity's EntityMetadata<dynamic>:
/// // final ddl = dialect.buildCreateTableQuery(metadata);
/// ```
///
/// ### See Also
/// - [PostgreSqlDialect]
/// - [PostgresTypeMapper]
/// {@endtemplate}
library;

export './sql.dart';
export './src/dialect/postgres/postgres_dialect.dart';
export './src/dialect/postgres/postgres_type_mapper.dart';
export './src/dialect/postgres/postgres_dialect_contributor.dart';