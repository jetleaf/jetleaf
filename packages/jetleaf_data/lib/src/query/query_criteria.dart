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

import '../mapping/entity_metadata.dart';
import '../paging/sort.dart';
import './lock_mode.dart';
import './part_tree.dart';

/// {@template jetleaf_query_type}
/// The statement kind of a [QueryCriteria].
///
/// It tells the dialect which statement to render and, for [count] and
/// [exists], that the result is not an entity list.
///
/// ### See Also
/// - [QueryCriteria]
/// {@endtemplate}
enum QueryType {
  /// {@template jetleaf_query_query_type_select}
  /// Row projection (`SELECT ...`).
  ///
  /// Honors the predicate, sort, limit, offset and distinct flag.
  ///
  /// This is the shape produced by [QueryCriteria.select].
  /// {@endtemplate}
  select,

  /// {@template jetleaf_query_query_type_count}
  /// Count aggregation (`SELECT COUNT(...)`).
  ///
  /// The predicate applies; sort, limit and offset do not.
  ///
  /// This is the shape produced by [QueryCriteria.count].
  /// {@endtemplate}
  count,

  /// {@template jetleaf_query_query_type_exists}
  /// Existence probe (`SELECT 1 ... LIMIT 1`).
  ///
  /// The criteria are created with a limit of one, since only the boolean
  /// matters.
  /// {@endtemplate}
  exists,

  /// {@template jetleaf_query_query_type_delete}
  /// Conditional deletion (`DELETE FROM ...`).
  ///
  /// The predicate selects the rows; the affected count is the result.
  ///
  /// This is the shape produced by [QueryCriteria.delete].
  /// {@endtemplate}
  delete,

  /// {@template jetleaf_query_query_type_update}
  /// Conditional mutation (`UPDATE ...`).
  ///
  /// There is no dedicated factory for it: build a [QueryCriteria] directly or
  /// through [QueryCriteria.named] with this type.
  /// {@endtemplate}
  update,
}

/// {@template jetleaf_query_criteria}
/// A dialect-agnostic description of one query against an `@Entity`.
///
/// The criteria carry no SQL: a `DatabaseDialect` renders them later. They
/// combine:
/// - the target [EntityMetadata];
/// - the [QueryType] (select, count, exists, delete, update);
/// - an optional [Criterion] predicate and its positional [getValues];
/// - named bindings ([getNamedValues]) for declared `@Query` statements;
/// - an optional [Sort], [getLimit] and [getOffset];
/// - an ordered list of relationship fetch paths ([getFetchPaths]);
/// - a distinct flag.
///
/// Instances are immutable: the value list and named map are copied into
/// unmodifiable collections at construction. Use the factories for the common
/// shapes, or [copyWith] to derive a variant.
///
/// ### Contract and invariants
/// - [getMetadata] is never null and is not part of equality (the table name
///   is).
/// - [getSort] is never null; it is `Sort.UNSORTED` when not supplied.
/// - The values and named values are unmodifiable views.
/// - [copyWith] cannot clear a field back to `null` (see its notes).
///
/// ### See Also
/// - [QueryType]
/// - [Criterion]
/// - `DatabaseDialect`
/// {@endtemplate}
final class QueryCriteria with EqualsAndHashCode {
  /// {@template jetleaf_query_query_criteria_class}
  /// Reflective [Class] handle for [QueryCriteria].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<QueryCriteria>()` comparisons and type lookups work without
  /// mirrors.
  /// {@endtemplate}
  static final Class<QueryCriteria> CLASS = Class<QueryCriteria>(null, PackageNames.DATA);

  /// {@template jetleaf_query_query_criteria_metadata_field}
  /// The entity this query targets.
  ///
  /// It supplies the table name, select/insert/update columns and the
  /// relationship paths the dialect needs. It is never null.
  /// {@endtemplate}
  final EntityMetadata<dynamic> _metadata;

  /// {@template jetleaf_query_query_criteria_type_field}
  /// The statement kind the dialect should render.
  ///
  /// It decides whether the result is a row set, a count, a boolean or an
  /// affected-row count.
  /// {@endtemplate}
  final QueryType _type;

  /// {@template jetleaf_query_query_criteria_predicate_field}
  /// The root predicate, or `null` for an unconditional query.
  ///
  /// Its leaf parts line up one-to-one with [_values].
  /// {@endtemplate}
  final Criterion? _predicate;

  /// {@template jetleaf_query_query_criteria_values_field}
  /// Positional bind values for the predicate, in part order.
  ///
  /// The list is unmodifiable and was copied at construction.
  /// {@endtemplate}
  final List<Object?> _values;

  /// {@template jetleaf_query_query_criteria_sort_field}
  /// The ordering; `Sort.UNSORTED` when none was supplied.
  ///
  /// Only select-type criteria use it.
  /// {@endtemplate}
  final Sort _sort;

  /// {@template jetleaf_query_query_criteria_limit_field}
  /// The maximum number of rows, or `null` for no limit.
  ///
  /// [QueryCriteria.exists] always sets `1`.
  /// {@endtemplate}
  final int? _limit;

  /// {@template jetleaf_query_query_criteria_offset_field}
  /// The number of rows to skip, or `null` for none.
  ///
  /// It is meaningful only together with a limit or a paged query.
  /// {@endtemplate}
  final int? _offset;

  /// {@template jetleaf_query_query_criteria_distinct_field}
  /// Whether the projection should be distinct.
  ///
  /// Only select-type criteria use it.
  /// {@endtemplate}
  final bool _distinct;

  /// {@template jetleaf_query_query_criteria_named_values_field}
  /// Named bind values for `@Query` statements, keyed without `:`.
  ///
  /// The map is unmodifiable and was copied at construction. It is empty for
  /// predicate-based criteria.
  /// {@endtemplate}
  final Map<String, Object?> _namedValues;

  /// {@template jetleaf_query_query_criteria_fetch_paths_field}
  /// Relationship paths to fetch alongside the root result, in order.
  ///
  /// Each entry is a dotted relationship property path such as `profile` or
  /// `profile.address`. To-one paths are joined into the statement; to-many
  /// paths are batched after the root query. The list is unmodifiable and was
  /// copied at construction.
  /// {@endtemplate}
  final List<String> _fetchPaths;

  /// {@template jetleaf_query_query_criteria_lock_mode_field}
  /// The row lock requested for a select, or `null` for no lock.
  ///
  /// It comes from a `@Lock` annotation on the repository method. Only
  /// pessimistic modes render a database clause; [LockModeType.optimistic] is
  /// handled by the version check on write.
  /// {@endtemplate}
  final LockModeType? _lockMode;

  /// {@template jetleaf_query_query_criteria_query_hints_field}
  /// Statement hints requested by `@QueryHint`/`@QueryHints`, keyed by name.
  ///
  /// The map is unmodifiable and was copied at construction. A dialect reads
  /// the hints it understands; see [getQueryHints].
  /// {@endtemplate}
  final Map<String, Object?> _queryHints;

  /// {@template jetleaf_query_query_criteria_constructor}
  /// Creates a query specification.
  ///
  /// ### Parameters
  /// - [metadata]: the target entity.
  /// - [type]: the statement kind.
  /// - [predicate]: the root predicate, or `null`.
  /// - [values]: positional bind values.
  /// - [sort]: the ordering; defaults to `Sort.UNSORTED`.
  /// - [limit], [offset]: optional row bounds.
  /// - [distinct]: whether to project distinct rows.
  /// - [namedValues]: named bindings for declared queries.
  /// - [fetchPaths]: relationship paths to fetch with the result; defaults to
  ///   an empty list.
  /// - [lockMode]: the row lock to request for a select, or `null` for none.
  /// - [queryHints]: statement hints from `@QueryHint`/`@QueryHints`; defaults
  ///   to an empty map.
  ///
  /// ### Notes
  /// [values], [namedValues], [fetchPaths] and [queryHints] are copied into
  /// unmodifiable collections, so later changes to the inputs do not affect the
  /// criteria.
  ///
  /// {@macro jetleaf_query_criteria}
  /// {@endtemplate}
  QueryCriteria({
    required EntityMetadata<dynamic> metadata,
    required QueryType type,
    required Criterion? predicate,
    required List<Object?> values,
    Sort? sort,
    int? limit,
    int? offset,
    bool distinct = false,
    Map<String, Object?> namedValues = const {},
    List<String> fetchPaths = const [],
    LockModeType? lockMode,
    Map<String, Object?> queryHints = const {},
  })  : _metadata = metadata,
        _type = type,
        _predicate = predicate,
        _values = List.unmodifiable(values),
        _sort = sort ?? Sort.UNSORTED,
        _limit = limit,
        _offset = offset,
        _distinct = distinct,
        _namedValues = Map.unmodifiable(namedValues),
        _fetchPaths = List.unmodifiable(fetchPaths),
        _lockMode = lockMode,
        _queryHints = Map.unmodifiable(queryHints);

  /// {@template jetleaf_query_query_criteria_select}
  /// Creates a `SELECT` [QueryCriteria].
  ///
  /// ### Parameters
  /// Same as the constructor, with [distinct] defaulting to `false`,
  /// [values] to an empty list and [fetchPaths] to an empty list.
  ///
  /// ### Returns
  /// Criteria of [QueryType.select] with the given predicate, sort, bounds and
  /// fetch paths.
  /// {@endtemplate}
  factory QueryCriteria.select({
    required EntityMetadata<dynamic> metadata,
    Criterion? predicate,
    List<Object?> values = const [],
    Sort? sort,
    int? limit,
    int? offset,
    bool distinct = false,
    List<String> fetchPaths = const [],
    LockModeType? lockMode,
    Map<String, Object?> queryHints = const {},
  }) => QueryCriteria(
    metadata: metadata,
    type: QueryType.select,
    predicate: predicate,
    values: values,
    sort: sort ?? Sort.UNSORTED,
    limit: limit,
    offset: offset,
    distinct: distinct,
    fetchPaths: fetchPaths,
    lockMode: lockMode,
    queryHints: queryHints,
  );

  /// {@template jetleaf_query_query_criteria_count}
  /// Creates a `COUNT` [QueryCriteria].
  ///
  /// ### Parameters
  /// - [metadata]: the target entity.
  /// - [predicate], [values]: the optional condition and its bind values.
  ///
  /// ### Returns
  /// Criteria of [QueryType.count]. Sort, limit and offset are not used by a
  /// count.
  /// {@endtemplate}
  factory QueryCriteria.count({
    required EntityMetadata<dynamic> metadata,
    Criterion? predicate,
    List<Object?> values = const [],
  }) => QueryCriteria(
    metadata: metadata,
    type: QueryType.count,
    predicate: predicate,
    values: values,
  );

  /// {@template jetleaf_query_query_criteria_exists}
  /// Creates an `EXISTS` [QueryCriteria].
  ///
  /// ### Parameters
  /// - [metadata]: the target entity.
  /// - [predicate], [values]: the optional condition and its bind values.
  ///
  /// ### Returns
  /// Criteria of [QueryType.exists] with a limit of `1`, because only the
  /// presence of a row matters.
  /// {@endtemplate}
  factory QueryCriteria.exists({
    required EntityMetadata<dynamic> metadata,
    Criterion? predicate,
    List<Object?> values = const [],
  }) => QueryCriteria(
    metadata: metadata,
    type: QueryType.exists,
    predicate: predicate,
    values: values,
    limit: 1,
  );

  /// {@template jetleaf_query_query_criteria_delete}
  /// Creates a `DELETE` [QueryCriteria].
  ///
  /// ### Parameters
  /// - [metadata]: the target entity.
  /// - [predicate], [values]: the condition and its bind values.
  ///
  /// ### Returns
  /// Criteria of [QueryType.delete]. Sort, limit and offset are not set.
  /// {@endtemplate}
  factory QueryCriteria.delete({
    required EntityMetadata<dynamic> metadata,
    Criterion? predicate,
    List<Object?> values = const [],
  }) => QueryCriteria(
    metadata: metadata,
    type: QueryType.delete,
    predicate: predicate,
    values: values,
  );

  /// {@template jetleaf_query_query_criteria_named}
  /// Creates a named-parameter [QueryCriteria].
  ///
  /// ### Parameters
  /// - [metadata]: the target entity.
  /// - [type]: the statement kind.
  /// - [namedValues]: values keyed by placeholder name, without `:`.
  /// - [sort], [limit], [distinct]: optional shaping.
  ///
  /// ### Returns
  /// Criteria with no predicate and no positional values. Use it for declared
  /// `@Query` statements, where placeholders are bound by name.
  /// {@endtemplate}
  factory QueryCriteria.named({
    required EntityMetadata<dynamic> metadata,
    required QueryType type,
    required Map<String, Object?> namedValues,
    Sort? sort,
    int? limit,
    bool distinct = false,
    Map<String, Object?> queryHints = const {},
  }) => QueryCriteria(
    metadata: metadata,
    type: type,
    predicate: null,
    values: const [],
    namedValues: namedValues,
    sort: sort ?? Sort.UNSORTED,
    limit: limit,
    distinct: distinct,
    queryHints: queryHints,
  );

  /// {@template jetleaf_query_query_criteria_get_metadata}
  /// Returns the target [EntityMetadata].
  ///
  /// ### Returns
  /// The metadata supplied at construction; it is never null and exposes the
  /// table name, columns and relationships.
  ///
  /// Entity metadata is the mapped description of the target `@Entity`: table
  /// name, columns and their property mapping, id/version/auditing columns,
  /// relationships and indexes. The dialect needs it to render the statement,
  /// and the row mapper needs it to rebuild entities.
  /// {@endtemplate}
  EntityMetadata<dynamic> getMetadata() => _metadata;

  /// {@template jetleaf_query_query_criteria_get_type}
  /// Returns the [QueryType].
  ///
  /// ### Returns
  /// The statement kind the dialect should render.
  ///
  /// The type decides which statement the dialect renders and which parts of
  /// the criteria it honors: a [QueryType.count] ignores sort and bounds, a
  /// [QueryType.delete] returns an affected count, and a [QueryType.select]
  /// uses everything.
  /// {@endtemplate}
  QueryType getType() => _type;

  /// {@template jetleaf_query_query_criteria_get_predicate}
  /// Returns the root [Criterion] predicate, or `null` when unconditional.
  ///
  /// ### Returns
  /// The predicate tree, or `null` for a query without a condition.
  ///
  /// ### See Also
  /// - [hasPredicate]
  /// {@endtemplate}
  Criterion? getPredicate() => _predicate;

  /// {@template jetleaf_query_query_criteria_get_values}
  /// Returns the ordered positional bind values.
  ///
  /// ### Returns
  /// An unmodifiable list matching [getPredicate]'s parts in order.
  ///
  /// These are the already-converted column values for the predicate's parts,
  /// in binding order. Named bindings live in [getNamedValues] instead; the two
  /// are normally not both populated.
  /// {@endtemplate}
  List<Object?> getValues() => _values;

  /// {@template jetleaf_query_query_criteria_get_sort}
  /// Returns the [Sort] specification.
  ///
  /// ### Returns
  /// The ordering, or `Sort.UNSORTED` when none was supplied.
  ///
  /// A [Sort] is an ordered list of [SortOrder]s, each a property plus a
  /// direction (`ASC`/`DESC`) and an optional ignore-case flag. Only
  /// select-type criteria apply it; it never affects a count or delete.
  /// {@endtemplate}
  Sort getSort() => _sort;

  /// {@template jetleaf_query_query_criteria_get_limit}
  /// Returns the maximum row limit, if bounded.
  ///
  /// ### Returns
  /// The limit, or `null` when every matching row is returned.
  /// [QueryCriteria.exists] sets it to `1`.
  ///
  /// Rendered as `LIMIT` (or the engine equivalent) for SQL, and as a document
  /// limit for MongoDB.
  /// {@endtemplate}
  int? getLimit() => _limit;

  /// {@template jetleaf_query_query_criteria_get_offset}
  /// Returns the row offset, if specified.
  ///
  /// ### Returns
  /// The number of rows to skip, or `null`.
  ///
  /// Rendered as `OFFSET` (or `SKIP` for documents). It is meaningful with a
  /// limit or a paged request; `null` means start at the first row.
  /// {@endtemplate}
  int? getOffset() => _offset;

  /// {@template jetleaf_query_query_criteria_is_distinct}
  /// Returns `true` if `DISTINCT` projection is requested.
  ///
  /// ### Returns
  /// The distinct flag supplied at construction.
  ///
  /// When true the dialect renders `SELECT DISTINCT` (or deduplicates
  /// documents), removing duplicate rows from the projection.
  /// {@endtemplate}
  bool isDistinct() => _distinct;

  /// {@template jetleaf_query_query_criteria_get_named_values}
  /// Returns the named parameter map for `@Query` statements.
  ///
  /// ### Returns
  /// An unmodifiable map from placeholder name (without `:`) to value. It is
  /// empty for predicate-based criteria.
  ///
  /// These are the values for `:name` placeholders in a declared `@Query`
  /// statement, keyed by the name without the colon. The parameter expander
  /// consumes them in placeholder order and rewrites each to `?` or `$n`.
  /// {@endtemplate}
  Map<String, Object?> getNamedValues() => _namedValues;

  /// {@template jetleaf_query_query_criteria_get_fetch_paths}
  /// Returns the ordered relationship paths to fetch with the result.
  ///
  /// ### Returns
  /// An unmodifiable list of dotted relationship property paths, empty when
  /// no fetch hints were supplied.
  ///
  /// To-one paths are joined into the statement and hydrated by the row
  /// mapper. To-many paths are not joined, because that would multiply the
  /// root rows; the repository batches them after the root query instead. The
  /// order is preserved so callers can control join and batching order.
  /// {@endtemplate}
  List<String> getFetchPaths() => _fetchPaths;

  /// {@template jetleaf_query_query_criteria_get_lock_mode}
  /// Returns the row lock requested for a select, or `null`.
  ///
  /// ### Returns
  /// The [LockModeType] supplied by `@Lock`, or `null` when the query takes
  /// no explicit lock.
  /// {@endtemplate}
  LockModeType? getLockMode() => _lockMode;

  /// {@template jetleaf_query_query_criteria_get_query_hints}
  /// Returns the statement hints requested for this query.
  ///
  /// The hints come from `@QueryHint`/`@QueryHints` on the repository method.
  /// They are advisory: each dialect applies the names it knows and rejects the
  /// rest with an [UnsupportedOperationException] instead of dropping them.
  /// SQL dialects render them as a leading comment block and may map a timeout
  /// hint onto `StatementOptions`; the MongoDB dialect maps `hint`, `comment`
  /// and `maxTimeMS` onto find options.
  ///
  /// ### Returns
  /// An unmodifiable map from hint name to value, empty when the method
  /// declares none.
  ///
  /// ### See Also
  /// - `QueryHint`
  /// - `QueryHints`
  /// {@endtemplate}
  Map<String, Object?> getQueryHints() => _queryHints;

  /// {@template jetleaf_query_query_criteria_has_predicate}
  /// Returns `true` if a non-null predicate is attached.
  ///
  /// ### Returns
  /// `true` when [getPredicate] is not `null`.
  ///
  /// A convenience for callers that branch on whether a condition exists,
  /// instead of comparing [getPredicate] with `null`.
  /// {@endtemplate}
  bool hasPredicate() => _predicate != null;

  /// {@template jetleaf_query_query_criteria_copy_with}
  /// Returns a copy of this [QueryCriteria] with the specified fields updated.
  ///
  /// ### Parameters
  /// Each argument replaces the corresponding field when it is non-null.
  /// [metadata] is always copied from this instance.
  ///
  /// ### Returns
  /// A new criteria; this instance is unchanged.
  ///
  /// ### Notes
  /// Because a `null` argument means "keep", you cannot use this method to
  /// clear [getPredicate], [getLimit] or [getOffset]. To remove them, construct
  /// a new [QueryCriteria] explicitly.
  ///
  /// ### Example
  /// ```dart
  /// final firstPage = criteria.copyWith(limit: 20, offset: 0);
  /// ```
  /// {@endtemplate}
  QueryCriteria copyWith({
    QueryType? type,
    Criterion? predicate,
    List<Object?>? values,
    Sort? sort,
    int? limit,
    int? offset,
    bool? distinct,
    Map<String, Object?>? namedValues,
    List<String>? fetchPaths,
    LockModeType? lockMode,
    Map<String, Object?>? queryHints,
  }) => QueryCriteria(
    metadata: _metadata,
    type: type ?? _type,
    predicate: predicate ?? _predicate,
    values: values ?? _values,
    sort: sort ?? _sort,
    limit: limit ?? _limit,
    offset: offset ?? _offset,
    distinct: distinct ?? _distinct,
    namedValues: namedValues ?? _namedValues,
    fetchPaths: fetchPaths ?? _fetchPaths,
    lockMode: lockMode ?? _lockMode,
    queryHints: queryHints ?? _queryHints,
  );

  @override
  List<Object?> equalizedProperties() => [
    _metadata.getTableName(),
    _type,
    _predicate,
    _values,
    _sort,
    _limit,
    _offset,
    _distinct,
    _namedValues,
    _fetchPaths,
    _lockMode,
    _queryHints,
  ];
}