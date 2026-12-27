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

import '../../exception/mapping_exception.dart';
import '../../mapping/default_entity_metadata_registry.dart';
import '../../mapping/entity_metadata.dart';
import '../../mapping/entity_metadata_registry.dart';
import '../../mapping/relationship_metadata.dart';
import '../../paging/sort.dart';
import '../../query/lock_mode.dart';
import '../../query/part.dart';
import '../../query/part_tree.dart';
import '../../query/query_criteria.dart';

/// {@template jetleaf_querydsl}
/// Fluent, type-safe predicate builder for repository queries.
///
/// This is the Jetleaf equivalent of a Querydsl-style fluent predicate API,
/// without code generation: instead of generating `QUser` classes, a
/// [QueryDsl] is created for an [EntityMetadata] and fields are obtained by
/// name through [field]. Each [Field] validates its property path against the
/// metadata (following relationships when needed) and produces composable
/// [Predicate]s with `eq`, `ne`, `inList`, `like`, `between`, `gt`, `gte`,
/// `lt`, `lte`, `isNull` and `isNotNull`, combined with [Predicate.and],
/// [Predicate.or] and [Predicate.not].
///
/// The output is the same dialect-agnostic [Criterion] tree and ordered value
/// list that [PartTree] and `ParameterBinder` produce for a derived query
/// method, so a [QueryDsl] predicate renders identically on SQL dialects
/// (`DatabaseDialect.renderQuery`) and document dialects
/// (`DocumentDialect.buildFilterDocument`).
///
/// ### Example
/// ```dart
/// final q = QueryDsl(EntityMetadataRegistry.instance.get<User>());
///
/// final predicate = q
///     .field<String>('lastName').eq('Lovelace')
///     .and(q.field<int>('age').gte(30))
///     .and(q.field<String>('email').isNotNull());
///
/// final criteria = q.select(
///   predicate,
///   sort: Sort.by([SortOrder('lastName')]),
///   limit: 20,
/// );
/// ```
///
/// ### Contract and invariants
/// - A [Field] always names a property path that exists on the metadata.
/// - A [Predicate] keeps its values in the same depth-first order as
///   [Criterion.getParts], so they bind one-to-one.
/// - Building a predicate never touches the database.
///
/// ### See Also
/// - [Field]
/// - [Predicate]
/// - [PartTree]
/// - [QueryCriteria]
/// {@endtemplate}
final class QueryDsl<T> with EqualsAndHashCode {
  /// {@template jetleaf_querydsl_class}
  /// Reflective [Class] handle for [QueryDsl].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<QueryDsl>()` comparisons and type lookups work without mirrors.
  /// {@endtemplate}
  static final Class<QueryDsl> CLASS = Class<QueryDsl>(null, PackageNames.DATA);

  /// {@template jetleaf_querydsl_metadata}
  /// The entity the predicates target.
  ///
  /// It supplies the property-to-column mapping, the relationships that make a
  /// nested path navigable, and the table name used by the resulting
  /// [QueryCriteria].
  /// {@endtemplate}
  final EntityMetadata<T> _metadata;

  /// {@template jetleaf_querydsl_metadata_registry}
  /// Resolves the metadata of relationship targets while a nested path is
  /// validated.
  ///
  /// It defaults to [DefaultEntityMetadataRegistry.getSharedInstance] and is
  /// only consulted when a field path crosses a relationship.
  /// {@endtemplate}
  final EntityMetadataRegistry _metadataRegistry;

  /// {@template jetleaf_querydsl_metadata_resolver}
  /// Optional name-based resolver for relationship targets.
  ///
  /// It is preferred over [_metadataRegistry] when a relationship records a
  /// target entity name. Build-time tooling supplies it because analyzed
  /// entities have no runtime [Type].
  /// {@endtemplate}
  final EntityMetadata<dynamic> Function(String name)? _metadataResolver;

  /// {@template jetleaf_querydsl_constructor}
  /// Creates a predicate builder over [metadata].
  ///
  /// ### Parameters
  /// - [metadata]: the entity to query.
  /// - [metadataRegistry]: resolves relationship targets; defaults to the
  ///   shared runtime registry.
  /// - [metadataResolver]: optional name-based target resolver, preferred
  ///   over the registry when supplied.
  ///
  /// {@macro jetleaf_querydsl}
  /// {@endtemplate}
  QueryDsl(
    this._metadata, {
    EntityMetadataRegistry? metadataRegistry,
    EntityMetadata<dynamic> Function(String name)? metadataResolver,
  })  : _metadataRegistry = metadataRegistry ?? DefaultEntityMetadataRegistry.getSharedInstance(),
        _metadataResolver = metadataResolver;

  /// {@template jetleaf_querydsl_field_method}
  /// Returns a typed handle for the property path [property].
  ///
  /// The path is resolved against the entity metadata: each segment must name
  /// a column or a relationship, a relationship is only followed when more
  /// segments remain, and a non-relationship segment must be last. The
  /// resolved path keeps the metadata's own property spelling, so
  /// `field('last_name')` and `field('lastName')` address the same column.
  ///
  /// ### Type parameters
  /// - [V]: the Dart value type of the property. It gives `eq`, `gt`, `inList`
  ///   and the other operators their argument type; it is not checked against
  ///   the column at runtime.
  ///
  /// ### Parameters
  /// - [property]: a property name, or a dotted relationship path such as
  ///   `profile.address`.
  ///
  /// ### Returns
  /// A [Field] bound to this metadata.
  ///
  /// ### Throws
  /// [QueryDerivationException] when a segment matches no property, or when a
  /// path tries to navigate through a non-relationship.
  ///
  /// ### Example
  /// ```dart
  /// final email = q.field<String>('email');
  /// final city = q.field<String>('profile.address.city');
  /// ```
  /// {@endtemplate}
  Field<V> field<V>(String property) {
    final resolved = _resolvePath(property);
    return Field<V>._(
      metadata: _metadata,
      path: resolved,
    );
  }

  /// {@template jetleaf_querydsl_all}
  /// Returns a predicate that matches every entity.
  ///
  /// The result carries no criterion and no values, so a [QueryCriteria] built
  /// from it is unconditional. It is a neutral element for [Predicate.and].
  /// {@endtemplate}
  Predicate all() => const Predicate._empty();

  /// {@template jetleaf_querydsl_select}
  /// Builds select [QueryCriteria] from [predicate].
  ///
  /// ### Parameters
  /// - [predicate]: the condition to apply.
  /// - [sort]: the ordering; unsorted by default.
  /// - [limit], [offset]: optional row bounds.
  /// - [distinct]: whether the projection is distinct.
  /// - [lockMode]: an optional row lock.
  ///
  /// ### Returns
  /// Criteria of [QueryType.select] carrying [predicate]'s criterion and values.
  /// {@endtemplate}
  QueryCriteria select(
    Predicate predicate, {
    Sort? sort,
    int? limit,
    int? offset,
    bool distinct = false,
    LockModeType? lockMode,
  }) =>
      QueryCriteria.select(
        metadata: _metadata,
        predicate: predicate.toCriterion(),
        values: predicate.getValues(),
        sort: sort,
        limit: limit,
        offset: offset,
        distinct: distinct,
        lockMode: lockMode,
      );

  /// {@template jetleaf_querydsl_count}
  /// Builds count [QueryCriteria] from [predicate].
  ///
  /// ### Parameters
  /// - [predicate]: the condition to apply.
  ///
  /// ### Returns
  /// Criteria of [QueryType.count] carrying [predicate]'s criterion and values.
  /// {@endtemplate}
  QueryCriteria count(Predicate predicate) => QueryCriteria.count(
        metadata: _metadata,
        predicate: predicate.toCriterion(),
        values: predicate.getValues(),
      );

  /// {@template jetleaf_querydsl_exists}
  /// Builds exists [QueryCriteria] from [predicate].
  ///
  /// ### Parameters
  /// - [predicate]: the condition to apply.
  ///
  /// ### Returns
  /// Criteria of [QueryType.exists] with a limit of one.
  /// {@endtemplate}
  QueryCriteria exists(Predicate predicate) => QueryCriteria.exists(
        metadata: _metadata,
        predicate: predicate.toCriterion(),
        values: predicate.getValues(),
      );

  /// {@template jetleaf_querydsl_resolve_path}
  /// Resolves [raw] to a validated dotted property path.
  ///
  /// At each level the longest property or relationship name that prefixes
  /// the remaining text is consumed, mirroring [PartTree]'s resolution so the
  /// same names are accepted. Matching ignores case and underscores. A
  /// relationship continues on its target metadata; anything else must be the
  /// last segment.
  ///
  /// ### Parameters
  /// - [raw]: the user-supplied property text.
  ///
  /// ### Returns
  /// The dotted path using the metadata's property spelling.
  ///
  /// ### Throws
  /// [QueryDerivationException] when a segment matches nothing or a path is
  /// not navigable.
  /// {@endtemplate}
  String _resolvePath(String raw) {
    if (raw.trim().isEmpty) {
      throw QueryDerivationException(
        'Cannot build a field handle for an empty property path on '
        '${_metadata.getSimpleName()}',
      );
    }

    final path = <String>[];
    EntityMetadata<dynamic> current = _metadata;
    var remaining = raw.trim();

    while (remaining.isNotEmpty) {
      final candidates = <_PathCandidate>[
        for (final column in current.getColumns())
          _PathCandidate(
            name: column.getProperty(),
            normalized: _normalize(column.getProperty()),
            relationship: null,
          ),
        for (final relationship in current.getRelationships())
          _PathCandidate(
            name: relationship.getProperty(),
            normalized: _normalize(relationship.getProperty()),
            relationship: relationship,
          ),
      ]..sort((a, b) => b.normalized.length.compareTo(a.normalized.length));

      final normalizedRemaining = _normalize(remaining);
      _PathCandidate? matched;
      for (final candidate in candidates) {
        if (normalizedRemaining.startsWith(candidate.normalized)) {
          matched = candidate;
          break;
        }
      }

      if (matched == null) {
        throw QueryDerivationException(
          'No property "$remaining" on ${current.getSimpleName()}',
        );
      }

      path.add(matched.name);
      remaining = _consume(remaining, matched.normalized.length);

      if (remaining.isEmpty) break;

      final relationship = matched.relationship;
      if (relationship == null) {
        throw QueryDerivationException(
          'Property "${matched.name}" on ${current.getSimpleName()} is not '
          'navigable; cannot continue path "$raw"',
        );
      }

      try {
        current = _resolveTarget(relationship);
      } on Object catch (error) {
        throw QueryDerivationException(
          'Cannot resolve relationship "${matched.name}" '
          '(target ${relationship.getTargetEntity()}): $error',
        );
      }
    }

    return path.join('.');
  }

  /// Resolves the metadata of a relationship target, preferring the
  /// name-based resolver when the relationship records a target name.
  EntityMetadata<dynamic> _resolveTarget(RelationshipMetadata relationship) {
    final targetName = relationship.getTargetEntityName();
    if (targetName != null && _metadataResolver != null) {
      return _metadataResolver(targetName);
    }
    return _metadataRegistry.getForType(relationship.getTargetEntity());
  }

  /// Normalizes a name for prefix matching: lower-case, no underscores.
  static String _normalize(String value) =>
      value.toLowerCase().replaceAll('_', '');

  /// Consumes [normalizedLength] non-separator characters from [raw].
  ///
  /// Underscores and hyphens are skipped without counting, so a normalized
  /// match maps back onto the original spelling.
  static String _consume(String raw, int normalizedLength) {
    var consumed = 0;
    var normalized = 0;
    while (consumed < raw.length && normalized < normalizedLength) {
      final char = raw[consumed];
      if (char != '_' && char != '-') normalized++;
      consumed++;
    }
    return raw.substring(consumed);
  }

  @override
  List<Object?> equalizedProperties() => [_metadata.getTableName()];
}

/// {@template jetleaf_querydsl_field}
/// A typed handle to one validated property path of an entity.
///
/// Fields are created by [QueryDsl.field]. Every comparison returns a
/// [Predicate] that carries the [Part] and its bound values, so predicates
/// compose freely while keeping each value with its own part.
///
/// ### Type parameters
/// - [V]: the Dart value type of the property. It types the operator
///   arguments; it is a convenience, not a runtime check.
///
/// ### Example
/// ```dart
/// final age = q.field<int>('age');
/// final adult = age.gte(18);
/// ```
///
/// ### See Also
/// - [Predicate]
/// - [QueryDsl]
/// {@endtemplate}
final class Field<V> with EqualsAndHashCode {
  /// {@template jetleaf_querydsl_field_class}
  /// Reflective [Class] handle for [Field].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<Field>()` comparisons and type lookups work without mirrors.
  /// {@endtemplate}
  static final Class<Field> CLASS = Class<Field>(null, PackageNames.DATA);

  /// The entity the path belongs to.
  final EntityMetadata<dynamic> _metadata;

  /// The validated dotted property path.
  final String _path;

  /// Whether text comparisons ignore case.
  final bool _ignoreCase;

  /// Creates a field handle; use [QueryDsl.field] instead.
  const Field._({
    required EntityMetadata<dynamic> metadata,
    required String path,
    bool ignoreCase = false,
  })  : _metadata = metadata,
        _path = path,
        _ignoreCase = ignoreCase;

  /// {@template jetleaf_querydsl_field_get_property}
  /// Returns the validated dotted property path.
  ///
  /// It is the form [Part.getProperty] carries, using the metadata's own
  /// property spelling.
  /// {@endtemplate}
  String getProperty() => _path;

  /// {@template jetleaf_querydsl_field_get_metadata}
  /// Returns the entity metadata the path was resolved against.
  ///
  /// It is the same metadata handed to [QueryDsl], useful for callers that
  /// need the column mapping of the resolved path.
  /// {@endtemplate}
  EntityMetadata<dynamic> getMetadata() => _metadata;

  /// {@template jetleaf_querydsl_field_ignore_case}
  /// Returns a copy whose text comparisons ignore case.
  ///
  /// The flag is only honored by equality, inequality and the `LIKE` family
  /// when rendered; ordering operators ignore it, exactly as a derived
  /// query's `IgnoreCase` does.
  ///
  /// ### Returns
  /// A new field with `ignoreCase` set; this instance is unchanged.
  /// {@endtemplate}
  Field<V> ignoreCase() => Field<V>._(
        metadata: _metadata,
        path: _path,
        ignoreCase: true,
      );

  /// {@template jetleaf_querydsl_field_eq}
  /// Equality comparison (`=`).
  ///
  /// A `null` value renders as `IS NULL` on SQL dialects.
  ///
  /// ### Parameters
  /// - [value]: the value to compare with.
  ///
  /// ### Returns
  /// A leaf predicate for `equals`.
  /// {@endtemplate}
  Predicate eq(V value) => _leaf(PartOperator.equals, [value]);

  /// {@template jetleaf_querydsl_field_ne}
  /// Inequality comparison (`<>`).
  ///
  /// A `null` value renders as `IS NOT NULL` on SQL dialects.
  ///
  /// ### Parameters
  /// - [value]: the value to compare with.
  ///
  /// ### Returns
  /// A leaf predicate for `notEquals`.
  /// {@endtemplate}
  Predicate ne(V value) => _leaf(PartOperator.notEquals, [value]);

  /// {@template jetleaf_querydsl_field_in}
  /// Set membership (`IN (...)`).
  ///
  /// The iterable is stored as a single list value, matching what the
  /// parameter binder produces for a derived `In` query.
  ///
  /// ### Parameters
  /// - [values]: the candidate set.
  ///
  /// ### Returns
  /// A leaf predicate for `in`.
  /// {@endtemplate}
  Predicate inList(Iterable<V> values) =>
      _leaf(PartOperator.in_, [values.toList(growable: false)]);

  /// {@template jetleaf_querydsl_field_not_in}
  /// Negated set membership (`NOT IN (...)`).
  ///
  /// ### Parameters
  /// - [values]: the excluded set.
  ///
  /// ### Returns
  /// A leaf predicate for `notIn`.
  /// {@endtemplate}
  Predicate notIn(Iterable<V> values) =>
      _leaf(PartOperator.notIn, [values.toList(growable: false)]);

  /// {@template jetleaf_querydsl_field_like}
  /// Pattern match (`LIKE`).
  ///
  /// Unlike the prefix/suffix/substring helpers of a derived query, no `%`
  /// wildcards are added: write them in [pattern].
  ///
  /// ### Parameters
  /// - [pattern]: the SQL `LIKE` pattern.
  ///
  /// ### Returns
  /// A leaf predicate for `like`.
  /// {@endtemplate}
  Predicate like(String pattern) => _leaf(PartOperator.like, [pattern]);

  /// {@template jetleaf_querydsl_field_between}
  /// Inclusive range (`BETWEEN lower AND upper`).
  ///
  /// ### Parameters
  /// - [lower]: the inclusive lower bound.
  /// - [upper]: the inclusive upper bound.
  ///
  /// ### Returns
  /// A leaf predicate for `between`, carrying both values in order.
  /// {@endtemplate}
  Predicate between(V lower, V upper) =>
      _leaf(PartOperator.between, [lower, upper]);

  /// {@template jetleaf_querydsl_field_gt}
  /// Strict greater-than comparison (`>`).
  ///
  /// ### Parameters
  /// - [value]: the exclusive lower bound.
  ///
  /// ### Returns
  /// A leaf predicate for `greaterThan`.
  /// {@endtemplate}
  Predicate gt(V value) => _leaf(PartOperator.greaterThan, [value]);

  /// {@template jetleaf_querydsl_field_gte}
  /// Greater-than-or-equal comparison (`>=`).
  ///
  /// ### Parameters
  /// - [value]: the inclusive lower bound.
  ///
  /// ### Returns
  /// A leaf predicate for `greaterThanEqual`.
  /// {@endtemplate}
  Predicate gte(V value) => _leaf(PartOperator.greaterThanEqual, [value]);

  /// {@template jetleaf_querydsl_field_lt}
  /// Strict less-than comparison (`<`).
  ///
  /// ### Parameters
  /// - [value]: the exclusive upper bound.
  ///
  /// ### Returns
  /// A leaf predicate for `lessThan`.
  /// {@endtemplate}
  Predicate lt(V value) => _leaf(PartOperator.lessThan, [value]);

  /// {@template jetleaf_querydsl_field_lte}
  /// Less-than-or-equal comparison (`<=`).
  ///
  /// ### Parameters
  /// - [value]: the inclusive upper bound.
  ///
  /// ### Returns
  /// A leaf predicate for `lessThanEqual`.
  /// {@endtemplate}
  Predicate lte(V value) => _leaf(PartOperator.lessThanEqual, [value]);

  /// {@template jetleaf_querydsl_field_is_null}
  /// Null check (`IS NULL`).
  ///
  /// ### Returns
  /// A leaf predicate for `isNull`, with no bound values.
  /// {@endtemplate}
  Predicate isNull() => _leaf(PartOperator.isNull, const []);

  /// {@template jetleaf_querydsl_field_is_not_null}
  /// Non-null check (`IS NOT NULL`).
  ///
  /// ### Returns
  /// A leaf predicate for `isNotNull`, with no bound values.
  /// {@endtemplate}
  Predicate isNotNull() => _leaf(PartOperator.isNotNull, const []);

  /// {@template jetleaf_querydsl_field_is_true}
  /// Boolean true literal (`= TRUE`).
  ///
  /// It matches the operator a derived query uses for a `...True` suffix, so
  /// `field('active').isTrue()` equals `PartTree.parse('findByActiveTrue')`'s
  /// predicate.
  ///
  /// ### Returns
  /// A leaf predicate for `isTrue`, with no bound values.
  /// {@endtemplate}
  Predicate isTrue() => _leaf(PartOperator.isTrue, const []);

  /// {@template jetleaf_querydsl_field_is_false}
  /// Boolean false literal (`= FALSE`).
  ///
  /// ### Returns
  /// A leaf predicate for `isFalse`, with no bound values.
  /// {@endtemplate}
  Predicate isFalse() => _leaf(PartOperator.isFalse, const []);

  /// Builds a leaf predicate for [operator] with [values].
  Predicate _leaf(PartOperator operator, List<Object?> values) => Predicate._leaf(
        Part(
          property: _path,
          operator: operator,
          ignoreCase: _ignoreCase,
        ),
        List<Object?>.unmodifiable(values),
      );

  @override
  List<Object?> equalizedProperties() => [_path, _ignoreCase];
}

/// {@template jetleaf_querydsl_predicate}
/// An immutable, composable query predicate.
///
/// A predicate is a boolean expression over [Field] comparisons. It can be
/// combined with [and], [or] and negated with [not], and it materializes to the
/// same [Criterion] tree a derived query method parses to, together with the
/// ordered bind values for its parts.
///
/// ### Contract and invariants
/// - [getValues] is in the same depth-first order as [Criterion.getParts], so
///   value *i* binds to part *i*.
/// - [toCriterion] collapses single-child `AND`/`OR` groups, exactly as
///   [PartTree] does.
/// - Predicates are immutable: composition returns new instances.
///
/// ### See Also
/// - [Field]
/// - [QueryDsl]
/// {@endtemplate}
final class Predicate with EqualsAndHashCode {
  /// {@template jetleaf_querydsl_predicate_class}
  /// Reflective [Class] handle for [Predicate].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<Predicate>()` comparisons and type lookups work without mirrors.
  /// {@endtemplate}
  static final Class<Predicate> CLASS = Class<Predicate>(null, PackageNames.DATA);

  /// The leaf part, or `null` for a composite or empty predicate.
  final Part? _part;

  /// Values for [_part], empty for composites.
  final List<Object?> _values;

  /// Whether this is a disjunction; ignored for leaves and the empty predicate.
  final bool _isOr;

  /// Child predicates for a composite, empty otherwise.
  final List<Predicate> _children;

  /// Whether this predicate matches everything.
  final bool _isEmpty;

  const Predicate._({
    Part? part,
    List<Object?> values = const [],
    bool isOr = false,
    List<Predicate> children = const [],
    bool isEmpty = false,
  })  : _part = part,
        _values = values,
        _isOr = isOr,
        _children = children,
        _isEmpty = isEmpty;

  /// Creates a leaf predicate from [part] and its bound [values].
  const Predicate._leaf(Part part, List<Object?> values)
      : this._(part: part, values: values);

  /// Creates an empty predicate that matches everything.
  const Predicate._empty() : this._(isEmpty: true);

  /// {@template jetleaf_querydsl_predicate_and}
  /// Returns the conjunction of this predicate and [other].
  ///
  /// Consecutive `AND`s are flattened into one group, matching the grouping
  /// [PartTree] produces for an `And` run.
  ///
  /// ### Parameters
  /// - [other]: the predicate that must also match.
  ///
  /// ### Returns
  /// A new predicate; both operands are unchanged.
  /// {@endtemplate}
  Predicate and(Predicate other) => _combine(other, isOr: false);

  /// {@template jetleaf_querydsl_predicate_or}
  /// Returns the disjunction of this predicate and [other].
  ///
  /// `OR` binds less tightly than `AND`: combining an `AND` group with another
  /// predicate yields an `OR` whose first child is that group.
  ///
  /// ### Parameters
  /// - [other]: the predicate that may match instead.
  ///
  /// ### Returns
  /// A new predicate; both operands are unchanged.
  /// {@endtemplate}
  Predicate or(Predicate other) => _combine(other, isOr: true);

  /// {@template jetleaf_querydsl_predicate_not}
  /// Returns the logical negation of this predicate.
  ///
  /// Negation is pushed down with De Morgan's laws so the result only uses
  /// `AND`, `OR` and negated leaf operators that dialects can render: `equals`
  /// becomes `notEquals`, `greaterThan` becomes `lessThanEqual`, `between`
  /// becomes `< lower OR > upper`, and so on.
  ///
  /// ### Returns
  /// A new, negated predicate.
  ///
  /// ### Throws
  /// [QueryDerivationException] when a leaf operator has no renderable
  /// complement.
  /// {@endtemplate}
  Predicate not() {
    if (_isEmpty) return this;
    if (_part != null) return _negateLeaf();
    return Predicate._(
      isOr: !_isOr,
      children: List<Predicate>.unmodifiable([for (final child in _children) child.not()]),
    );
  }

  /// {@template jetleaf_querydsl_predicate_to_criterion}
  /// Materializes this predicate as a [Criterion] tree.
  ///
  /// A leaf becomes a [PartCriterion]; a group with one child collapses to that
  /// child, and a larger group becomes a [CompositeCriterion] joined by `AND`
  /// or `OR`.
  ///
  /// ### Returns
  /// The criterion, or `null` when the predicate is empty.
  /// {@endtemplate}
  Criterion? toCriterion() {
    if (_isEmpty) return null;
    final part = _part;
    if (part != null) return PartCriterion(part);
    if (_children.length == 1) return _children.single.toCriterion();
    return _isOr
        ? CompositeCriterion.or([for (final child in _children) child.toCriterion()!])
        : CompositeCriterion.and([for (final child in _children) child.toCriterion()!]);
  }

  /// {@template jetleaf_querydsl_predicate_get_values}
  /// Returns the ordered bind values for [toCriterion]'s parts.
  ///
  /// The order is depth-first over the predicate tree, matching
  /// [Criterion.getParts], so the dialect consumes them one-to-one.
  ///
  /// ### Returns
  /// An unmodifiable list; empty for the empty predicate.
  /// {@endtemplate}
  List<Object?> getValues() {
    if (_part != null) return _values;
    if (_children.isEmpty) return const [];
    return List<Object?>.unmodifiable([
      for (final child in _children) ...child.getValues(),
    ]);
  }

  /// {@template jetleaf_querydsl_predicate_is_empty}
  /// Whether this predicate matches everything (has no criterion).
  ///
  /// ### Returns
  /// `true` only for the predicate produced by [QueryDsl.all].
  /// {@endtemplate}
  bool isEmpty() => _isEmpty;

  /// Combines this predicate with [other] under [isOr].
  Predicate _combine(Predicate other, {required bool isOr}) {
    if (_isEmpty) return other;
    if (other._isEmpty) return this;

    // Flatten the same connective so `a.and(b).and(c)` stays one AND group.
    if (!isOr && _part == null && !_isOr && _children.isNotEmpty) {
      return Predicate._(
        isOr: false,
        children: List<Predicate>.unmodifiable([..._children, other]),
      );
    }
    if (isOr && _part == null && _isOr && _children.isNotEmpty) {
      return Predicate._(
        isOr: true,
        children: List<Predicate>.unmodifiable([..._children, other]),
      );
    }

    return Predicate._(
      isOr: isOr,
      children: List<Predicate>.unmodifiable([this, other]),
    );
  }

  /// Negates a leaf predicate by complementing its operator.
  ///
  /// `between` has no single complement, so it expands to
  /// `< lower OR > upper`. Operators with no renderable complement throw a
  /// [QueryDerivationException] instead of producing a wrong condition.
  Predicate _negateLeaf() {
    final part = _part!;
    final operator = part.getOperator();

    PartOperator complement;
    switch (operator) {
      case PartOperator.equals:
        complement = PartOperator.notEquals;
      case PartOperator.notEquals:
        complement = PartOperator.equals;
      case PartOperator.like:
        complement = PartOperator.notLike;
      case PartOperator.notLike:
        complement = PartOperator.like;
      case PartOperator.greaterThan:
        complement = PartOperator.lessThanEqual;
      case PartOperator.greaterThanEqual:
        complement = PartOperator.lessThan;
      case PartOperator.lessThan:
        complement = PartOperator.greaterThanEqual;
      case PartOperator.lessThanEqual:
        complement = PartOperator.greaterThan;
      case PartOperator.in_:
        complement = PartOperator.notIn;
      case PartOperator.notIn:
        complement = PartOperator.in_;
      case PartOperator.isNull:
        complement = PartOperator.isNotNull;
      case PartOperator.isNotNull:
        complement = PartOperator.isNull;
      case PartOperator.isTrue:
        complement = PartOperator.isFalse;
      case PartOperator.isFalse:
        complement = PartOperator.isTrue;
      case PartOperator.between:
        final lower = Predicate._leaf(
          Part(
            property: part.getProperty(),
            operator: PartOperator.lessThan,
            ignoreCase: part.isIgnoreCase(),
          ),
          [if (_values.isNotEmpty) _values.first],
        );
        final upper = Predicate._leaf(
          Part(
            property: part.getProperty(),
            operator: PartOperator.greaterThan,
            ignoreCase: part.isIgnoreCase(),
          ),
          [if (_values.length > 1) _values[1]],
        );
        return lower.or(upper);
      default:
        throw QueryDerivationException(
          'Cannot negate operator ${operator.getKeyword()} on '
          '"${part.getProperty()}": it has no renderable complement. '
          'Use the positive form or an explicit @Query.',
        );
    }

    return Predicate._leaf(
      Part(
        property: part.getProperty(),
        operator: complement,
        ignoreCase: part.isIgnoreCase(),
      ),
      _values,
    );
  }

  @override
  List<Object?> equalizedProperties() => [_part, _values, _isOr, _children, _isEmpty];
}

/// One property or relationship candidate while resolving a path.
final class _PathCandidate {
  final String name;
  final String normalized;
  final RelationshipMetadata? relationship;

  const _PathCandidate({
    required this.name,
    required this.normalized,
    required this.relationship,
  });
}
