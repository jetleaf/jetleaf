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

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:meta/meta.dart';

import '../base/sql_dialect.dart';

/// {@template jetleaf_inheritance_plan}
/// The read plan for one query against a joined inheritance hierarchy.
///
/// A joined hierarchy stores each class in its own table, linked by the shared
/// identifier. This plan turns that shape into a single SQL source:
///
/// | Queried type | Source | Joins | Discriminator |
/// | --- | --- | --- | --- |
/// | a subclass | the subclass table as `e` | `INNER JOIN` every ancestor on `id` | a literal for the subclass |
/// | the root | the root table as `e` | `LEFT JOIN` every concrete subclass on `id` | a `CASE` over the joined ids |
///
/// The root form is polymorphic: a row whose subclass table is present is
/// labelled with that subclass's discriminator value, so `EntityRowMapper`
/// hydrates the actual subtype. The subclass form is the normalized inverse:
/// the outer table is the subclass and the ancestors supply the inherited
/// columns.
///
/// Columns are projected exactly once, under their physical name, from the
/// shallowest table that declares them, so an inherited column is not
/// ambiguous when two tables both carry it. Tables that are not part of the
/// plan project as `NULL`, which keeps the column count identical for every
/// row.
///
/// ### Contract and invariants
/// - [build] only returns a plan for [InheritanceType.joined] with at least two
///   materialized tables in [hierarchy].
/// - [hierarchy] is ordered root first; callers that cannot guarantee the order
///   must sort it before calling [build].
/// - Aliases are `e` for the queried table and `i1`, `i2`, ... for the joined
///   tables, assigned in hierarchy order.
/// - Every joined table is matched directly against `e` on its identifier,
///   because a joined hierarchy shares one identifier value across all tables.
///
/// ### See Also
/// - [JoinPlan]
/// - [SqlDialect]
/// {@endtemplate}
@internal
final class InheritancePlan {
  /// {@template jetleaf_inheritance_plan_from}
  /// The `FROM` source, already aliased, for example
  /// `"card_payments" AS "e"`.
  /// {@endtemplate}
  final String _from;

  /// {@template jetleaf_inheritance_plan_joins}
  /// The rendered join clauses with a leading space, or an empty string.
  /// {@endtemplate}
  final String _joins;

  /// {@template jetleaf_inheritance_plan_projection}
  /// The comma-separated select list, each entry aliased to its column name.
  /// {@endtemplate}
  final String _projection;

  /// {@template jetleaf_inheritance_plan_suppresses_discriminator}
  /// Whether the renderer must not append a discriminator predicate.
  ///
  /// Always `true` for this plan: the joins and the projected discriminator
  /// already select exactly the intended type, and the physical hierarchy
  /// tables are not filtered by a discriminator column.
  /// {@endtemplate}
  final bool _suppressesDiscriminator;

  /// {@template jetleaf_inheritance_plan_alias_by_column}
  /// Physical column name, lower-cased, to the alias of the table projected
  /// for it.
  ///
  /// It is read by the renderer when a predicate or sort order resolves a
  /// column, so the reference points at the table that actually declares it
  /// rather than at the outer alias.
  /// {@endtemplate}
  final Map<String, String> _aliasByColumn;

  /// {@macro jetleaf_inheritance_plan}
  const InheritancePlan._({
    required String from,
    required String joins,
    required String projection,
    required bool suppressesDiscriminator,
    required Map<String, String> aliasByColumn,
  }) : _from = from,
       _joins = joins,
       _projection = projection,
       _suppressesDiscriminator = suppressesDiscriminator,
       _aliasByColumn = aliasByColumn;

  /// {@template jetleaf_inheritance_plan_build}
  /// Builds a plan for [metadata] using the materialized [hierarchy].
  ///
  /// The plan is only meaningful for a joined hierarchy: single-table reads
  /// share one table and table-per-class reads union complete tables, both of
  /// which are handled elsewhere by the renderer.
  ///
  /// ### Parameters
  /// - [dialect]: the dialect used for table qualification and escaping.
  /// - [metadata]: the entity the query targets, root or subclass.
  /// - [hierarchy]: every materialized metadata of the hierarchy, root first.
  ///
  /// ### Returns
  /// A plan, or `null` when the entity is not joined or the hierarchy has a
  /// single table, in which case the renderer falls back to a plain source.
  ///
  /// ### Behavior
  /// A subclass query joins only its ancestors, detected by column
  /// containment: an ancestor's columns are a subset of the subclass's,
  /// because a subclass metadata includes the inherited ones. A root query
  /// joins every other table in the hierarchy. The queried table is always the
  /// outer `e` source.
  /// {@endtemplate}
  static InheritancePlan? build(
    SqlDialect dialect,
    EntityMetadata<dynamic> metadata,
    List<EntityMetadata<dynamic>> hierarchy,
  ) {
    if (metadata.getInheritanceStrategy() != InheritanceType.joined) {
      return null;
    }
    if (hierarchy.length < 2) {
      return null;
    }

    final isRootQuery = metadata.getRootEntityType() == null;
    final aliases = <Type, String>{metadata.getEntityType(): 'e'};
    final joined = <EntityMetadata<dynamic>>[];
    var counter = 0;

    for (final candidate in hierarchy) {
      if (candidate.getEntityType() == metadata.getEntityType()) continue;
      if (!isRootQuery && !_isAncestorOf(candidate, metadata)) continue;

      aliases[candidate.getEntityType()] = 'i${++counter}';
      joined.add(candidate);
    }

    final idColumn = metadata.getIdColumn()?.getName() ?? 'id';
    final from =
        '${dialect.getQualifiedTable(metadata)} AS ${dialect.escapeIdentifier('e')}';

    final joins = StringBuffer();
    for (final target in joined) {
      final alias = aliases[target.getEntityType()]!;
      final targetId = target.getIdColumn()?.getName() ?? idColumn;
      joins.write(
        ' ${isRootQuery ? 'LEFT JOIN' : 'INNER JOIN'} '
        '${dialect.getQualifiedTable(target)} AS ${dialect.escapeIdentifier(alias)} '
        'ON ${dialect.escapeIdentifier('e')}.${dialect.escapeIdentifier(idColumn)} '
        '= ${dialect.escapeIdentifier(alias)}.${dialect.escapeIdentifier(targetId)}',
      );
    }

    final columns = _columnsOf(hierarchy);
    final owners = _ownersOf(hierarchy);
    final discriminator = metadata.getDiscriminatorColumn()?.toLowerCase();
    final aliasByColumn = <String, String>{};
    final projections = <String>[];

    for (final column in columns) {
      final name = column.getName();
      final lower = name.toLowerCase();

      if (lower == discriminator) continue;

      final owner = owners[lower];
      final alias = owner == null ? null : aliases[owner.getEntityType()];
      if (alias == null) {
        projections.add('NULL AS ${dialect.escapeIdentifier(name)}');
        continue;
      }

      aliasByColumn[lower] = alias;
      projections.add(
        '${dialect.escapeIdentifier(alias)}.${dialect.escapeIdentifier(name)} '
        'AS ${dialect.escapeIdentifier(name)}',
      );
    }

    if (discriminator != null) {
      projections.add(
        _discriminatorProjection(
          dialect,
          metadata: metadata,
          isRootQuery: isRootQuery,
          joined: joined,
          aliases: aliases,
        ),
      );
    }

    return InheritancePlan._(
      from: from,
      joins: joins.toString(),
      projection: projections.join(', '),
      suppressesDiscriminator: true,
      aliasByColumn: aliasByColumn,
    );
  }

  /// {@template jetleaf_inheritance_plan_from_clause}
  /// Returns the `FROM` source including the outer alias.
  /// {@endtemplate}
  String getFrom() => _from;

  /// {@template jetleaf_inheritance_plan_join_clauses}
  /// Returns the join clauses with a leading space, or an empty string.
  /// {@endtemplate}
  String getJoins() => _joins;

  /// {@template jetleaf_inheritance_plan_projection_clause}
  /// Returns the select list, without `DISTINCT` or trailing fetch columns.
  /// {@endtemplate}
  String getProjection() => _projection;

  /// {@template jetleaf_inheritance_plan_suppresses_discriminator_clause}
  /// Returns whether the discriminator predicate must be omitted.
  /// {@endtemplate}
  bool suppressesDiscriminator() => _suppressesDiscriminator;

  /// {@template jetleaf_inheritance_plan_alias_for_column}
  /// Returns the alias that projects [columnName], or `null`.
  ///
  /// The lookup is case-insensitive and covers only columns that the plan
  /// actually projects from a joined or outer table. A `null` result means the
  /// column belongs to a table that is not part of this query.
  /// {@endtemplate}
  String? aliasForColumn(String columnName) =>
      _aliasByColumn[columnName.toLowerCase()];

  /// {@template jetleaf_inheritance_plan_is_ancestor_of}
  /// Whether [candidate] is an ancestor of [descendant] by column containment.
  ///
  /// A subclass metadata repeats the columns inherited from its ancestors, so
  /// every ancestor column exists on the descendant. The check also requires
  /// distinct tables, so two views of one table are never chained.
  ///
  /// ### Notes
  /// A subclass that adds no column is indistinguishable from a sibling by
  /// this rule; such a hierarchy is degenerate and not produced by the mapping
  /// layer.
  /// {@endtemplate}
  static bool _isAncestorOf(
    EntityMetadata<dynamic> candidate,
    EntityMetadata<dynamic> descendant,
  ) {
    if (candidate.getTableName() == descendant.getTableName()) return false;
    final descendantColumns = {
      for (final column in descendant.getColumns())
        column.getName().toLowerCase(),
    };
    return candidate.getColumns().every(
      (column) => descendantColumns.contains(column.getName().toLowerCase()),
    );
  }

  /// {@template jetleaf_inheritance_plan_columns_of}
  /// Collects the distinct columns of [hierarchy], root first.
  ///
  /// Comparison is case-insensitive on the physical name; the first occurrence
  /// wins, so a column repeated by a subclass keeps its root declaration.
  /// {@endtemplate}
  static List<ColumnMetadata> _columnsOf(
    List<EntityMetadata<dynamic>> hierarchy,
  ) {
    final result = <ColumnMetadata>[];
    final seen = <String>{};
    for (final source in hierarchy) {
      for (final column in source.getColumns()) {
        if (seen.add(column.getName().toLowerCase())) result.add(column);
      }
    }
    return result;
  }

  /// {@template jetleaf_inheritance_plan_owners_of}
  /// Maps each column to the shallowest class that declares it.
  ///
  /// [hierarchy] is root first, so the first class carrying a column is its
  /// declaring entity or the nearest ancestor that does. The map decides which
  /// table a projection reads a column from.
  /// {@endtemplate}
  static Map<String, EntityMetadata<dynamic>> _ownersOf(
    List<EntityMetadata<dynamic>> hierarchy,
  ) {
    final result = <String, EntityMetadata<dynamic>>{};
    for (final source in hierarchy) {
      for (final column in source.getColumns()) {
        result.putIfAbsent(column.getName().toLowerCase(), () => source);
      }
    }
    return result;
  }

  /// {@template jetleaf_inheritance_plan_discriminator_projection}
  /// Renders the discriminator column for the plan.
  ///
  /// A subclass query knows its type, so it projects the value as a literal. A
  /// root query projects a `CASE` that tests the deepest joined tables first:
  /// the first non-null identifier wins, and the root value is the fallback.
  /// Testing deepest first means an intermediate abstract table can never
  /// shadow its concrete leaf.
  ///
  /// ### Parameters
  /// - [dialect]: used to escape the column and the string literals.
  /// - [metadata]: the queried entity.
  /// - [isRootQuery]: whether [metadata] is the hierarchy root.
  /// - [joined]: the tables joined to the outer source.
  /// - [aliases]: entity type to SQL alias.
  ///
  /// ### Returns
  /// The aliased discriminator expression, for example
  /// `CASE WHEN "i1"."id" IS NOT NULL THEN 'CardPayment' ELSE 'Payment' END AS "dtype"`.
  /// {@endtemplate}
  static String _discriminatorProjection(
    SqlDialect dialect, {
    required EntityMetadata<dynamic> metadata,
    required bool isRootQuery,
    required List<EntityMetadata<dynamic>> joined,
    required Map<Type, String> aliases,
  }) {
    final column = metadata.getDiscriminatorColumn() ?? 'dtype';
    final rootValue =
        metadata.getDiscriminatorValue() ?? metadata.getSimpleName();
    final escapedColumn = dialect.escapeIdentifier(column);

    String literal(String value) => "'${dialect.escapeStringLiteral(value)}'";

    if (!isRootQuery) {
      return '${literal(rootValue)} AS $escapedColumn';
    }

    final cases = <String>[];
    for (final target in joined.reversed) {
      final value = target.getDiscriminatorValue();
      final alias = aliases[target.getEntityType()];
      if (value == null || alias == null) continue;

      final id = target.getIdColumn()?.getName() ?? 'id';
      cases.add(
        'WHEN ${dialect.escapeIdentifier(alias)}.${dialect.escapeIdentifier(id)} '
        'IS NOT NULL THEN ${literal(value)}',
      );
    }

    if (cases.isEmpty) {
      return '${literal(rootValue)} AS $escapedColumn';
    }

    return 'CASE ${cases.join(' ')} ELSE ${literal(rootValue)} END AS $escapedColumn';
  }
}
