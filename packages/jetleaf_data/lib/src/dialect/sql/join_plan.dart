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

import '../../mapping/entity_metadata.dart';
import '../../mapping/entity_metadata_registry.dart';
import '../../mapping/fetch_plan.dart';
import '../../mapping/naming_strategies.dart';
import '../../query/query_criteria.dart';
import '../base/sql_dialect.dart';
import './join.dart';
import '../../exception/mapping_exception.dart';

/// {@template jetleaf_join_plan}
/// The set of implicit joins needed to satisfy one query's nested paths.
///
/// A plan is derived from a [QueryCriteria] and an owning entity's
/// [EntityMetadata]: every predicate property and sort order containing a `.`
/// is walked segment by segment, and each relationship segment adds one
/// [Join]. The renderer then emits the matching `INNER JOIN` clauses, while
/// [aliasFor] and [metadataFor] resolve a path prefix back to the alias and
/// metadata used to qualify its columns.
///
/// Plans are short-lived: [build] creates one per rendered query. Joins are
/// keyed by their accumulated dotted prefix (`author`, `author.address`) and
/// aliases are assigned in insertion order (`j1`, `j2`, ...).
///
/// ### Contract and invariants
/// - Only to-one associations are joined implicitly; a collection path throws
///   [QueryDerivationException] during [build].
/// - A path whose relationship cannot be resolved is silently skipped rather
///   than throwing.
/// - The first join's source alias is assumed to be `e`, the alias the query
///   renderer gives the root entity.
///
/// ### See Also
/// - [Join]
/// - [SqlRenderContext]
/// {@endtemplate}
final class JoinPlan {
  /// {@template jetleaf_join_plan_joins}
  /// Joins registered so far, keyed by their accumulated dotted path prefix.
  ///
  /// The map preserves insertion order, which fixes both the alias numbering
  /// and the order in which [render] emits the join clauses. It is private so
  /// callers go through [aliasFor], [metadataFor] and [render].
  /// {@endtemplate}
  final Map<String, Join> _joins = {};

  /// {@template jetleaf_join_plan_fetch_joins}
  /// Fetch joins keyed by relationship path (for example `profile.address`).
  ///
  /// Populated by [_registerFetch] from the explicit fetch hints and eager
  /// to-one relationships of the query. Unlike [_joins], these entries render
  /// as `LEFT JOIN`s so an absent relationship does not drop the root row.
  /// [hasJoins] counts them, and [getFetchJoins] exposes them read-only.
  /// {@endtemplate}
  final Map<String, Join> _fetchJoins = {};

  /// {@template jetleaf_join_plan_constructor}
  /// Creates an empty plan.
  ///
  /// Private because a plan is only meaningful after [build] has registered
  /// joins; use [build] rather than constructing one directly.
  /// {@endtemplate}
  JoinPlan._();

  /// {@template jetleaf_join_plan_has_joins}
  /// Whether this plan contains at least one join.
  ///
  /// The query renderer uses it to decide whether the root entity needs the
  /// `e` alias at all: without joins, and without other nested paths, columns
  /// are emitted unqualified.
  ///
  /// ### Returns
  /// `true` when [_joins] is non-empty.
  /// {@endtemplate}
  bool get hasJoins => _joins.isNotEmpty || _fetchJoins.isNotEmpty;

  /// {@template jetleaf_join_plan_get_fetch_joins}
  /// Returns the fetch joins keyed by relationship path.
  ///
  /// These are the joins registered for explicit fetch hints and eager to-one
  /// relationships, as opposed to the implicit predicate joins in [_joins].
  /// The returned map is an unmodifiable view of [_fetchJoins].
  ///
  /// ### Returns
  /// A read-only map from dotted relationship path to [Join]; empty when no
  /// fetch join was registered.
  /// {@endtemplate}
  Map<String, Join> getFetchJoins() => Map.unmodifiable(_fetchJoins);

  /// {@template jetleaf_join_plan_build}
  /// Builds a join plan for [criteria] against [metadata].
  ///
  /// It collects the dotted paths from the predicate's parts and from every
  /// sort order, skips paths without a `.`, and registers each one with
  /// [_register]. Registration resolves relationships through [registry] so
  /// join targets and id columns can be discovered.
  ///
  /// ### Parameters
  /// - [metadata]: metadata of the root entity being queried.
  /// - [criteria]: the query whose predicate and sort drive the paths.
  /// - [registry]: registry used to resolve each relationship's target entity.
  ///
  /// ### Returns
  /// A new plan, empty when no path is nested.
  ///
  /// ### Throws
  /// [QueryDerivationException] when a nested path traverses a non-to-one
  /// association.
  /// {@endtemplate}
  static JoinPlan build(EntityMetadata<dynamic> metadata, QueryCriteria criteria, EntityMetadataRegistry registry) {
    final plan = JoinPlan._();

    final paths = <String>[
      if (criteria.getPredicate() != null) ...[
        ...criteria.getPredicate()!.getParts().map((part) => part.getProperty())
      ],
      ...criteria.getSort().toList().map((order) => order.property),
    ].where((path) => path.contains('.'));

    for (final path in paths) {
      plan._register(metadata, path.split('.'), registry);
    }

    // Explicit fetch hints come first, then eager to-one relationships. Invalid
    // and to-many paths are skipped by [_registerFetch] instead of failing the
    // query: collections are batched by the repository, never joined.
    for (final path in FetchPlan.toOnePaths(metadata, criteria.getFetchPaths())) {
      plan._registerFetch(metadata, path, registry);
    }

    return plan;
  }

  /// {@template jetleaf_join_plan_register_fetch}
  /// Registers a fetch join for [path] and every to-one prefix of it.
  ///
  /// The walk stops silently at the first segment that is not a to-one
  /// relationship (an unknown property, a collection, or a path through one),
  /// leaving any already-registered prefix in place. Malformed paths therefore
  /// never fail a query.
  ///
  /// ### Parameters
  /// - [metadata]: metadata of the entity the path starts from.
  /// - [path]: dotted relationship path, for example `profile.address`.
  /// - [registry]: resolves the target entity metadata.
  ///
  /// ### Behavior
  /// Each new prefix is stored in [_fetchJoins] under [FetchPlan.aliasFor]'s
  /// alias, with the relationship's join column or
  /// `<snake_case property>_<target id column>`. Existing prefixes are reused,
  /// so shared segments are registered once.
  /// {@endtemplate}
  void _registerFetch(EntityMetadata<dynamic> metadata, String path, EntityMetadataRegistry registry) {
    final segments = path.split('.');
    var current = metadata;
    var prefix = '';

    for (final segment in segments) {
      final relationship = current.getRelationshipByProperty(segment);
      if (relationship == null || !relationship.getType().isToOne()) return;

      prefix = prefix.isEmpty ? segment : '$prefix.$segment';
      final existing = _fetchJoins[prefix];
      if (existing != null) {
        current = existing.target;
        continue;
      }

      final target = registry.getForType(relationship.getTargetEntity());
      _fetchJoins[prefix] = Join(
        property: segment,
        alias: FetchPlan.aliasFor(prefix),
        target: target,
        joinColumn: relationship.getJoinColumn() ??
            '${SnakeCaseNamingStrategy.toSnakeCase(segment)}_'
                '${(target.getIdColumn()?.getName() ?? 'id').replaceFirst(RegExp(r'^_+'), '')}',
      );
      current = target;
    }
  }

  /// {@template jetleaf_join_plan_register}
  /// Registers the joins for one dotted [segments] path, starting at [current].
  ///
  /// It walks every segment except the last (the trailing segment is a column,
  /// not a relationship). For each relationship segment it:
  ///
  /// 1. Looks up the relationship by property; if there is none it returns
  ///    silently, leaving the path unresolved rather than failing the query.
  /// 2. Rejects collection associations with [QueryDerivationException],
  ///    because an implicit join must stay one-to-one with the root row.
  /// 3. Reuses an existing join for the same prefix, or creates one with the
  ///    next alias (`j1`, `j2`, ...) and the target metadata from [registry].
  ///
  /// The join column is the relationship's declared join column when present,
  /// otherwise `<snake_case property>_<target id column>`.
  ///
  /// ### Parameters
  /// - [current]: metadata at the current position of the walk.
  /// - [segments]: the path split on `.`.
  /// - [registry]: resolves the target entity metadata.
  ///
  /// ### Throws
  /// [QueryDerivationException] for a non-to-one association.
  /// {@endtemplate}
  void _register(EntityMetadata<dynamic> current, List<String> segments, EntityMetadataRegistry registry) {
    var currentMeta = current;
    var prefix = '';

    for (var i = 0; i < segments.length - 1; i++) {
      final property = segments[i];
      final relationship = currentMeta.getRelationshipByProperty(property);
      if (relationship == null) {
        return;
      }

      if (!relationship.isToOne()) {
        throw QueryDerivationException('Cannot join path "${segments.take(i + 1).join('.')}" — only to-one associations support implicit joins');
      }

      prefix = prefix.isEmpty ? property : '$prefix.$property';
      if (_joins.containsKey(prefix)) {
        currentMeta = _joins[prefix]!.target;
        continue;
      }

      final targetMeta = registry.getForType(relationship.getTargetEntity());
      _joins[prefix] = Join(
        property: property,
        alias: 'j${_joins.length + 1}',
        target: targetMeta,
        joinColumn: relationship.getJoinColumn() ?? '${SnakeCaseNamingStrategy.toSnakeCase(property)}_${(targetMeta.getIdColumn()?.getName() ?? 'id').replaceFirst(RegExp(r'^_+'), '')}',
      );

      currentMeta = targetMeta;
    }
  }

  /// {@template jetleaf_join_plan_alias_for}
  /// Returns the SQL alias assigned to the join registered for [pathPrefix].
  ///
  /// The path prefix is the dotted relationship path, for example `author` or
  /// `author.address`, exactly as accumulated by [_register].
  ///
  /// ### Parameters
  /// - [pathPrefix]: the dotted relationship prefix to look up.
  ///
  /// ### Returns
  /// The alias of the matching join, such as `j1`.
  ///
  /// ### Throws
  /// A [NullCheckOperatorUsedOnNullError] when no join exists for
  /// [pathPrefix]; callers must only pass prefixes that [build] registered.
  /// {@endtemplate}
  String aliasFor({required String pathPrefix}) => _joins[pathPrefix]!.alias;

  /// {@template jetleaf_join_plan_metadata_for}
  /// Returns the target metadata of the join registered for [pathPrefix].
  ///
  /// It lets column resolution continue from the joined entity when a nested
  /// property path is walked.
  ///
  /// ### Parameters
  /// - [pathPrefix]: the dotted relationship prefix to look up.
  ///
  /// ### Returns
  /// The [EntityMetadata] of the joined entity.
  ///
  /// ### Throws
  /// A [NullCheckOperatorUsedOnNullError] when no join exists for
  /// [pathPrefix].
  /// {@endtemplate}
  EntityMetadata<dynamic> metadataFor({required String pathPrefix}) => _joins[pathPrefix]!.target;

  /// {@template jetleaf_join_plan_render}
  /// Renders this plan as a sequence of `INNER JOIN ... ON ...` clauses.
  ///
  /// Joins are emitted in insertion order. Each clause joins the target table
  /// under its alias and matches `previousAlias.joinColumn` to
  /// `alias.targetIdColumn`. The first join starts from alias `e`, the root
  /// entity's alias, and each subsequent join chains from the previous one.
  ///
  /// All identifiers are escaped through [dialect]. Clauses are separated by a
  /// single space, with no leading or trailing space.
  ///
  /// ### Parameters
  /// - [dialect]: the dialect used for table qualification and identifier
  ///   escaping.
  ///
  /// ### Returns
  /// The join clauses, or an empty string when the plan has no joins.
  /// {@endtemplate}
  String render(SqlDialect dialect) {
    final buffer = StringBuffer();

    var previousAlias = 'e';
    for (final join in _joins.values) {
      final target = join.target;
      final idColumn = target.getIdColumn()?.getName() ?? 'id';
      buffer.write(
        ' INNER JOIN ${dialect.getQualifiedTable(target)} AS ${dialect.escapeIdentifier(join.alias)} '
        'ON ${dialect.escapeIdentifier(previousAlias)}.${dialect.escapeIdentifier(join.joinColumn)} '
        '= ${dialect.escapeIdentifier(join.alias)}.${dialect.escapeIdentifier(idColumn)}',
      );
      previousAlias = join.alias;
    }

    for (final entry in _fetchJoins.entries) {
      final join = entry.value;
      final target = join.target;
      final idColumn = target.getIdColumn()?.getName() ?? 'id';
      final parentPath = entry.key.contains('.')
          ? entry.key.substring(0, entry.key.lastIndexOf('.'))
          : '';
      final parentAlias = parentPath.isEmpty ? 'e' : FetchPlan.aliasFor(parentPath);

      buffer.write(
        ' LEFT JOIN ${dialect.getQualifiedTable(target)} AS ${dialect.escapeIdentifier(join.alias)} '
        'ON ${dialect.escapeIdentifier(parentAlias)}.${dialect.escapeIdentifier(join.joinColumn)} '
        '= ${dialect.escapeIdentifier(join.alias)}.${dialect.escapeIdentifier(idColumn)}',
      );
    }

    return buffer.toString().trim();
  }

}