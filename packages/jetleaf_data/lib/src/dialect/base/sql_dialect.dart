// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/lang.dart';

import '../../mapping/column_metadata.dart';
import '../../mapping/entity_metadata.dart';
import './database_dialect.dart';
import './sql_type_mapper.dart';

/// {@template jetleaf_sql_parameter_style}
/// Defines the parameter placeholder syntax emitted by a [SqlDialect].
///
/// A SQL statement is not portable until its placeholders match the driver's
/// expected syntax. [SqlDialect.getParameterStyle] returns one of these values,
/// and [SqlDialect.placeholderAt] turns it into the actual token for a bind
/// index.
///
/// ### See Also
/// - [SqlDialect]
/// - [SqlDialect.getParameterStyle]
/// - [SqlDialect.placeholderAt]
/// {@endtemplate}
enum SqlParameterStyle {
  /// {@template jetleaf_sql_parameter_style_question_mark}
  /// Positional question-mark placeholders (`?`), used by MySQL, MariaDB and
  /// SQLite.
  ///
  /// Every bind is a bare `?`; the driver assigns values by their order in the
  /// statement, so parameters must be appended in exactly the order the
  /// placeholders appear.
  ///
  /// ### See Also
  /// - [dollarNumbered]
  /// {@endtemplate}
  questionMark,

  /// {@template jetleaf_sql_parameter_style_dollar_numbered}
  /// 1-based dollar-numbered placeholders (`$1, $2, ...`), used by PostgreSQL
  /// and CockroachDB.
  ///
  /// The number is the 1-based bind index, so [SqlDialect.placeholderAt] adds
  /// one to its 0-based argument. Numbering also allows a parameter to be
  /// referenced more than once in the same statement.
  ///
  /// ### See Also
  /// - [questionMark]
  /// {@endtemplate}
  dollarNumbered,
}

/// {@template jetleaf_sql_dialect}
/// Contract for relational SQL dialects (PostgreSQL, MySQL, MariaDB, SQLite,
/// CockroachDB and similar engines).
///
/// It extends [DatabaseDialect] with the engine-specific switches (placeholder
/// style, `RETURNING`, index idempotency, pagination literal) and the SQL-only
/// DDL helpers. The shared rendering, DML and DDL implementations live in the
/// [AbstractSqlDialect] hierarchy under `sql/`.
///
/// A concrete dialect usually only answers the capability questions and a few
/// type names; statement assembly is inherited.
///
/// ### Contract and invariants
/// - [isRelational] always returns `true` for this family.
/// - [getTypeMapper] returns a [SqlTypeMapper].
/// - [escapeIdentifier] defaults to double-quote quoting with embedded quotes
///   doubled; engines that use another quote character override it.
/// - [placeholderAt] is consistent with [getParameterStyle].
///
/// ### See Also
/// - [DatabaseDialect]
/// - [SqlParameterStyle]
/// - [SqlTypeMapper]
/// - [DocumentDialect]
/// {@endtemplate}
abstract class SqlDialect extends DatabaseDialect {
  /// {@template jetleaf_sql_dialect_class}
  /// Reflective [Class] handle for [SqlDialect].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor: a value naming a Dart
  /// type and its package. It identifies this dialect family in the
  /// materialized runtime registry, so `Class<SqlDialect>()` comparisons and
  /// lookups work without mirrors.
  ///
  /// ### See Also
  /// - [SqlDialect]
  /// {@endtemplate}
  static final Class<SqlDialect> CLASS = Class<SqlDialect>(null, PackageNames.DATA);

  /// {@template jetleaf_sql_dialect_constructor}
  /// Creates a SQL dialect.
  ///
  /// ### Parameters
  /// - [metadataRegistry]: forwarded to [DatabaseDialect] to resolve related
  ///   entity metadata. When omitted, [getMetadataRegistry] falls back to the
  ///   shared runtime registry.
  ///
  /// ### Notes
  /// The constructor is `const`: a dialect holds no connection state.
  /// {@endtemplate}
  const SqlDialect([super.metadataRegistry]);

  /// {@template jetleaf_sql_dialect_contract_get_parameter_style}
  /// Returns the [SqlParameterStyle] placeholder convention used by this SQL
  /// engine.
  ///
  /// ### Returns
  /// [SqlParameterStyle.questionMark] or
  /// [SqlParameterStyle.dollarNumbered]. It is read by [placeholderAt] and by
  /// the statement renderers when they append binds.
  /// {@endtemplate}
  SqlParameterStyle getParameterStyle();

  /// {@template jetleaf_sql_dialect_contract_supports_returning}
  /// Returns `true` if this SQL engine supports `INSERT ... RETURNING`.
  ///
  /// ### Returns
  /// Whether generated keys or inserted rows can be read back from the insert
  /// statement itself. When `false`, the executor reads the last insert id
  /// from the driver instead.
  /// {@endtemplate}
  bool supportsReturning();

  /// {@template jetleaf_sql_dialect_contract_supports_create_index_if_not_exists}
  /// Returns `true` if this SQL engine supports `CREATE INDEX IF NOT EXISTS`.
  ///
  /// ### Returns
  /// Whether index DDL can be made idempotent with `IF NOT EXISTS`. When
  /// `false`, the schema generator must check for the index first or tolerate
  /// the error.
  /// {@endtemplate}
  bool supportsCreateIndexIfNotExists();

  /// {@template jetleaf_sql_dialect_contract_get_unbounded_limit_literal}
  /// Returns the literal used for an unbounded `LIMIT` when an `OFFSET` is
  /// specified without a `LIMIT`.
  ///
  /// ### Returns
  /// `'-1'` for PostgreSQL and SQLite, `'18446744073709551615'` for MySQL, and
  /// whatever the engine accepts elsewhere. Some engines reject `OFFSET`
  /// without `LIMIT`, so the renderer emits `LIMIT <literal> OFFSET n`.
  /// {@endtemplate}
  String getUnboundedLimitLiteral();

  /// {@template jetleaf_sql_dialect_contract_has_inline_auto_increment_primary_key}
  /// Returns `true` if the auto-increment column type inline-declares
  /// `PRIMARY KEY`.
  ///
  /// ### Returns
  /// `false` by default. SQLite overrides it to `true` because its
  /// `INTEGER PRIMARY KEY AUTOINCREMENT` syntax combines the type, the key and
  /// the generator in one column clause; rendering a separate primary key would
  /// then be invalid.
  /// {@endtemplate}
  bool hasInlineAutoIncrementPrimaryKey() => false;

  /// {@template jetleaf_sql_dialect_contract_supports_alter_column}
  /// Returns `true` if this engine supports `ALTER TABLE ... ALTER COLUMN`.
  ///
  /// ### Returns
  /// `true` by default. Engines with a different syntax (such as MySQL's
  /// `MODIFY COLUMN`) override it to `false` and provide their own DDL.
  /// {@endtemplate}
  bool supportsAlterColumn() => true;

  @override
  bool isRelational() => true;

  @override
  String escapeIdentifier(String identifier) => '"${identifier.replaceAll('"', '""')}"';

  @override
  SqlTypeMapper getTypeMapper();

  /// {@template jetleaf_sql_dialect_contract_get_qualified_table}
  /// Formats the fully qualified and escaped table reference for [metadata].
  ///
  /// ### Parameters
  /// - [metadata]: the entity; supplies table, schema and catalog names.
  ///
  /// ### Returns
  /// - `catalog.schema.table` when both catalog and schema are set;
  /// - `schema.table` when only the schema is set;
  /// - `table` otherwise.
  ///
  /// Every part is passed through [escapeIdentifier]. Absent parts are
  /// skipped, never rendered as empty qualifiers.
  /// {@endtemplate}
  String getQualifiedTable(EntityMetadata<dynamic> metadata) {
    final table = escapeIdentifier(metadata.getTableName());
    final schema = metadata.getSchema();
    final catalog = metadata.getCatalog();

    if (schema != null && catalog != null) {
      return '${escapeIdentifier(catalog)}.${escapeIdentifier(schema)}.$table';
    }
    if (schema != null) {
      return '${escapeIdentifier(schema)}.$table';
    }
    return table;
  }

  /// {@template jetleaf_sql_dialect_contract_qualified_table}
  /// Alias for [getQualifiedTable].
  ///
  /// ### Parameters
  /// - [metadata]: the entity.
  ///
  /// ### Returns
  /// The same escaped, fully qualified table reference.
  /// {@endtemplate}
  String qualifiedTable(EntityMetadata<dynamic> metadata) => getQualifiedTable(metadata);

  /// {@template jetleaf_sql_dialect_contract_placeholder_at}
  /// Returns the placeholder for the 0-based bind [index].
  ///
  /// ### Parameters
  /// - [index]: the zero-based position of the bind value.
  ///
  /// ### Returns
  /// `'?'` for [SqlParameterStyle.questionMark], or `'$1'`, `'$2'`, ... for
  /// [SqlParameterStyle.dollarNumbered] (the index is made 1-based).
  ///
  /// ### See Also
  /// - [getParameterStyle]
  /// {@endtemplate}
  String placeholderAt(int index) => switch (getParameterStyle()) {
    SqlParameterStyle.questionMark => '?',
    SqlParameterStyle.dollarNumbered => '\$${index + 1}',
  };

  // ---------------------------------------------------------------------------
  // Supplied by the SQL implementation mixins (AbstractSqlDialect).
  // ---------------------------------------------------------------------------

  /// {@template jetleaf_sql_dialect_contract_build_column_definition}
  /// Renders the SQL DDL column definition for [column] on [metadata].
  ///
  /// ### Parameters
  /// - [metadata]: the owning entity.
  /// - [column]: the column descriptor.
  ///
  /// ### Returns
  /// A fragment such as `"name" VARCHAR(255) NOT NULL`, including the escaped
  /// name, the type and the constraints. It is the building block of
  /// `CREATE TABLE` and `ADD COLUMN`.
  ///
  /// ### See Also
  /// - [buildColumnType]
  /// - [columnDefinition]
  /// {@endtemplate}
  String buildColumnDefinition(EntityMetadata<dynamic> metadata, ColumnMetadata column);

  /// {@template jetleaf_sql_dialect_contract_column_definition}
  /// Alias for [buildColumnDefinition].
  ///
  /// ### Parameters
  /// - [metadata]: the owning entity.
  /// - [column]: the column descriptor.
  ///
  /// ### Returns
  /// The same DDL fragment as [buildColumnDefinition].
  /// {@endtemplate}
  String columnDefinition(EntityMetadata<dynamic> metadata, ColumnMetadata column);

  /// {@template jetleaf_sql_dialect_contract_build_column_type}
  /// Renders only the SQL type for [column] on [metadata].
  ///
  /// ### Parameters
  /// - [metadata]: the owning entity.
  /// - [column]: the column descriptor.
  ///
  /// ### Returns
  /// The type fragment alone (for example `VARCHAR(255)`), without the column
  /// name or constraints. Used by ALTER COLUMN generation and by
  /// [buildColumnDefinition].
  /// {@endtemplate}
  String buildColumnType(EntityMetadata<dynamic> metadata, ColumnMetadata column);

  /// {@template jetleaf_sql_dialect_contract_build_add_column_query}
  /// Renders `ALTER TABLE ... ADD COLUMN ...`.
  ///
  /// ### Parameters
  /// - [metadata]: the target table.
  /// - [column]: the column to add.
  ///
  /// ### Returns
  /// The DDL statement, built from [getQualifiedTable] and
  /// [buildColumnDefinition].
  /// {@endtemplate}
  String buildAddColumnQuery(EntityMetadata<dynamic> metadata, ColumnMetadata column);

  /// {@template jetleaf_sql_dialect_contract_build_drop_column_query}
  /// Renders `ALTER TABLE ... DROP COLUMN ...`.
  ///
  /// ### Parameters
  /// - [metadata]: the target table.
  /// - [column]: the column to drop; its name is escaped.
  ///
  /// ### Returns
  /// The DDL statement.
  /// {@endtemplate}
  String buildDropColumnQuery(EntityMetadata<dynamic> metadata, ColumnMetadata column);

  /// {@template jetleaf_sql_dialect_contract_build_rename_column_query}
  /// Renders `ALTER TABLE ... RENAME COLUMN old TO new`.
  ///
  /// ### Parameters
  /// - [metadata]: the target table.
  /// - [oldName]: the current column name.
  /// - [newName]: the new column name.
  ///
  /// ### Returns
  /// The DDL statement with both names escaped.
  /// {@endtemplate}
  String buildRenameColumnQuery(EntityMetadata<dynamic> metadata, String oldName, String newName);

  /// {@template jetleaf_sql_dialect_contract_build_alter_column_type_query}
  /// Renders the type change for [column].
  ///
  /// ### Parameters
  /// - [metadata]: the target table.
  /// - [column]: the column to change.
  /// - [newType]: the new SQL type fragment.
  ///
  /// ### Returns
  /// `ALTER TABLE ... ALTER COLUMN ... TYPE ...` by default. Engines with a
  /// different syntax (MySQL's `MODIFY COLUMN`) override it.
  /// {@endtemplate}
  String buildAlterColumnTypeQuery(EntityMetadata<dynamic> metadata, ColumnMetadata column, String newType);

  /// {@template jetleaf_sql_dialect_contract_build_alter_column_nullability_query}
  /// Renders the nullability change for [column].
  ///
  /// ### Parameters
  /// - [metadata]: the target table.
  /// - [column]: the column to change.
  /// - [nullable]: the desired nullability; `true` emits `DROP NOT NULL`,
  ///   `false` emits `SET NOT NULL`.
  ///
  /// ### Returns
  /// The DDL statement.
  /// {@endtemplate}
  String buildAlterColumnNullabilityQuery(EntityMetadata<dynamic> metadata, ColumnMetadata column, bool nullable);

  /// {@template jetleaf_sql_dialect_contract_build_drop_index_query}
  /// Renders `DROP INDEX ...` for [index].
  ///
  /// ### Parameters
  /// - [metadata]: the owning table; engines that qualify the index by table
  ///   use it.
  /// - [index]: the index to drop; its name is escaped.
  ///
  /// ### Returns
  /// The DDL statement.
  /// {@endtemplate}
  String buildDropIndexQuery(EntityMetadata<dynamic> metadata, EntityIndex index);

  /// {@template jetleaf_sql_dialect_contract_build_inspect_columns_query}
  /// Renders a metadata introspection query returning existing column names.
  ///
  /// ### Parameters
  /// - [metadata]: the table to inspect.
  ///
  /// ### Returns
  /// A query against the engine's information schema. The schema synchronizer
  /// uses it in `update` and `validate` modes to detect missing tables or new
  /// entity fields.
  /// {@endtemplate}
  String buildInspectColumnsQuery(EntityMetadata<dynamic> metadata);

  /// {@template jetleaf_sql_dialect_contract_build_inspect_indexes_query}
  /// Renders a metadata introspection query returning existing index names.
  ///
  /// ### Parameters
  /// - [metadata]: the table to inspect.
  ///
  /// ### Returns
  /// A query against the engine's information schema, used to avoid
  /// recreating indexes that already exist.
  /// {@endtemplate}
  String buildInspectIndexesQuery(EntityMetadata<dynamic> metadata);

  /// {@template jetleaf_sql_dialect_contract_escape_string_literal}
  /// Escapes [value] for inclusion in a single-quoted SQL string literal.
  ///
  /// ### Parameters
  /// - [value]: raw text.
  ///
  /// ### Returns
  /// The text with single quotes doubled (`'` becomes `''`). The result is
  /// meant to sit between the surrounding quotes; it does not add them.
  /// {@endtemplate}
  String escapeStringLiteral(String value);
}