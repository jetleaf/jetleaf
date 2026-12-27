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

import '../exception/mapping_exception.dart';
import '../mapping/default_entity_metadata_registry.dart';
import '../mapping/entity_metadata.dart';
import '../mapping/relationship_metadata.dart';
import '../mapping/entity_metadata_registry.dart';
import '../paging/sort.dart';
import './part.dart';

/// {@template jetleaf_part_subject}
/// The verb prefix of a derived repository method name.
///
/// It decides what the query returns, and nothing else: the predicate and the
/// ordering are parsed independently.
///
/// ### Result kinds
/// | Subject | Result |
/// | --- | --- |
/// | [find], [read], [get], [query] | Entities |
/// | [count] | A number |
/// | [exists] | A boolean |
/// | [delete], [remove] | An affected-row count |
/// {@endtemplate}
enum PartSubject {
  /// {@template jetleaf_query_part_subject_find}
  /// `find…` - projects matching entities.
  ///
  /// The default read verb. The projection type comes from the method's
  /// declared return type. [read], [get] and [query] are aliases.
  ///
  /// It is the base verb; the alias values share its result kind.
  /// {@endtemplate}
  find,

  /// {@template jetleaf_query_part_subject_read}
  /// `read…` - alias of [find].
  ///
  /// It selects entities exactly like [find]; only the verb differs.
  /// [isSelect] classifies it as a select.
  ///
  /// It is one of the four read aliases and returns entities.
  /// {@endtemplate}
  read,

  /// {@template jetleaf_query_part_subject_get}
  /// `get…` - alias of [find].
  ///
  /// It selects entities exactly like [find]; only the verb differs.
  /// [isSelect] classifies it as a select.
  ///
  /// It is one of the four read aliases and returns entities.
  /// {@endtemplate}
  get,

  /// {@template jetleaf_query_part_subject_query}
  /// `query…` - alias of [find].
  ///
  /// It selects entities exactly like [find]; only the verb differs.
  /// [isSelect] classifies it as a select.
  ///
  /// It is one of the four read aliases and returns entities.
  /// {@endtemplate}
  query,

  /// {@template jetleaf_query_part_subject_count}
  /// `count…` - returns the number of matching entities.
  ///
  /// The method should declare an integer return type. It is the only value
  /// for which [isCount] is true.
  ///
  /// The predicate still applies; only the projected result changes.
  /// {@endtemplate}
  count,

  /// {@template jetleaf_query_part_subject_exists}
  /// `exists…` - returns `true` when at least one entity matches.
  ///
  /// The method should declare a boolean return type. It is the only value for
  /// which [isExists] is true.
  ///
  /// It usually short-circuits to a limited select.
  /// {@endtemplate}
  exists,

  /// {@template jetleaf_query_part_subject_delete}
  /// `delete…` - deletes matching entities.
  ///
  /// The method usually returns the number of affected rows. Together with
  /// [remove] it is the only value for which [isDelete] is true.
  ///
  /// Ordering and paging are ignored for delete queries.
  /// {@endtemplate}
  delete,

  /// {@template jetleaf_query_part_subject_remove}
  /// `remove…` - alias of [delete].
  ///
  /// It deletes matching rows and is classified as a delete by [isDelete].
  /// Only the verb differs from [delete].
  ///
  /// Ordering and paging are ignored for delete queries.
  /// {@endtemplate}
  remove;

  /// {@template jetleaf_query_part_subject_is_count}
  /// Returns `true` if this subject represents a `COUNT` query.
  ///
  /// Only [count] qualifies; the read aliases do not.
  ///
  /// ### Returns
  /// `true` for [count], otherwise `false`.
  /// {@endtemplate}
  bool isCount() => this == count;

  /// {@template jetleaf_query_part_subject_is_exists}
  /// Returns `true` if this subject represents an `EXISTS` probe.
  ///
  /// Only [exists] qualifies.
  ///
  /// ### Returns
  /// `true` for [exists], otherwise `false`.
  /// {@endtemplate}
  bool isExists() => this == exists;

  /// {@template jetleaf_query_part_subject_is_delete}
  /// Returns `true` if this subject represents a `DELETE` operation.
  ///
  /// True for [delete] and its alias [remove].
  ///
  /// ### Returns
  /// `true` for [delete] and [remove], otherwise `false`.
  /// {@endtemplate}
  bool isDelete() => this == delete || this == remove;

  /// {@template jetleaf_query_part_subject_is_select}
  /// Returns `true` if this subject represents a `SELECT` projection.
  ///
  /// True for every read alias ([find], [read], [get], [query]) and false for
  /// count, exists and delete.
  ///
  /// ### Returns
  /// `true` for the read aliases, otherwise `false`.
  /// {@endtemplate}
  bool isSelect() => !isCount() && !isExists() && !isDelete();
}

/// {@template jetleaf_criterion}
/// A boolean predicate tree produced by [PartTree].
///
/// The grammar is a disjunction (`Or`) of conjunctions (`And`) of leaf
/// [PartCriterion] nodes, so `And` binds more tightly than `Or`. The hierarchy
/// is sealed and has exactly two implementations: [PartCriterion] and
/// [CompositeCriterion].
/// {@endtemplate}
sealed class Criterion with EqualsAndHashCode {
  /// {@template jetleaf_query_criterion_constructor}
  /// Creates a criterion node.
  ///
  /// The type is sealed, so only [PartCriterion] and [CompositeCriterion] can
  /// be instantiated.
  ///
  /// {@macro jetleaf_criterion}
  ///
  /// ### Notes
  /// It carries no state; subclasses add theirs.
  /// {@endtemplate}
  const Criterion();

  /// {@template jetleaf_query_criterion_get_parts}
  /// Returns a depth-first iterable of all leaf [Part]s.
  ///
  /// Children are visited in insertion order, so the order is the parameter
  /// binding order: the first part corresponds to the first method argument.
  ///
  /// ### Returns
  /// Every [Part] under this node, or nothing for an empty composite.
  /// {@endtemplate}
  Iterable<Part> getParts() sync* {
    switch (this) {
      case PartCriterion():
        yield (this as PartCriterion).getPart();
      case CompositeCriterion():
        for (final child in (this as CompositeCriterion).getChildren()) {
          yield* child.getParts();
        }
    }
  }
}

/// {@template jetleaf_part_criterion}
/// A leaf [Criterion] wrapping a single [Part].
///
/// It is the only node that actually consumes a bound parameter; composite
/// nodes only group it.
/// {@endtemplate}
final class PartCriterion extends Criterion {
  /// {@template jetleaf_query_part_criterion_class}
  /// Reflective [Class] handle for [PartCriterion].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<PartCriterion>()` comparisons and type lookups work without
  /// mirrors.
  ///
  /// ### Example
  /// ```dart
  /// final handle = PartCriterion.CLASS;
  /// ```
  /// {@endtemplate}
  static final Class<PartCriterion> CLASS = Class<PartCriterion>(null, PackageNames.DATA);

  /// {@template jetleaf_query_part_criterion_part}
  /// The wrapped predicate part.
  ///
  /// It carries the resolved property path, the operator, the `IgnoreCase`
  /// flag and the number of method arguments the operator consumes.
  ///
  /// ### See Also
  /// - [getPart]
  /// - [Part]
  /// {@endtemplate}
  final Part _part;

  /// {@template jetleaf_query_part_criterion_constructor}
  /// Wraps a [Part] as a leaf criterion.
  ///
  /// ### Parameters
  /// - [_part]: the predicate part to wrap. It is stored as given.
  ///
  /// {@macro jetleaf_part_criterion}
  ///
  /// ### Example
  /// ```dart
  /// final part = Part(property: 'email', operator: PartOperator.equals);
  /// final leaf = PartCriterion(part);
  /// ```
  /// {@endtemplate}
  const PartCriterion(this._part);

  /// {@template jetleaf_query_part_criterion_get_part}
  /// Returns the wrapped [Part].
  ///
  /// ### Returns
  /// The part supplied at construction.
  ///
  /// ### See Also
  /// - [Part] for the property, operator and parameter count.
  ///
  /// ### Example
  /// ```dart
  /// final property = leaf.getPart().getProperty();
  /// ```
  /// {@endtemplate}
  Part getPart() => _part;

  @override
  List<Object?> equalizedProperties() => [_part];
}

/// {@template jetleaf_composite_criterion}
/// A [Criterion] that combines child criteria with boolean `AND` or `OR`.
///
/// A composite with one child is equivalent to that child; the parser
/// collapses single-child groups instead of building them.
/// {@endtemplate}
final class CompositeCriterion extends Criterion {
  /// {@template jetleaf_query_composite_criterion_class}
  /// Reflective [Class] handle for [CompositeCriterion].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<CompositeCriterion>()` comparisons and type lookups work without
  /// mirrors.
  ///
  /// ### Example
  /// ```dart
  /// final handle = CompositeCriterion.CLASS;
  /// ```
  /// {@endtemplate}
  static final Class<CompositeCriterion> CLASS = Class<CompositeCriterion>(null, PackageNames.DATA);

  /// {@template jetleaf_query_composite_criterion_is_or}
  /// Whether this node is a disjunction (`OR`) rather than a conjunction.
  ///
  /// `true` joins children with `OR`, `false` with `AND`. Read it through
  /// [isOr] and [isAnd] rather than directly.
  ///
  /// ### See Also
  /// - [isOr]
  /// - [isAnd]
  /// {@endtemplate}
  final bool _isOr;

  /// {@template jetleaf_query_composite_criterion_children}
  /// The ordered child nodes.
  ///
  /// The order determines parameter binding order: [Criterion.getParts]
  /// visits children in this order. The list is unmodifiable when built by the
  /// [CompositeCriterion.and] or [CompositeCriterion.or] factories.
  ///
  /// ### See Also
  /// - [getChildren]
  /// - [Criterion.getParts]
  /// {@endtemplate}
  final List<Criterion> _children;

  /// {@template jetleaf_query_composite_criterion_constructor}
  /// Creates a composite with an explicit operator.
  ///
  /// ### Parameters
  /// - [isOr]: `true` for `OR`, `false` for `AND`.
  /// - [children]: the child nodes, stored by reference.
  ///
  /// Prefer the [CompositeCriterion.and] and [CompositeCriterion.or]
  /// factories, which wrap the list as unmodifiable.
  ///
  /// ### Notes
  /// The children are not copied. Use the [CompositeCriterion.and] or
  /// [CompositeCriterion.or] factory for an unmodifiable list.
  /// {@endtemplate}
  const CompositeCriterion({
    required bool isOr,
    required List<Criterion> children,
  })  : _isOr = isOr,
        _children = children;

  /// {@template jetleaf_query_composite_criterion_and}
  /// Creates an `AND` conjunction of [children].
  ///
  /// ### Parameters
  /// - [children]: the nodes that must all match.
  ///
  /// ### Returns
  /// A composite whose [isAnd] is true. The list is wrapped as unmodifiable.
  /// {@endtemplate}
  factory CompositeCriterion.and(List<Criterion> children) => CompositeCriterion(isOr: false, children: List.unmodifiable(children));

  /// {@template jetleaf_query_composite_criterion_or}
  /// Creates an `OR` disjunction of [children].
  ///
  /// ### Parameters
  /// - [children]: the nodes of which at least one must match.
  ///
  /// ### Returns
  /// A composite with [isOr] true. The list is wrapped as unmodifiable.
  /// {@endtemplate}
  factory CompositeCriterion.or(List<Criterion> children) => CompositeCriterion(isOr: true, children: List.unmodifiable(children));

  /// {@template jetleaf_query_composite_criterion_is_or_method}
  /// Returns `true` if this node is an `OR` disjunction, or `false` for `AND`.
  ///
  /// ### Returns
  /// The operator flag supplied at construction.
  ///
  /// ### See Also
  /// - [isAnd]
  /// - [getChildren]
  /// {@endtemplate}
  bool isOr() => _isOr;

  /// {@template jetleaf_query_composite_criterion_is_and}
  /// Returns `true` if this node is an `AND` conjunction.
  ///
  /// ### Returns
  /// The negation of [isOr].
  ///
  /// ### See Also
  /// - [isOr]
  /// - [getChildren]
  /// {@endtemplate}
  bool isAnd() => !_isOr;

  /// {@template jetleaf_query_composite_criterion_get_children}
  /// Returns the ordered child [Criterion] nodes.
  ///
  /// ### Returns
  /// The list supplied at construction, in order. It is unmodifiable when the
  /// node came from [CompositeCriterion.and] or [CompositeCriterion.or].
  ///
  /// ### Example
  /// ```dart
  /// for (final child in composite.getChildren()) {
  ///   print(child);
  /// }
  /// ```
  /// {@endtemplate}
  List<Criterion> getChildren() => _children;

  @override
  List<Object?> equalizedProperties() => [_isOr, _children];
}

/// {@template jetleaf_part_tree}
/// AST parser and representation of a **derived repository query method name**.
///
/// ### Supported Grammar
/// ```text
/// method     := subject [Distinct]? [(Top|First)[0-9]*]? ('All' | 'By' predicate)? ('OrderBy' order+)?
/// subject    := find | read | get | query | count | exists | delete | remove
/// predicate  := andGroup ('Or' andGroup)* ('AllIgnoreCase')?
/// andGroup   := part ('And' part)*
/// part       := propertyPath operator? ('IgnoreCase')?
/// order      := propertyPath ('Asc' | 'Desc')?
/// ```
///
/// `AllIgnoreCase` is a predicate-wide modifier: it makes every part of the
/// predicate case-insensitive, exactly as if each part ended in `IgnoreCase`.
/// A per-part `IgnoreCase` is still accepted and remains valid when the global
/// modifier is absent.
///
/// ### Contract and invariants
/// - The tree is immutable after parsing.
/// - Exactly one of [isSelect], [isCount], [isExists] and [isDelete] is true.
/// - [getParts] is in parameter binding order, and [getParameterCount] is the
///   sum of its parts' parameter counts.
/// - Every property path is validated against the entity metadata during
///   parsing; an unknown property is an error, not an empty condition.
///
/// ### Usage Example
/// ```dart
/// final tree = PartTree.parse(
///   'findTop5ByAgeGreaterThanEqualAndActiveTrueOrderByCreatedAtDesc',
///   metadata: userMetadata,
/// );
/// print(tree.getLimit()); // 5
/// print(tree.getParameterCount()); // 1
/// ```
///
/// ### See Also
/// - [Part]
/// - [PartOperator]
/// - [PartSubject]
/// - [Criterion]
/// {@endtemplate}
final class PartTree with EqualsAndHashCode {
  /// {@template jetleaf_query_part_tree_class}
  /// Reflective [Class] handle for [PartTree].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<PartTree>()` comparisons and type lookups work without mirrors.
  ///
  /// ### See Also
  /// - [Class] for the metadata API this handle belongs to.
  /// {@endtemplate}
  static final Class<PartTree> CLASS = Class<PartTree>(null, PackageNames.DATA);

  /// {@template jetleaf_query_part_tree_subject}
  /// The verb that decides the query's result kind.
  ///
  /// It is parsed from the method-name prefix and drives [isCount],
  /// [isExists], [isDelete] and [isSelect]. Access it through [getSubject].
  ///
  /// Exactly one result kind is active, so it fully classifies the query.
  ///
  /// ### See Also
  /// - [getSubject]
  /// - [PartSubject]
  /// {@endtemplate}
  final PartSubject _subject;

  /// {@template jetleaf_query_part_tree_distinct}
  /// Whether `Distinct` was present in the method name.
  ///
  /// When true the query should remove duplicate rows. It has no effect on
  /// delete queries. Access it through [isDistinct].
  ///
  /// ### See Also
  /// - [isDistinct]
  /// {@endtemplate}
  final bool _distinct;

  /// {@template jetleaf_query_part_tree_limit}
  /// The `Top`/`First` row limit, or `null` when unbounded.
  ///
  /// `Top`/`First` without digits stores `1`. Access it through [getLimit].
  ///
  /// It is applied independently of any [Pageable] the method also accepts.
  ///
  /// ### See Also
  /// - [getLimit]
  /// {@endtemplate}
  final int? _limit;

  /// {@template jetleaf_query_part_tree_predicate}
  /// The root predicate, or `null` for a predicate-free method.
  ///
  /// It is an `OR` of `AND` groups when both connectives are used. Flatten it
  /// with [getParts]. Access it through [getPredicate].
  ///
  /// ### See Also
  /// - [getPredicate]
  /// - [getParts]
  /// {@endtemplate}
  final Criterion? _predicate;

  /// {@template jetleaf_query_part_tree_sort}
  /// The ordering extracted from `OrderBy`.
  ///
  /// `Sort.UNSORTED` when the method has no `OrderBy`. The first order is the
  /// primary key. Access it through [getSort].
  ///
  /// ### See Also
  /// - [getSort]
  /// - [Sort]
  /// {@endtemplate}
  final Sort _sort;

  /// {@template jetleaf_query_part_tree_constructor}
  /// Creates a parsed tree.
  ///
  /// Normally produced by [parse]; construct it directly only when you are
  /// building a tree yourself.
  ///
  /// ### Parameters
  /// - [subject]: the query verb.
  /// - [distinct]: whether duplicate rows are removed.
  /// - [predicate]: the root criterion, or `null` for no condition.
  /// - [sort]: the ordering; use `Sort.UNSORTED` when there is none.
  /// - [limit]: an optional maximum row count.
  ///
  /// {@macro jetleaf_part_tree}
  /// {@endtemplate}
  const PartTree({
    required PartSubject subject,
    required bool distinct,
    required Criterion? predicate,
    required Sort sort,
    int? limit,
  })  : _subject = subject,
        _distinct = distinct,
        _predicate = predicate,
        _sort = sort,
        _limit = limit;

  /// {@template jetleaf_query_part_tree_get_subject}
  /// Returns the [PartSubject] verb of this query.
  ///
  /// ### Returns
  /// The subject parsed from the method-name prefix.
  ///
  /// ### Notes
  /// The subject determines whether the query selects entities, counts them,
  /// probes for existence or deletes them. Use [isSelect], [isCount],
  /// [isExists] or [isDelete] instead of comparing the enum yourself.
  ///
  /// ### Example
  /// ```dart
  /// final tree = PartTree.parse('countByActiveTrue', metadata: userMetadata);
  /// print(tree.getSubject()); // PartSubject.count
  /// ```
  /// {@endtemplate}
  PartSubject getSubject() => _subject;

  /// {@template jetleaf_query_part_tree_is_distinct}
  /// Returns `true` if `Distinct` was specified in the method name.
  ///
  /// ### Returns
  /// `true` when the query should deduplicate its rows.
  ///
  /// ### Notes
  /// `Distinct` must follow the subject (and precedes `Top`/`First`). It has
  /// no effect on delete queries, where duplicates do not exist.
  ///
  /// The dialect renders it as `SELECT DISTINCT` for SQL, or a deduplicating
  /// document query. It applies to the projected rows, so it interacts with
  /// the select column list, not with the predicate.
  /// {@endtemplate}
  bool isDistinct() => _distinct;

  /// {@template jetleaf_query_part_tree_get_limit}
  /// Returns the `Top`/`First` row limit, if specified.
  ///
  /// ### Returns
  /// The positive limit, or `null` when the method had no `Top`/`First`.
  /// `Top`/`First` without a number yields `1`.
  ///
  /// ### Notes
  /// The limit is independent of any [Pageable] the method may also accept.
  /// Apply it as the statement's row cap; a `null` result means unbounded.
  ///
  /// ### Example
  /// ```dart
  /// final tree = PartTree.parse('findTop5ByActiveTrue', metadata: userMetadata);
  /// print(tree.getLimit()); // 5
  /// ```
  /// {@endtemplate}
  int? getLimit() => _limit;

  /// {@template jetleaf_query_part_tree_get_predicate}
  /// Returns the root [Criterion] predicate tree, or `null` when unconditional.
  ///
  /// ### Returns
  /// The parsed predicate. It is `null` for methods without a `By` clause and
  /// for `...All` forms.
  ///
  /// ### Notes
  /// The tree preserves grouping: an `OR` node contains `AND` groups. Use
  /// [getParts] when you only need the flat list of leaves in binding order.
  ///
  /// ### See Also
  /// - [Criterion] and [PartCriterion].
  /// {@endtemplate}
  Criterion? getPredicate() => _predicate;

  /// {@template jetleaf_query_part_tree_get_sort}
  /// Returns the [Sort] specification extracted from `OrderBy`.
  ///
  /// ### Returns
  /// The parsed ordering, or `Sort.UNSORTED` when there was no `OrderBy`.
  ///
  /// ### Notes
  /// A [Sort] is an ordered list of [SortOrder]s - property, direction and an
  /// optional ignore-case flag. The first order is the primary key. The order
  /// comes from `OrderBy` clauses written consecutively; `And` is not accepted
  /// between them.
  /// {@endtemplate}
  Sort getSort() => _sort;

  /// {@template jetleaf_query_part_tree_get_parameter_count}
  /// Returns the total number of method arguments consumed by [getPredicate].
  ///
  /// ### Returns
  /// The sum of every part's parameter count (`Between` counts two, `In` one,
  /// and so on), or `0` when there is no predicate.
  ///
  /// ### Notes
  /// It counts predicate parameters only. A [Pageable] or [Sort] argument is
  /// not counted, so the full method arity may be larger.
  ///
  /// ### Example
  /// ```dart
  /// // findByAgeBetween(int min, int max)
  /// final tree = PartTree.parse('findByAgeBetween', metadata: userMetadata);
  /// print(tree.getParameterCount()); // 2
  /// ```
  /// {@endtemplate}
  int getParameterCount() => _predicate?.getParts().fold<int>(
    0,
    (sum, part) => sum + part.getParameterCount(),
  ) ?? 0;

  /// {@template jetleaf_query_part_tree_is_count}
  /// Returns `true` if this is a `count` query.
  ///
  /// ### Returns
  /// `true` when the subject is `count`.
  ///
  /// ### Notes
  /// A count query returns a number, not entities, regardless of the predicate
  /// or ordering.
  ///
  /// ### See Also
  /// - [isExists] and [isSelect] for the other result kinds.
  /// {@endtemplate}
  bool isCount() => _subject.isCount();

  /// {@template jetleaf_query_part_tree_is_exists}
  /// Returns `true` if this is an `exists` query.
  ///
  /// ### Returns
  /// `true` when the subject is `exists`.
  ///
  /// ### Notes
  /// An existence probe asks only whether at least one row matches, so the
  /// execution layer can use a limited select instead of loading the rows. The
  /// proxy maps it to a boolean.
  /// {@endtemplate}
  bool isExists() => _subject.isExists();

  /// {@template jetleaf_query_part_tree_is_delete}
  /// Returns `true` if this is a `delete`/`remove` query.
  ///
  /// ### Returns
  /// `true` when the subject is `delete` or `remove`.
  ///
  /// ### Notes
  /// Both `delete` and `remove` mean the same thing: matching rows are removed
  /// and the affected count is returned. Ordering and paging do not apply.
  /// {@endtemplate}
  bool isDelete() => _subject.isDelete();

  /// {@template jetleaf_query_part_tree_is_select}
  /// Returns `true` if this is a `select` query.
  ///
  /// ### Returns
  /// `true` for `find`, `read`, `get` and `query`; `false` for count, exists and
  /// delete.
  ///
  /// ### Notes
  /// It is the negation of the other three, so exactly one of
  /// [isSelect], [isCount], [isExists] and [isDelete] is true.
  /// {@endtemplate}
  bool isSelect() => _subject.isSelect();

  /// {@template jetleaf_query_part_tree_get_parts}
  /// Returns the flattened list of leaf [Part]s in parameter binding order.
  ///
  /// ### Returns
  /// A new list, empty when there is no predicate. Its order matches the
  /// method's argument order and is the same order [getParameterCount] sums
  /// over.
  ///
  /// ### Notes
  /// The list is a snapshot: mutating it does not change the tree.
  ///
  /// ### Example
  /// ```dart
  /// for (final part in tree.getParts()) {
  ///   print('${part.getProperty()} ${part.getOperator().getKeyword()}');
  /// }
  /// ```
  /// {@endtemplate}
  List<Part> getParts() => _predicate?.getParts().toList() ?? const [];

  @override
  List<Object?> equalizedProperties() => [
    _subject,
    _distinct,
    _predicate,
    _sort,
    _limit,
  ];

  // ---------------------------------------------------------------------------
  // Parser Implementation
  // ---------------------------------------------------------------------------

  /// {@template jetleaf_query_part_tree_parse}
  /// Parses [methodName] into a [PartTree] validated against [metadata].
  ///
  /// ### Parameters
  /// - [methodName]: the repository method name, such as
  ///   `findTop5ByAgeGreaterThanEqualAndActiveTrueOrderByCreatedAtDesc`.
  /// - [metadata]: the entity metadata used to resolve property names.
  /// - [metadataRegistry]: resolves nested relationship targets. Defaults to
  ///   [DefaultEntityMetadataRegistry.instance].
  /// - [metadataResolver]: an optional name-based resolver for relationship
  ///   targets, preferred over [metadataRegistry] when the relationship
  ///   records a target entity name.
  ///
  /// ### Returns
  /// The parsed tree, with subject, distinct flag, limit, predicate and sort.
  ///
  /// ### Throws
  /// [QueryDerivationException] when the name does not start with a known
  /// subject, lacks `By` where a predicate is expected, has an empty or
  /// dangling `And`/`Or`, names an unknown property, or navigates through a
  /// non-relationship.
  ///
  /// ### Parsing rules
  /// - The subject is matched by longest keyword first, so a longer keyword
  ///   wins if several share a prefix.
  /// - `All` and `AllOrderBy` are accepted as a predicate-free convention.
  /// - `Distinct` and `Top`/`First` follow the subject; a `Top`/`First` limit
  ///   must be positive.
  /// - `And`/`Or` split predicates only when followed by an uppercase letter
  ///   or the end of the name, so a property containing `And` followed by a
  ///   lowercase letter is not split.
  /// - `And` binds more tightly than `Or`.
  /// - `OrderBy` takes consecutive property names with optional `Asc`/`Desc`
  ///   (default ascending). It does not accept `And` between orders, and
  ///   ordering paths nest at most four relationships deep.
  /// - Property matching is case-insensitive and ignores underscores, and
  ///   longer property names win over shorter prefixes.
  /// {@endtemplate}
  static PartTree parse(String methodName, {
    required EntityMetadata<dynamic> metadata,
    EntityMetadataRegistry? metadataRegistry,
    EntityMetadata<dynamic> Function(String name)? metadataResolver,
  }) {
    final registry = metadataRegistry ?? DefaultEntityMetadataRegistry.instance;
    var remaining = methodName;

    // 1. Subject prefix
    PartSubject? subject;
    for (final candidate in _subjectsByDescendingLength) {
      if (remaining.startsWith(candidate.keyword)) {
        subject = candidate.subject;
        remaining = remaining.substring(candidate.keyword.length);
        break;
      }
    }

    if (subject == null) {
      throw QueryDerivationException(
        'Method "$methodName" does not start with a recognized subject '
        '(find/read/get/query/count/exists/delete/remove)',
        methodName: methodName,
      );
    }

    // 1.5. Conventional `...All` no-predicate form
    if (remaining == 'All') {
      remaining = '';
    } else if (remaining.startsWith('AllOrderBy')) {
      remaining = remaining.substring('All'.length);
    }

    // 2. Optional Distinct
    var distinct = false;
    if (remaining.startsWith('Distinct')) {
      distinct = true;
      remaining = remaining.substring('Distinct'.length);
    }

    // 3. Optional TopN / FirstN
    int? limit;
    for (final prefix in const ['Top', 'First']) {
      if (remaining.startsWith(prefix)) {
        var rest = remaining.substring(prefix.length);
        final digits = _leadingDigits(rest);
        if (digits != null) {
          limit = int.parse(digits);
          rest = rest.substring(digits.length);
          if (limit <= 0) {
            throw QueryDerivationException(
              'Method "$methodName" — $prefix limit must be positive',
              methodName: methodName,
            );
          }
        } else {
          limit = 1;
        }

        remaining = rest;
        break;
      }
    }

    // 4. Split OrderBy
    var predicateSource = '';
    var orderBySource = '';

    final orderByIndex = remaining.indexOf('OrderBy');
    if (orderByIndex >= 0) {
      predicateSource = remaining.substring(0, orderByIndex);
      orderBySource = remaining.substring(orderByIndex + 'OrderBy'.length);
    } else {
      predicateSource = remaining;
    }

    // 4.5. Predicate-wide `AllIgnoreCase` modifier. It applies to every part,
    // so it is stripped before the predicate is split and remembered as a flag.
    var allIgnoreCase = false;
    if (predicateSource.endsWith('AllIgnoreCase')) {
      allIgnoreCase = true;
      predicateSource = predicateSource.substring(
        0,
        predicateSource.length - 'AllIgnoreCase'.length,
      );
    }

    // 5. "By" separator
    String? segmentSource;
    if (predicateSource.isEmpty) {
      segmentSource = null;
    } else if (predicateSource.startsWith('By')) {
      segmentSource = predicateSource.substring('By'.length);
      if (segmentSource.isEmpty) {
        if (orderByIndex >= 0) {
          segmentSource = null;
        } else {
          throw QueryDerivationException(
            'Method "$methodName" — expected at least one property after "By"',
            methodName: methodName,
          );
        }
      }
    } else {
      throw QueryDerivationException(
        'Method "$methodName" — expected "By" after the '
        '${distinct ? 'distinct ' : ''}${limit != null ? 'top/first ' : ''}'
        'subject, found "$predicateSource"',
        methodName: methodName,
      );
    }

    // 6. Parse predicate
    final predicate = segmentSource == null || segmentSource.isEmpty
        ? null
        : _parsePredicate(segmentSource, metadata, methodName, registry, metadataResolver, allIgnoreCase);

    // 7. Parse ordering
    final sort = _parseOrderBy(orderBySource, metadata, methodName, registry, metadataResolver);

    return PartTree(
      subject: subject,
      distinct: distinct,
      predicate: predicate,
      sort: sort,
      limit: limit,
    );
  }

  /// {@template jetleaf_query_part_tree_parse_predicate}
  /// Parses the predicate source into a criterion tree.
  ///
  /// Splits on `And`/`Or` connectives, groups each `And` run under one parent,
  /// and returns `null` when the source is empty. A single group is returned
  /// as is; several become an `OR` composite. Throws on leading, doubled or
  /// dangling connectives.
  ///
  /// ### Parameters
  /// - [source]: the predicate text between `By` and `OrderBy`.
  /// - [metadata]: the root entity metadata.
  /// - [methodName]: used in error messages.
  /// - [registry]: resolves relationship targets.
  /// - [metadataResolver]: optional name-based resolver passed to path
  ///   resolution.
  /// - [allIgnoreCase]: whether a trailing `AllIgnoreCase` made every part
  ///   case-insensitive.
  ///
  /// ### Returns
  /// The root node, or `null` when the source is empty.
  ///
  /// ### Throws
  /// [QueryDerivationException] on a leading, doubled or dangling connective,
  /// or when a segment cannot be parsed.
  /// {@endtemplate}
  static Criterion? _parsePredicate(
    String source,
    EntityMetadata<dynamic> metadata,
    String methodName,
    EntityMetadataRegistry registry,
    EntityMetadata<dynamic> Function(String name)? metadataResolver,
    bool allIgnoreCase,
  ) {
    final tokens = <String>[];
    final buffer = StringBuffer();
    var i = 0;

    while (i < source.length) {
      final matched = _matchConnectiveAt(source, i);
      if (matched != null) {
        if (buffer.isNotEmpty) {
          tokens.add(buffer.toString());
          buffer.clear();
        }
        tokens.add(matched);
        i += matched.length;
        continue;
      }
      buffer.write(source[i]);
      i++;
    }

    if (buffer.isNotEmpty) {
      tokens.add(buffer.toString());
    }

    final orChildren = <Criterion>[];
    final andChildren = <Criterion>[];

    void flushAnd() {
      if (andChildren.isEmpty) return;
      orChildren.add(
        andChildren.length == 1
            ? andChildren.first
            : CompositeCriterion.and(andChildren),
      );
      andChildren.clear();
    }

    var lastWasConnective = false;
    for (final token in tokens) {
      if (token == 'And' || token == 'Or') {
        if ((andChildren.isEmpty && orChildren.isEmpty) || lastWasConnective) {
          throw QueryDerivationException(
            'Unexpected "$token" in predicate of "$methodName"',
            methodName: methodName,
          );
        }
        lastWasConnective = true;
        if (token == 'Or') {
          flushAnd();
        }
        continue;
      }

      lastWasConnective = false;
      final part = _parseSegment(token, metadata, methodName, registry, metadataResolver, allIgnoreCase);
      andChildren.add(PartCriterion(part));
    }

    if (lastWasConnective) {
      throw QueryDerivationException(
        'Predicate of "$methodName" ends with a dangling And/Or',
        methodName: methodName,
      );
    }

    flushAnd();

    if (orChildren.isEmpty) return null;
    return orChildren.length == 1
        ? orChildren.first
        : CompositeCriterion.or(orChildren);
  }

  /// {@template jetleaf_query_part_tree_parse_segment}
  /// Parses one predicate segment into a [Part].
  ///
  /// Strips a trailing `IgnoreCase`, then matches the longest operator keyword
  /// as a suffix (defaulting to equality), resolves the remaining text as a
  /// property path, and validates that `IgnoreCase` (explicit or inherited
  /// from `AllIgnoreCase`) is only used with like-family, equality, inequality
  /// or regex operators.
  ///
  /// ### Parameters
  /// - [segment]: one predicate token, such as `AgeGreaterThan`.
  /// - [metadata]: the root entity metadata.
  /// - [methodName]: used in error messages.
  /// - [registry]: resolves relationship targets.
  /// - [metadataResolver]: optional name-based resolver passed to path
  ///   resolution.
  /// - [allIgnoreCase]: whether `AllIgnoreCase` applies case-insensitivity to
  ///   every part.
  ///
  /// ### Returns
  /// A [Part] with the resolved path, operator and `IgnoreCase` flag.
  ///
  /// ### Throws
  /// [QueryDerivationException] for an empty segment, a bare `IgnoreCase`, an
  /// unsupported `IgnoreCase` operator, or an unresolvable property.
  /// {@endtemplate}
  static Part _parseSegment(
    String segment,
    EntityMetadata<dynamic> metadata,
    String methodName,
    EntityMetadataRegistry registry,
    EntityMetadata<dynamic> Function(String name)? metadataResolver,
    bool allIgnoreCase,
  ) {
    if (segment.isEmpty) {
      throw QueryDerivationException(
        'Empty predicate segment in "$methodName"',
        methodName: methodName,
      );
    }

    var remaining = segment;

    var ignoreCase = allIgnoreCase;
    if (remaining.endsWith('IgnoreCase')) {
      ignoreCase = true;
      remaining = remaining.substring(0, remaining.length - 'IgnoreCase'.length);
      if (remaining.isEmpty) {
        throw QueryDerivationException(
          '"IgnoreCase" without a property in "$methodName"',
          methodName: methodName,
        );
      }
    }

    for (final candidate in PartOperator.byDescendingKeywordLength) {
      if (remaining.endsWith(candidate.keyword)) {
        final property =
            remaining.substring(0, remaining.length - candidate.keyword.length);
        if (property.isEmpty) {
          continue;
        }

        final operator = candidate.operator;
        if (ignoreCase &&
            !operator.isLikeFamily() &&
            operator != PartOperator.equals &&
            operator != PartOperator.notEquals &&
            operator != PartOperator.matches) {
          throw QueryDerivationException(
            '"IgnoreCase"/"AllIgnoreCase" is only supported on string '
            'comparison operators, not ${operator.getKeyword()} in '
            '"$methodName"',
            methodName: methodName,
          );
        }

        final resolved =
            _resolvePropertyPath(property, metadata, methodName, registry, metadataResolver);
        return Part(
          property: resolved,
          operator: operator,
          ignoreCase: ignoreCase,
        );
      }
    }

    final resolved = _resolvePropertyPath(remaining, metadata, methodName, registry, metadataResolver);
    return Part(
      property: resolved,
      operator: PartOperator.equals,
      ignoreCase: ignoreCase,
    );
  }

  /// {@template jetleaf_query_part_tree_resolve_property_path}
  /// Resolves a raw property path against [metadata], returning a dotted path.
  ///
  /// At each level it tries the longest normalized property or relationship
  /// name that prefixes the remaining text. After a relationship it continues
  /// on the target entity's metadata; a non-relationship segment must be the
  /// last one. Throws when a fragment matches nothing or a relationship target
  /// cannot be resolved.
  ///
  /// ### Parameters
  /// - [raw]: the property text, possibly spanning relationships.
  /// - [metadata]: the starting entity metadata.
  /// - [methodName]: used in error messages.
  /// - [registry]: resolves relationship targets.
  /// - [metadataResolver]: optional name-based resolver for relationship
  ///   targets.
  ///
  /// ### Returns
  /// The dotted property path.
  ///
  /// ### Throws
  /// [QueryDerivationException] when a fragment matches nothing or a path is
  /// not navigable.
  /// {@endtemplate}
  static String _resolvePropertyPath(
    String raw,
    EntityMetadata<dynamic> metadata,
    String methodName,
    EntityMetadataRegistry registry,
    EntityMetadata<dynamic> Function(String name)? metadataResolver,
  ) {
    final path = <String>[];
    var current = metadata;
    var remaining = raw;

    while (remaining.isNotEmpty) {
      final candidates = <_PropertyCandidate>[];
      for (final column in current.getColumns()) {
        candidates.add(
          _PropertyCandidate(
            name: column.getProperty(),
            normalized: _normalize(column.getProperty()),
            isRelationship: false,
          ),
        );
      }

      for (final relationship in current.getRelationships()) {
        candidates.add(
          _PropertyCandidate(
            name: relationship.getProperty(),
            normalized: _normalize(relationship.getProperty()),
            isRelationship: true,
          ),
        );
      }

      candidates.sort((a, b) => b.normalized.length.compareTo(a.normalized.length));

      _PropertyCandidate? matched;
      final remainingNormalized = _normalize(remaining);
      for (final candidate in candidates) {
        if (remainingNormalized.startsWith(candidate.normalized)) {
          matched = candidate;
          break;
        }
      }

      if (matched == null) {
        final fragment = remaining.length <= 32 ? remaining : remaining.substring(0, 32);
        throw QueryDerivationException(
          'No property "$fragment" on ${current.getSimpleName()} (parsing "$methodName")',
          methodName: methodName,
        );
      }

      path.add(matched.name);
      remaining = _consumeRaw(remaining, matched.normalized.length);

      if (remaining.isNotEmpty) {
        if (!matched.isRelationship) {
          throw QueryDerivationException(
            'Property "${matched.name}" on ${current.getSimpleName()} is not navigable — cannot continue path "$raw"',
            methodName: methodName,
          );
        }

        final relationship = current.getRelationshipByProperty(matched.name);
        try {
          current = _resolveTargetMetadata(relationship!, registry, metadataResolver);
        } on Object catch (error) {
          throw QueryDerivationException(
            'Cannot resolve relationship "${matched.name}" (target ${relationship!.getTargetEntity()}): $error',
            methodName: methodName,
          );
        }
      }
    }

    return path.join('.');
  }

  /// {@template jetleaf_query_part_tree_resolve_target_metadata}
  /// Resolves the metadata of a relationship target.
  ///
  /// Prefers the name recorded on [relationship] when the caller supplied a
  /// [metadataResolver]; otherwise falls back to the runtime [Type] through
  /// [registry]. Build-time tooling uses the name path because analyzed
  /// entities have no runtime [Type].
  ///
  /// ### Parameters
  /// - [relationship]: the relationship whose target is resolved.
  /// - [registry]: the runtime registry used when no resolver is available.
  /// - [metadataResolver]: optional name-based resolver for build-time use.
  ///
  /// ### Returns
  /// The target entity metadata.
  /// {@endtemplate}
  static EntityMetadata<dynamic> _resolveTargetMetadata(
    RelationshipMetadata relationship,
    EntityMetadataRegistry registry,
    EntityMetadata<dynamic> Function(String name)? metadataResolver,
  ) {
    final targetName = relationship.getTargetEntityName();
    if (targetName != null && metadataResolver != null) {
      return metadataResolver(targetName);
    }
    return registry.getForType(relationship.getTargetEntity());
  }

  /// {@template jetleaf_query_part_tree_normalize}
  /// Normalizes a name for matching.
  ///
  /// Lowercases the value and removes underscores. Hyphens are deliberately
  /// left in the normalized form, even though [_consumeRaw] treats them as
  /// separators.
  ///
  /// ### Parameters
  /// - [value]: the property or fragment name.
  ///
  /// ### Returns
  /// The lowercase, underscore-free form.
  /// {@endtemplate}
  static String _normalize(String value) => value.toLowerCase().replaceAll('_', '');

  /// {@template jetleaf_query_part_tree_consume_raw}
  /// Consumes [normalizedLength] non-separator characters from [raw].
  ///
  /// Underscores and hyphens are skipped without counting toward the length,
  /// so a normalized match maps back to the original text. Returns the
  /// unconsumed remainder.
  ///
  /// ### Parameters
  /// - [raw]: the remaining original text.
  /// - [normalizedLength]: how many non-separator characters to skip.
  ///
  /// ### Returns
  /// The text after the consumed prefix.
  /// {@endtemplate}
  static String _consumeRaw(String raw, int normalizedLength) {
    var consumed = 0;
    var normalized = 0;

    while (consumed < raw.length && normalized < normalizedLength) {
      final char = raw[consumed];
      if (char != '_' && char != '-') {
        normalized++;
      }
      consumed++;
    }

    return raw.substring(consumed);
  }

  /// {@template jetleaf_query_part_tree_parse_order_by}
  /// Parses the `OrderBy` source into a [Sort].
  ///
  /// Repeatedly resolves a leading property path, then an optional `Desc` or
  /// `Asc` (default ascending). Returns `Sort.UNSORTED` for empty input.
  ///
  /// ### Parameters
  /// - [source]: the text after `OrderBy`.
  /// - [metadata]: the root entity metadata.
  /// - [methodName]: used in error messages.
  /// - [registry]: resolves relationship targets.
  /// - [metadataResolver]: optional name-based resolver for relationship
  ///   targets.
  ///
  /// ### Returns
  /// A [Sort] with one [SortOrder] per resolved property and direction.
  ///
  /// ### Throws
  /// [QueryDerivationException] when a leading property cannot be resolved.
  /// {@endtemplate}
  static Sort _parseOrderBy(
    String source,
    EntityMetadata<dynamic> metadata,
    String methodName,
    EntityMetadataRegistry registry,
    EntityMetadata<dynamic> Function(String name)? metadataResolver,
  ) {
    if (source.isEmpty) {
      return Sort.UNSORTED;
    }

    final orders = <SortOrder>[];
    var remaining = source;

    while (remaining.isNotEmpty) {
      final resolution = _resolveLeadingPath(remaining, metadata, methodName, registry, metadataResolver);
      remaining = remaining.substring(resolution.consumed);

      var direction = SortDirection.ASC;
      if (remaining.startsWith('Desc')) {
        direction = SortDirection.DESC;
        remaining = remaining.substring('Desc'.length);
      } else if (remaining.startsWith('Asc')) {
        remaining = remaining.substring('Asc'.length);
      }

      orders.add(SortOrder(resolution.path, direction: direction));
    }

    return Sort.by(orders);
  }

  /// {@template jetleaf_query_part_tree_resolve_leading_path}
  /// Resolves the longest property path at the start of [source].
  ///
  /// Walks relationships up to [_maxNestingDepth] segments, accumulating the
  /// consumed character count. Stops at a non-relationship, an unresolvable
  /// target or the depth limit.
  ///
  /// ### Parameters
  /// - [source]: the remaining `OrderBy` text.
  /// - [metadata]: the starting entity metadata.
  /// - [methodName]: used in error messages.
  /// - [registry]: resolves relationship targets.
  /// - [metadataResolver]: optional name-based resolver for build-time use.
  ///
  /// ### Returns
  /// A record with the dotted `path` and the number of characters `consumed`.
  ///
  /// ### Throws
  /// [QueryDerivationException] when no property matches at the first level.
  /// {@endtemplate}
  static ({String path, int consumed}) _resolveLeadingPath(
    String source,
    EntityMetadata<dynamic> metadata,
    String methodName,
    EntityMetadataRegistry registry,
    EntityMetadata<dynamic> Function(String name)? metadataResolver,
  ) {
    var current = metadata;
    var remaining = source;
    var consumed = 0;
    final segments = <String>[];

    while (true) {
      if (segments.length >= _maxNestingDepth) {
        break;
      }

      final candidates = <_PropertyCandidate>[];
      for (final column in current.getColumns()) {
        candidates.add(
          _PropertyCandidate(
            name: column.getProperty(),
            normalized: _normalize(column.getProperty()),
            isRelationship: false,
          ),
        );
      }

      for (final relationship in current.getRelationships()) {
        candidates.add(
          _PropertyCandidate(
            name: relationship.getProperty(),
            normalized: _normalize(relationship.getProperty()),
            isRelationship: true,
          ),
        );
      }

      candidates.sort((a, b) => b.normalized.length.compareTo(a.normalized.length));

      final remainingNormalized = _normalize(remaining);
      _PropertyCandidate? matched;
      for (final candidate in candidates) {
        if (remainingNormalized.startsWith(candidate.normalized)) {
          matched = candidate;
          break;
        }
      }

      if (matched == null) {
        break;
      }

      segments.add(matched.name);
      final taken = _consumeRaw(remaining, matched.normalized.length);
      consumed += remaining.length - taken.length;
      remaining = taken;

      if (remaining.isEmpty || !matched.isRelationship) {
        break;
      }

      final relationship = current.getRelationshipByProperty(matched.name);
      if (relationship == null) {
        break;
      }

      try {
        current = _resolveTargetMetadata(relationship, registry, metadataResolver);
      } catch (_) {
        break;
      }
    }

    if (segments.isEmpty) {
      throw QueryDerivationException(
        'No property found at "$source" on ${metadata.getSimpleName()} (OrderBy clause of "$methodName")',
        methodName: methodName,
      );
    }

    return (path: segments.join('.'), consumed: consumed);
  }

  /// {@template jetleaf_query_part_tree_max_nesting_depth}
  /// Maximum relationship depth for one `OrderBy` path.
  ///
  /// A guard against pathological names: a deeper path is truncated at four
  /// relationship segments rather than followed further.
  ///
  /// ### See Also
  /// - [_resolveLeadingPath]
  /// {@endtemplate}
  static const int _maxNestingDepth = 4;

  /// {@template jetleaf_query_part_tree_leading_digits}
  /// Returns the leading ASCII digit run of [value].
  ///
  /// ### Parameters
  /// - [value]: the text after a `Top`/`First` keyword.
  ///
  /// ### Returns
  /// The digits, or `null` when the text does not start with a digit (which
  /// means an implicit limit of one).
  ///
  /// ### Example
  /// ```dart
  /// _leadingDigits('5ByAge'); // '5'
  /// _leadingDigits('ByAge');  // null
  /// ```
  /// {@endtemplate}
  static String? _leadingDigits(String value) {
    var end = 0;
    while (end < value.length && _isDigitCode(value.codeUnitAt(end))) {
      end++;
    }
    return end == 0 ? null : value.substring(0, end);
  }

  /// {@template jetleaf_query_part_tree_is_digit_code}
  /// Whether [unit] is an ASCII digit code unit.
  ///
  /// ### Parameters
  /// - [unit]: a UTF-16 code unit.
  ///
  /// ### Returns
  /// `true` for `0`-`9` (48-57).
  ///
  /// ### Example
  /// ```dart
  /// _isDigitCode(0x35); // true  ('5')
  /// _isDigitCode(0x41); // false ('A')
  /// ```
  /// {@endtemplate}
  static bool _isDigitCode(int unit) => unit >= 48 && unit <= 57;

  /// {@template jetleaf_query_part_tree_match_connective_at}
  /// Matches `And`/`Or` at [index] when it is a real connective.
  ///
  /// A connective must be followed by an uppercase letter or the end of
  /// [source], so `And` inside a property name like `Candy` is not split.
  ///
  /// ### Returns
  /// The connective (`And` or `Or`), or `null` when none matches.
  ///
  /// ### Parameters
  /// - [source]: the text being tokenized.
  /// - [index]: where a connective may start.
  /// {@endtemplate}
  static String? _matchConnectiveAt(String source, int index) {
    for (final connective in const ['And', 'Or']) {
      if (source.startsWith(connective, index)) {
        final afterIndex = index + connective.length;
        final after = afterIndex >= source.length ? null : source[afterIndex];
        if (after == null || _isUpper(after)) {
          return connective;
        }
      }
    }
    return null;
  }

  /// {@template jetleaf_query_part_tree_is_upper}
  /// Whether [c] is an uppercase letter.
  ///
  /// ### Parameters
  /// - [c]: a single character.
  ///
  /// ### Returns
  /// `true` when the character equals its uppercase form and differs from its
  /// lowercase form. Characters without case return `false`.
  ///
  /// ### Example
  /// ```dart
  /// _isUpper('A'); // true
  /// _isUpper('a'); // false
  /// _isUpper('1'); // false
  /// ```
  /// {@endtemplate}
  static bool _isUpper(String c) => c == c.toUpperCase() && c != c.toLowerCase();

  /// {@template jetleaf_query_part_tree_subjects_by_descending_length}
  /// Subject keywords sorted longest-first, so the longest prefix wins.
  ///
  /// Built once from every [PartSubject] keyword and made unmodifiable.
  /// [parse] scans it in order and stops at the first match.
  ///
  /// ### Notes
  /// The list is unmodifiable and built once.
  /// {@endtemplate}
  static final List<_SubjectCandidate> _subjectsByDescendingLength =
      List<_SubjectCandidate>.unmodifiable(
    [
      const _SubjectCandidate('exists', PartSubject.exists),
      const _SubjectCandidate('delete', PartSubject.delete),
      const _SubjectCandidate('remove', PartSubject.remove),
      const _SubjectCandidate('count', PartSubject.count),
      const _SubjectCandidate('query', PartSubject.query),
      const _SubjectCandidate('find', PartSubject.find),
      const _SubjectCandidate('read', PartSubject.read),
      const _SubjectCandidate('get', PartSubject.get),
    ]..sort((a, b) => b.keyword.length.compareTo(a.keyword.length)),
  );
}

/// {@template jetleaf_query_property_candidate}
/// A column or relationship considered while resolving a property path.
///
/// Candidates are collected per metadata level, then sorted by descending
/// normalized length so the longest match consumes the most text.
///
/// It is a private helper of [PartTree] and is never exposed to callers.
/// {@endtemplate}
final class _PropertyCandidate {
  /// {@template jetleaf_query_property_candidate_name}
  /// The Dart property name as declared.
  ///
  /// It is what the resolved dotted path is built from and what is used to
  /// look up a relationship's target.
  ///
  /// ### See Also
  /// - [normalized]
  /// {@endtemplate}
  final String name;

  /// {@template jetleaf_query_property_candidate_normalized}
  /// The lowercased name with underscores removed, used for prefix matching.
  ///
  /// Matching is a `startsWith` against the normalized remainder, so a longer
  /// normalized name wins over a shorter one.
  ///
  /// ### See Also
  /// - [name]
  /// {@endtemplate}
  final String normalized;

  /// {@template jetleaf_query_property_candidate_is_relationship}
  /// Whether the property is a relationship (and can be navigated through).
  ///
  /// When false, the property must be the last segment of a path.
  ///
  /// ### See Also
  /// - [_resolvePropertyPath]
  /// {@endtemplate}
  final bool isRelationship;

  /// {@template jetleaf_query_property_candidate_constructor}
  /// Creates a candidate.
  ///
  /// ### Parameters
  /// - [name]: the declared property name.
  /// - [normalized]: the matching form.
  /// - [isRelationship]: whether navigation may continue through it.
  /// {@endtemplate}
  const _PropertyCandidate({
    required this.name,
    required this.normalized,
    required this.isRelationship,
  });
}

/// {@template jetleaf_query_subject_candidate}
/// A subject keyword paired with its enum value.
///
/// Used only by the sorted lookup table in [PartTree], where entries are
/// ordered by descending keyword length so the longest prefix matches first.
///
/// It is a private helper and is never exposed to callers.
/// {@endtemplate}
final class _SubjectCandidate {
  /// {@template jetleaf_query_subject_candidate_keyword}
  /// The method-name prefix, such as `find`.
  ///
  /// Matching is case-sensitive and anchored at the start of the method name.
  ///
  /// ### See Also
  /// - [PartSubject]
  /// {@endtemplate}
  final String keyword;

  /// {@template jetleaf_query_subject_candidate_subject}
  /// The subject it maps to.
  ///
  /// Several keywords can map to subjects with the same meaning (aliases).
  ///
  /// ### See Also
  /// - [PartSubject]
  /// {@endtemplate}
  final PartSubject subject;

  /// {@template jetleaf_query_subject_candidate_constructor}
  /// Creates a keyword-to-subject pair.
  ///
  /// ### Parameters
  /// - [keyword]: the method-name prefix.
  /// - [subject]: the subject it maps to.
  ///
  /// ### Notes
  /// Both values are stored as given and are final.
  /// {@endtemplate}
  const _SubjectCandidate(this.keyword, this.subject);
}