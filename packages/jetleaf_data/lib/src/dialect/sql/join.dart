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

/// {@template jetleaf_join}
/// One implicit SQL join produced while planning a query.
///
/// A [Join] is an immutable value object: it records the relationship that
/// caused the join, the alias assigned to the joined table, the target
/// [EntityMetadata], and the foreign-key column used in the `ON` clause. The
/// [JoinPlan] builds and stores instances, and renders them as
/// `INNER JOIN ... ON ...` text.
///
/// It is a plain data holder; it performs no rendering or validation itself.
///
/// ### See Also
/// - [JoinPlan]
/// {@endtemplate}
final class Join {
  /// {@template jetleaf_join_property}
  /// The relationship property name on the owning entity that this join
  /// follows.
  ///
  /// It is the single path segment at this level, not the full dotted path; the
  /// [JoinPlan] keys joins by the accumulated prefix. It identifies which
  /// association produced the join and is used for diagnostics.
  /// {@endtemplate}
  final String property;
  /// {@template jetleaf_join_alias}
  /// The SQL alias assigned to the joined table, such as `j1` or `j2`.
  ///
  /// Aliases are generated sequentially per [JoinPlan] and are used to qualify
  /// columns of the joined entity in projections, predicates and ordering.
  /// {@endtemplate}
  final String alias;
  /// {@template jetleaf_join_target}
  /// Metadata of the entity joined on the other side of the relationship.
  ///
  /// The renderer reads its table name and id column to build the `ON` clause,
  /// and path resolution uses it to map further segments of a nested property.
  /// {@endtemplate}
  final EntityMetadata<dynamic> target;
  /// {@template jetleaf_join_join_column}
  /// The column on the source side used in the `ON` clause.
  ///
  /// It is the relationship's explicit join column when one is declared,
  /// otherwise a name derived from the property and the target id column. The
  /// renderer pairs it with the target's id column.
  /// {@endtemplate}
  final String joinColumn;

  /// {@template jetleaf_join_constructor}
  /// Creates a join description.
  ///
  /// All arguments are required and stored as given; no validation or
  /// normalization is performed.
  ///
  /// ### Parameters
  /// - [property]: the relationship property at this level.
  /// - [alias]: the SQL alias for the joined table.
  /// - [target]: metadata of the joined entity.
  /// - [joinColumn]: the source-side foreign-key column.
  /// {@endtemplate}
  const Join({
    required this.property,
    required this.alias,
    required this.target,
    required this.joinColumn,
  });
}
