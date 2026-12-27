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

import 'package:jetleaf_core/lang.dart';

import '../../mapping/column_metadata.dart';
import '../../mapping/default_entity_metadata_registry.dart';
import '../../mapping/entity_metadata.dart';
import '../../mapping/entity_metadata_registry.dart';
import '../../query/query_criteria.dart';
import './type_mapper.dart';

/// {@template jetleaf_rendered_query}
/// Immutable container holding the rendered output of a [DatabaseDialect] for
/// a [QueryCriteria].
///
/// Rendering and execution are separate steps: a dialect turns criteria into a
/// [RenderedQuery], and a client executes it. One container carries both
/// families of output:
/// - [getSql] and [getParameters] for relational dialects;
/// - [getDocument] for document dialects, where the statement is a structured
///   filter or update document rather than text.
///
/// ### Contract and invariants
/// - The instance is immutable: [getParameters] and [getDocument] return
///   unmodifiable views copied at construction.
/// - [getSql] is always present; [getDocument] is `null` for relational output.
/// - Equality is value-based over the SQL text, parameters and document.
///
/// ### See Also
/// - [DatabaseDialect]
/// - [QueryCriteria]
/// {@endtemplate}
final class RenderedQuery with EqualsAndHashCode {
  /// {@template jetleaf_rendered_query_class}
  /// Reflective [Class] handle for [RenderedQuery].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor: a value naming a Dart
  /// type and its package. It identifies this type in the materialized runtime
  /// registry, so `Class<RenderedQuery>()` comparisons and lookups work without
  /// mirrors.
  ///
  /// ### See Also
  /// - [RenderedQuery]
  /// {@endtemplate}
  static final Class<RenderedQuery> CLASS = Class<RenderedQuery>(null, PackageNames.DATA);

  /// {@template jetleaf_rendered_query_sql_field}
  /// The rendered statement text.
  ///
  /// For a relational dialect it is the SQL statement; for a document dialect
  /// it is a diagnostic shell string, since the executable form lives in
  /// [_document]. Exposed by [getSql] and returned by `toString`.
  /// {@endtemplate}
  final String _sql;
  /// {@template jetleaf_rendered_query_parameters_field}
  /// The ordered positional bind values for the statement.
  ///
  /// It is copied into an unmodifiable list at construction, so later changes
  /// to the caller's list are not observed. Exposed by [getParameters] and
  /// counted by [hasParameters].
  /// {@endtemplate}
  final List<Object?> _parameters;
  /// {@template jetleaf_rendered_query_document_field}
  /// The rendered document filter or update, or `null` for relational output.
  ///
  /// It is copied into an unmodifiable map at construction when supplied.
  /// Exposed by [getDocument] and tested by [hasDocument].
  /// {@endtemplate}
  final Map<String, Object?>? _document;

  /// {@template jetleaf_rendered_query_constructor}
  /// Creates a rendered query from its parts.
  ///
  /// ### Parameters
  /// - [sql]: the statement text; required.
  /// - [parameters]: positional bind values; defaults to an empty list.
  /// - [document]: the document filter or update; `null` for relational
  ///   output.
  ///
  /// ### Notes
  /// [parameters] and [document] are defensively copied into unmodifiable
  /// collections, so the caller keeps no mutable alias into this instance.
  ///
  /// ### Example
  /// ```dart
  /// final rendered = RenderedQuery(
  ///   sql: 'SELECT * FROM users WHERE age > ?',
  ///   parameters: [18],
  /// );
  /// ```
  /// {@endtemplate}
  RenderedQuery({
    required String sql,
    List<Object?> parameters = const [],
    Map<String, Object?>? document,
  })  : _sql = sql,
        _parameters = List.unmodifiable(parameters),
        _document = document != null ? Map.unmodifiable(document) : null;

  /// {@template jetleaf_rendered_query_get_sql}
  /// Returns the rendered SQL statement (or diagnostic representation for
  /// document stores).
  ///
  /// ### Returns
  /// The SQL text supplied at construction; never `null`.
  /// {@endtemplate}
  String getSql() => _sql;

  /// {@template jetleaf_rendered_query_get_parameters}
  /// Returns the ordered positional bind parameters.
  ///
  /// ### Returns
  /// An unmodifiable list; empty when the statement takes no positional
  /// parameters. Check [hasParameters] before binding.
  /// {@endtemplate}
  List<Object?> getParameters() => _parameters;

  /// {@template jetleaf_rendered_query_get_document}
  /// Returns the rendered document filter, or `null` for relational dialects.
  ///
  /// ### Returns
  /// An unmodifiable map when a document was supplied, otherwise `null`. Use
  /// [hasDocument] for a boolean test.
  /// {@endtemplate}
  Map<String, Object?>? getDocument() => _document;

  /// {@template jetleaf_rendered_query_has_parameters}
  /// Returns `true` if positional bind parameters are present.
  ///
  /// ### Returns
  /// `true` when [getParameters] is not empty.
  /// {@endtemplate}
  bool hasParameters() => _parameters.isNotEmpty;

  /// {@template jetleaf_rendered_query_has_document}
  /// Returns `true` if a document filter is present.
  ///
  /// ### Returns
  /// `true` when [getDocument] is not `null`.
  /// {@endtemplate}
  bool hasDocument() => _document != null;

  @override
  List<Object?> equalizedProperties() => [_sql, _parameters, _document];
}

/// {@template jetleaf_database_dialect}
/// Unified persistence dialect contract implemented by every relational SQL
/// and NoSQL/document database engine in Jetleaf Data.
///
/// A [DatabaseDialect] encapsulates everything engine-specific - query
/// rendering, identifier escaping, DDL statement generation and type mapping -
/// without holding stateful connection resources. Dialects are pure
/// descriptors: the same instance can render statements for many connections
/// and entities.
///
/// Two families extend it: `SqlDialect` for relational engines and
/// [DocumentDialect] for document stores. Repository executors and schema
/// generators depend on this contract rather than on a concrete engine, so
/// swapping the dialect swaps the storage family.
///
/// ### Extensibility
/// Custom dialects can be registered as `@Pod()` definitions in user
/// `@Configuration` classes or added to [ConfigurableDialectRegistry] via a
/// [DataConfigurer]:
/// ```dart
/// @Configuration()
/// final class CockroachDataConfig {
///   @Pod()
///   DatabaseDialect cockroachDialect() => const CockroachDbDialect();
/// }
/// ```
///
/// ### Contract and invariants
/// - [getName] is stable for the lifetime of the dialect and identifies the
///   engine in registry lookups.
/// - [isRelational] is consistent with the type mapper returned by
///   [getTypeMapper].
/// - Rendering methods are side-effect free; they never touch a connection.
///
/// ### See Also
/// - `SqlDialect`
/// - [DocumentDialect]
/// - [DialectRegistry]
/// - [RenderedQuery]
/// {@endtemplate}
abstract class DatabaseDialect with EqualsAndHashCode {
  /// {@template jetleaf_database_dialect_class}
  /// Reflective [Class] handle for [DatabaseDialect].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor: a value naming a Dart
  /// type and its package. It identifies this dialect type in the materialized
  /// runtime registry, so `Class<DatabaseDialect>()` comparisons and lookups
  /// work without mirrors.
  ///
  /// ### See Also
  /// - [DatabaseDialect]
  /// {@endtemplate}
  static final Class<DatabaseDialect> CLASS = Class<DatabaseDialect>(null, PackageNames.DATA);

  /// {@template jetleaf_database_dialect_metadata_registry_field}
  /// Optional registry used to resolve metadata for related entities.
  ///
  /// It is supplied to the constructor and may be `null`; [getMetadataRegistry]
  /// then falls back to [DefaultEntityMetadataRegistry.instance]. The dialect
  /// only reads it, never mutates it.
  ///
  /// ### See Also
  /// - [getMetadataRegistry]
  /// {@endtemplate}
  final EntityMetadataRegistry? _metadataRegistry;

  /// {@template jetleaf_database_dialect_constructor}
  /// Creates a dialect, optionally with a metadata registry.
  ///
  /// ### Parameters
  /// - [metadataRegistry]: the registry used to resolve related entity
  ///   metadata. It is positional and optional; when omitted,
  ///   [getMetadataRegistry] returns the shared runtime registry.
  ///
  /// ### Notes
  /// The constructor is `const`, so dialects can be created as compile-time
  /// constants and shared safely: they hold no connection state.
  /// {@endtemplate}
  const DatabaseDialect([this._metadataRegistry]);

  /// {@template jetleaf_database_dialect_get_metadata_registry}
  /// Returns the metadata registry used to resolve related entities.
  ///
  /// ### Returns
  /// The registry supplied at construction, or
  /// [DefaultEntityMetadataRegistry.instance] when none was supplied. The
  /// result is never `null`.
  ///
  /// ### Behavior
  /// The fallback reads the shared static instance directly; it does not create
  /// a new registry.
  ///
  /// ### See Also
  /// - [EntityMetadataRegistry]
  /// {@endtemplate}
  EntityMetadataRegistry getMetadataRegistry() =>
      _metadataRegistry ?? DefaultEntityMetadataRegistry.instance;

  /// {@template jetleaf_database_dialect_get_name}
  /// Returns the canonical lowercase identifier of this dialect
  /// (e.g. `'postgresql'`, `'mysql'`, `'sqlite'`, `'mongodb'`).
  ///
  /// ### Returns
  /// A stable engine identifier used by registry lookups and diagnostics. It is
  /// also part of this dialect's equality, so two dialects with the same name
  /// and relational flag compare equal.
  /// {@endtemplate}
  String getName();

  /// {@template jetleaf_database_dialect_is_relational}
  /// Returns `true` if this dialect targets a relational SQL database, or
  /// `false` for document/key-value stores.
  ///
  /// ### Returns
  /// The storage family of the dialect. `SqlDialect` fixes it to `true` and
  /// [DocumentDialect] to `false`. Callers use it to choose between SQL and
  /// document execution paths.
  /// {@endtemplate}
  bool isRelational();

  /// {@template jetleaf_database_dialect_get_type_mapper}
  /// Returns the engine-specific type mapper (`SqlTypeMapper` or
  /// [DocumentTypeMapper]).
  ///
  /// ### Returns
  /// A mapper consistent with [isRelational]: SQL dialects return a
  /// `SqlTypeMapper`, document dialects a [DocumentTypeMapper]. The static
  /// type is [TypeMapper]; downcast when family-specific methods are needed.
  /// {@endtemplate}
  TypeMapper getTypeMapper();

  /// {@template jetleaf_database_dialect_escape_identifier}
  /// Escapes a table, column, or alias [identifier] according to the target
  /// engine's quoting rules.
  ///
  /// ### Parameters
  /// - [identifier]: a raw identifier without quotes.
  ///
  /// ### Returns
  /// The quoted identifier, with embedded quote characters doubled. Engines
  /// differ: some use double quotes, MySQL uses backticks.
  ///
  /// ### See Also
  /// - [SqlDialect.escapeIdentifier]
  /// {@endtemplate}
  String escapeIdentifier(String identifier);

  /// {@template jetleaf_database_dialect_get_placeholder}
  /// Returns the bind placeholder at zero-based [index].
  ///
  /// Relational dialects override it for their parameter style (`?` or `$n`).
  /// The default is a question mark, also used by document dialects that build
  /// statements by hand.
  ///
  /// ### Parameters
  /// - [index]: zero-based position of the bound value.
  /// {@endtemplate}
  String getPlaceholder(int index) => '?';

  /// {@template jetleaf_database_dialect_supports_returning}
  /// Reports whether the dialect supports an `INSERT ... RETURNING` clause.
  ///
  /// Engines differ: some return generated or inserted columns directly from
  /// an insert, while others need a follow-up query. Executors consult this
  /// before appending a `RETURNING` clause or falling back to reading the
  /// generated key separately.
  ///
  /// ### Returns
  /// `false` by default. Relational dialects override it per engine and return
  /// `true` only when the engine accepts the clause.
  ///
  /// ### See Also
  /// - [buildInsertQuery]
  /// {@endtemplate}
  bool supportsReturning() => false;

  /// {@template jetleaf_database_dialect_get_qualified_table}
  /// Returns the escaped, optionally catalog/schema-qualified table name.
  ///
  /// ### Parameters
  /// - [metadata]: the entity whose table is addressed.
  /// {@endtemplate}
  String getQualifiedTable(EntityMetadata<dynamic> metadata) {
    final table = escapeIdentifier(metadata.getTableName());
    final schema = metadata.getSchema();
    final catalog = metadata.getCatalog();
    final prefix = [
      if (catalog != null && catalog.isNotEmpty) escapeIdentifier(catalog),
      if (schema != null && schema.isNotEmpty) escapeIdentifier(schema),
    ].join('.');
    return prefix.isEmpty ? table : '$prefix.$table';
  }

  /// Alias of [getQualifiedTable].
  ///
  /// {@macro jetleaf_database_dialect_get_qualified_table}
  String qualifiedTable(EntityMetadata<dynamic> metadata) => getQualifiedTable(metadata);

  /// {@template jetleaf_database_dialect_render_query}
  /// Renders [criteria] into an executable [RenderedQuery] containing the
  /// statement string, positional parameters, and/or document filter.
  ///
  /// ### Parameters
  /// - [criteria]: the dialect-agnostic query description.
  ///
  /// ### Returns
  /// A [RenderedQuery] with the SQL text and bind values for relational
  /// dialects, or the statement shell and document for document dialects.
  ///
  /// ### See Also
  /// - [buildSelectQuery]
  /// {@endtemplate}
  RenderedQuery renderQuery(QueryCriteria criteria);

  /// {@template jetleaf_database_dialect_build_select_query}
  /// Renders [criteria] into a SQL/query string.
  ///
  /// ### Parameters
  /// - [criteria]: the query description.
  ///
  /// ### Returns
  /// The statement text of [renderQuery], discarding the bind parameters and
  /// document. Use [renderQuery] when the parameters are needed for execution.
  /// {@endtemplate}
  String buildSelectQuery(QueryCriteria criteria) => renderQuery(criteria).getSql();

  /// {@template jetleaf_database_dialect_build_insert_query}
  /// Renders an `INSERT` statement for [metadata].
  ///
  /// ### Parameters
  /// - [metadata]: the target entity; supplies the table and insertable
  ///   columns.
  ///
  /// ### Returns
  /// The engine-specific insert statement. Bind values are not included; the
  /// executor fills placeholders separately.
  /// {@endtemplate}
  String buildInsertQuery(EntityMetadata<dynamic> metadata);

  /// {@template jetleaf_database_dialect_build_update_query}
  /// Renders an `UPDATE` statement for [metadata].
  ///
  /// ### Parameters
  /// - [metadata]: the target entity; supplies the table, updatable columns
  ///   and id column.
  ///
  /// ### Returns
  /// The engine-specific update statement.
  /// {@endtemplate}
  String buildUpdateQuery(EntityMetadata<dynamic> metadata);

  /// {@template jetleaf_database_dialect_build_delete_query}
  /// Renders a `DELETE` statement for [metadata].
  ///
  /// ### Parameters
  /// - [metadata]: the target entity; supplies the table and id column.
  ///
  /// ### Returns
  /// The engine-specific delete statement.
  /// {@endtemplate}
  String buildDeleteQuery(EntityMetadata<dynamic> metadata);

  /// {@template jetleaf_database_dialect_build_insert_query_for}
  /// Renders an `INSERT` for an explicit column subset and optional table.
  ///
  /// It is the hierarchy-aware counterpart of [buildInsertQuery]: a joined
  /// inheritance hierarchy stores one entity across several tables, so the
  /// persistence layer decides which columns belong to which table and asks
  /// the dialect to render just that statement.
  ///
  /// ### Parameters
  /// - [metadata]: the entity being written; supplies the identifier for a
  ///   `RETURNING` clause and the catalog/schema qualifiers.
  /// - [columns]: the columns to write, in bind order.
  /// - [tableOverride]: an unqualified table name replacing
  ///   [EntityMetadata.getTableName], or `null` for the entity's own table.
  ///
  /// ### Returns
  /// The rendered statement. Values are not included; the executor binds them.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] by default. Relational dialects that mix
  /// in `SqlDmlSupport` implement it; document dialects have no table split
  /// and keep the default.
  /// {@endtemplate}
  String buildInsertQueryFor(
    EntityMetadata<dynamic> metadata,
    List<ColumnMetadata> columns, {
    String? tableOverride,
  }) {
    throw UnsupportedOperationException(
      '$runtimeType does not support table-level INSERT rendering',
    );
  }

  /// {@template jetleaf_database_dialect_build_update_query_for}
  /// Renders an `UPDATE` for an explicit assignment subset and predicate.
  ///
  /// A joined hierarchy stores one entity across several tables, so an update
  /// is grouped per owning table: [columns] are the assignments that table
  /// owns and [whereColumns] is its predicate (the shared identifier and,
  /// only for the table that owns it, the optimistic-lock version).
  ///
  /// ### Parameters
  /// - [metadata]: the entity being updated.
  /// - [columns]: the columns to assign, in bind order.
  /// - [whereColumns]: the predicate columns, in bind order.
  /// - [tableOverride]: an unqualified table name replacing
  ///   [EntityMetadata.getTableName], or `null`.
  ///
  /// ### Returns
  /// The rendered statement.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] by default; see [buildInsertQueryFor].
  /// {@endtemplate}
  String buildUpdateQueryFor(
    EntityMetadata<dynamic> metadata,
    List<ColumnMetadata> columns, {
    required List<ColumnMetadata> whereColumns,
    String? tableOverride,
  }) {
    throw UnsupportedOperationException(
      '$runtimeType does not support table-level UPDATE rendering',
    );
  }

  /// {@template jetleaf_database_dialect_build_delete_query_for}
  /// Renders a `DELETE` for an explicit predicate and optional table.
  ///
  /// Used to remove one row of an inheritance hierarchy table by table,
  /// deepest table first, keyed by the shared identifier.
  ///
  /// ### Parameters
  /// - [metadata]: the entity being deleted.
  /// - [whereColumns]: the predicate columns, in bind order.
  /// - [tableOverride]: an unqualified table name replacing
  ///   [EntityMetadata.getTableName], or `null`.
  ///
  /// ### Returns
  /// The rendered statement.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] by default; see [buildInsertQueryFor].
  /// {@endtemplate}
  String buildDeleteQueryFor(
    EntityMetadata<dynamic> metadata, {
    required List<ColumnMetadata> whereColumns,
    String? tableOverride,
  }) {
    throw UnsupportedOperationException(
      '$runtimeType does not support table-level DELETE rendering',
    );
  }

  /// {@template jetleaf_database_dialect_build_create_table_query}
  /// Renders a `CREATE TABLE IF NOT EXISTS` (or collection creation) statement
  /// for [metadata].
  ///
  /// ### Parameters
  /// - [metadata]: the target entity; supplies the table, columns, types and
  ///   constraints.
  ///
  /// ### Returns
  /// The engine-specific DDL statement. It is idempotent by design, so schema
  /// synchronization can run it repeatedly.
  /// {@endtemplate}
  String buildCreateTableQuery(EntityMetadata<dynamic> metadata);

  /// {@template jetleaf_database_dialect_build_create_index_query}
  /// Renders a `CREATE [UNIQUE] INDEX` statement for [index] on [metadata].
  ///
  /// ### Parameters
  /// - [metadata]: the target entity; supplies the table.
  /// - [index]: the index descriptor; supplies the name, columns and
  ///   uniqueness.
  ///
  /// ### Returns
  /// The engine-specific index DDL statement.
  /// {@endtemplate}
  String buildCreateIndexQuery(EntityMetadata<dynamic> metadata, EntityIndex index);

  /// {@template jetleaf_database_dialect_build_drop_table_query}
  /// Renders a `DROP TABLE IF EXISTS` (or collection drop) statement for
  /// [metadata].
  ///
  /// ### Parameters
  /// - [metadata]: the target entity.
  ///
  /// ### Returns
  /// The engine-specific drop statement, guarded so it is safe when the table
  /// does not exist.
  /// {@endtemplate}
  String buildDropTableQuery(EntityMetadata<dynamic> metadata);

  @override
  List<Object?> equalizedProperties() => [getName(), isRelational()];
}