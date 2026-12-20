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

import '../mapping/entity_metadata.dart';
import '../paging/sort.dart';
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
  /// Row projection (`SELECT ...`).
  ///
  /// Honors the predicate, sort, limit, offset and distinct flag.
  ///
  /// This is the shape produced by [QueryCriteria.select].
  select,

  /// Count aggregation (`SELECT COUNT(...)`).
  ///
  /// The predicate applies; sort, limit and offset do not.
  ///
  /// This is the shape produced by [QueryCriteria.count].
  count,

  /// Existence probe (`SELECT 1 ... LIMIT 1`).
  ///
  /// The criteria are created with a limit of one, since only the boolean
  /// matters.
  exists,

  /// Conditional deletion (`DELETE FROM ...`).
  ///
  /// The predicate selects the rows; the affected count is the result.
  ///
  /// This is the shape produced by [QueryCriteria.delete].
  delete,

  /// Conditional mutation (`UPDATE ...`).
  ///
  /// There is no dedicated factory for it: build a [QueryCriteria] directly or
  /// through [QueryCriteria.named] with this type.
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
  /// Reflective [Class] handle for [QueryCriteria].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<QueryCriteria>()` comparisons and type lookups work without
  /// mirrors.
  static final Class<QueryCriteria> CLASS = Class<QueryCriteria>(null, PackageNames.DATA);

  /// The entity this query targets.
  ///
  /// It supplies the table name, select/insert/update columns and the
  /// relationship paths the dialect needs. It is never null.
  final EntityMetadata<dynamic> _metadata;

  /// The statement kind the dialect should render.
  ///
  /// It decides whether the result is a row set, a count, a boolean or an
  /// affected-row count.
  final QueryType _type;

  /// The root predicate, or `null` for an unconditional query.
  ///
  /// Its leaf parts line up one-to-one with [_values].
  final Criterion? _predicate;

  /// Positional bind values for the predicate, in part order.
  ///
  /// The list is unmodifiable and was copied at construction.
  final List<Object?> _values;

  /// The ordering; `Sort.UNSORTED` when none was supplied.
  ///
  /// Only select-type criteria use it.
  final Sort _sort;

  /// The maximum number of rows, or `null` for no limit.
  ///
  /// [QueryCriteria.exists] always sets `1`.
  final int? _limit;

  /// The number of rows to skip, or `null` for none.
  ///
  /// It is meaningful only together with a limit or a paged query.
  final int? _offset;

  /// Whether the projection should be distinct.
  ///
  /// Only select-type criteria use it.
  final bool _distinct;

  /// Named bind values for `@Query` statements, keyed without `:`.
  ///
  /// The map is unmodifiable and was copied at construction. It is empty for
  /// predicate-based criteria.
  final Map<String, Object?> _namedValues;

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
  ///
  /// ### Notes
  /// [values] and [namedValues] are copied into unmodifiable collections, so
  /// later changes to the inputs do not affect the criteria.
  ///
  /// {@macro jetleaf_query_criteria}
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
  })  : _metadata = metadata,
        _type = type,
        _predicate = predicate,
        _values = List.unmodifiable(values),
        _sort = sort ?? Sort.UNSORTED,
        _limit = limit,
        _offset = offset,
        _distinct = distinct,
        _namedValues = Map.unmodifiable(namedValues);

  /// Creates a `SELECT` [QueryCriteria].
  ///
  /// ### Parameters
  /// Same as the constructor, with [distinct] defaulting to `false` and
  /// [values] to an empty list.
  ///
  /// ### Returns
  /// Criteria of [QueryType.select] with the given predicate, sort and bounds.
  factory QueryCriteria.select({
    required EntityMetadata<dynamic> metadata,
    Criterion? predicate,
    List<Object?> values = const [],
    Sort? sort,
    int? limit,
    int? offset,
    bool distinct = false,
  }) => QueryCriteria(
    metadata: metadata,
    type: QueryType.select,
    predicate: predicate,
    values: values,
    sort: sort ?? Sort.UNSORTED,
    limit: limit,
    offset: offset,
    distinct: distinct,
  );

  /// Creates a `COUNT` [QueryCriteria].
  ///
  /// ### Parameters
  /// - [metadata]: the target entity.
  /// - [predicate], [values]: the optional condition and its bind values.
  ///
  /// ### Returns
  /// Criteria of [QueryType.count]. Sort, limit and offset are not used by a
  /// count.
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

  /// Creates an `EXISTS` [QueryCriteria].
  ///
  /// ### Parameters
  /// - [metadata]: the target entity.
  /// - [predicate], [values]: the optional condition and its bind values.
  ///
  /// ### Returns
  /// Criteria of [QueryType.exists] with a limit of `1`, because only the
  /// presence of a row matters.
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

  /// Creates a `DELETE` [QueryCriteria].
  ///
  /// ### Parameters
  /// - [metadata]: the target entity.
  /// - [predicate], [values]: the condition and its bind values.
  ///
  /// ### Returns
  /// Criteria of [QueryType.delete]. Sort, limit and offset are not set.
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
  factory QueryCriteria.named({
    required EntityMetadata<dynamic> metadata,
    required QueryType type,
    required Map<String, Object?> namedValues,
    Sort? sort,
    int? limit,
    bool distinct = false,
  }) => QueryCriteria(
    metadata: metadata,
    type: type,
    predicate: null,
    values: const [],
    namedValues: namedValues,
    sort: sort ?? Sort.UNSORTED,
    limit: limit,
    distinct: distinct,
  );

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
  EntityMetadata<dynamic> getMetadata() => _metadata;

  /// Returns the [QueryType].
  ///
  /// ### Returns
  /// The statement kind the dialect should render.
  ///
  /// The type decides which statement the dialect renders and which parts of
  /// the criteria it honors: a [QueryType.count] ignores sort and bounds, a
  /// [QueryType.delete] returns an affected count, and a [QueryType.select]
  /// uses everything.
  QueryType getType() => _type;

  /// Returns the root [Criterion] predicate, or `null` when unconditional.
  ///
  /// ### Returns
  /// The predicate tree, or `null` for a query without a condition.
  ///
  /// ### See Also
  /// - [hasPredicate]
  Criterion? getPredicate() => _predicate;

  /// Returns the ordered positional bind values.
  ///
  /// ### Returns
  /// An unmodifiable list matching [getPredicate]'s parts in order.
  ///
  /// These are the already-converted column values for the predicate's parts,
  /// in binding order. Named bindings live in [getNamedValues] instead; the two
  /// are normally not both populated.
  List<Object?> getValues() => _values;

  /// Returns the [Sort] specification.
  ///
  /// ### Returns
  /// The ordering, or `Sort.UNSORTED` when none was supplied.
  ///
  /// A [Sort] is an ordered list of [SortOrder]s, each a property plus a
  /// direction (`ASC`/`DESC`) and an optional ignore-case flag. Only
  /// select-type criteria apply it; it never affects a count or delete.
  Sort getSort() => _sort;

  /// Returns the maximum row limit, if bounded.
  ///
  /// ### Returns
  /// The limit, or `null` when every matching row is returned. [QueryCriteria.exists]
  /// sets it to `1`.
  ///
  /// Rendered as `LIMIT` (or the engine equivalent) for SQL, and as a document
  /// limit for MongoDB. `null` means every matching row. [QueryCriteria.exists]
  /// always sets `1`.
  int? getLimit() => _limit;

  /// Returns the row offset, if specified.
  ///
  /// ### Returns
  /// The number of rows to skip, or `null`.
  ///
  /// Rendered as `OFFSET` (or `SKIP` for documents). It is meaningful with a
  /// limit or a paged request; `null` means start at the first row.
  int? getOffset() => _offset;

  /// Returns `true` if `DISTINCT` projection is requested.
  ///
  /// ### Returns
  /// The distinct flag supplied at construction.
  ///
  /// When true the dialect renders `SELECT DISTINCT` (or deduplicates documents),
  /// removing duplicate rows from the projection.
  bool isDistinct() => _distinct;

  /// Returns the named parameter map for `@Query` statements.
  ///
  /// ### Returns
  /// An unmodifiable map from placeholder name (without `:`) to value. It is
  /// empty for predicate-based criteria.
  ///
  /// These are the values for `:name` placeholders in a declared `@Query`
  /// statement, keyed by the name without the colon. The parameter expander
  /// consumes them in placeholder order and rewrites each to `?` or `$n`.
  Map<String, Object?> getNamedValues() => _namedValues;

  /// Returns `true` if a non-null predicate is attached.
  ///
  /// ### Returns
  /// `true` when [getPredicate] is not `null`.
  ///
  /// A convenience for callers that branch on whether a condition exists,
  /// instead of comparing [getPredicate] with `null`.

  bool hasPredicate() => _predicate != null;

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
  QueryCriteria copyWith({
    QueryType? type,
    Criterion? predicate,
    List<Object?>? values,
    Sort? sort,
    int? limit,
    int? offset,
    bool? distinct,
    Map<String, Object?>? namedValues,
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
  ];
}