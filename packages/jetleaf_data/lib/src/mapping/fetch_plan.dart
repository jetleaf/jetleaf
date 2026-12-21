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

import '../annotation/relationships.dart';
import 'entity_metadata.dart';

/// {@template jetleaf_fetch_plan}
/// Naming convention and selection rules for relationship fetch joins.
///
/// A to-one relationship declared with [FetchType.eager] is joined by every
/// select and its columns are projected as `<alias>_<column>`, where
/// `<alias>` is [aliasFor] of the relationship path. The same convention is
/// used by the SQL renderer and the row mapper, so they agree without sharing
/// mutable state. Explicit fetch hints ([toOnePaths]) extend that set, and
/// nested paths project every prefix.
///
/// To-many relationships are never joined: a collection join multiplies the
/// root rows. [toManyPaths] lists them so the repository can fetch them with a
/// second batched query and group the children back into each owner.
///
/// ```text
/// profile        -> alias f_profile        -> f_profile_id, f_profile_bio
/// profile.address -> alias f_profile_address
/// ```
/// {@endtemplate}
final class FetchPlan with EqualsAndHashCode {
  /// {@template jetleaf_fetch_plan_class}
  /// Reflective [Class] handle for [FetchPlan].
  ///
  /// The handle carries no reflected type arguments (`null`) and is tagged with
  /// [PackageNames.DATA], the package that owns the type. Framework code uses it
  /// to look up and register [FetchPlan] without importing the library that
  /// declares it.
  ///
  /// ### Returns
  /// The shared descriptor instance; it is never `null`.
  ///
  /// ### See Also
  /// - [FetchPlan]
  /// {@endtemplate}
  static final Class<FetchPlan> CLASS = Class<FetchPlan>(null, PackageNames.DATA);

  /// {@template jetleaf_fetch_plan_alias_prefix}
  /// Prefix of every fetch-join alias.
  ///
  /// A joined relationship column is projected as
  /// `<alias>_<column>`, where `<alias>` is [aliasFor] of the relationship
  /// path. The prefix keeps joined columns distinguishable from the root
  /// entity's own columns, even when a relationship column shares a name with
  /// one of them.
  ///
  /// ### See Also
  /// - [aliasFor]
  /// {@endtemplate}
  static const String ALIAS_PREFIX = 'f_';

  /// {@template jetleaf_fetch_plan_private_constructor}
  /// Prevents instantiation of [FetchPlan].
  ///
  /// [FetchPlan] is a pure namespace: every member is static, so there is no
  /// instance state to create. The private constructor exists only to stop
  /// callers from writing `FetchPlan()`, and no code calls it.
  ///
  /// ### See Also
  /// - [FetchPlan]
  /// {@endtemplate}
  const FetchPlan._();

  /// {@template jetleaf_fetch_plan_alias_for}
  /// Returns the join alias for a relationship [path].
  ///
  /// The alias is [ALIAS_PREFIX] followed by the path with every `.` replaced
  /// by `_`, so `profile.address` becomes `f_profile_address`. The SQL renderer
  /// and the row mapper both derive aliases this way, which keeps their column
  /// names in agreement without sharing mutable state.
  ///
  /// ### Parameters
  /// - [path]: the dotted relationship path, for example `profile.address`.
  ///
  /// ### Returns
  /// The alias, always starting with [ALIAS_PREFIX].
  ///
  /// ### Behavior
  /// The path is not validated here; [mergePaths] drops malformed paths before
  /// they reach this method. A blank path simply yields the bare prefix.
  ///
  /// ### Example
  /// ```dart
  /// FetchPlan.aliasFor('profile.address'); // 'f_profile_address'
  /// ```
  ///
  /// ### See Also
  /// - [ALIAS_PREFIX]
  /// - [mergePaths]
  /// {@endtemplate}
  static String aliasFor(String path) => '$ALIAS_PREFIX${path.replaceAll('.', '_')}';

  /// {@template jetleaf_fetch_plan_eager_to_ones}
  /// Returns the paths of eager to-one relationships of [metadata], in
  /// declaration order.
  ///
  /// A to-one relationship maps to a single row, so joining it never
  /// multiplies the root rows. These paths are therefore safe to join on every
  /// select, and [toOnePaths] includes them in the effective fetch set.
  ///
  /// ### Parameters
  /// - [metadata]: the mapped description of the root entity.
  ///
  /// ### Returns
  /// The property names of relationships whose type is to-one and whose fetch
  /// type is [FetchType.eager]; empty when there are none.
  ///
  /// ### See Also
  /// - [eagerToManys]
  /// - [toOnePaths]
  /// {@endtemplate}
  static List<String> eagerToOnes(EntityMetadata<dynamic> metadata) => [
    for (final relationship in metadata.getRelationships())
      if (relationship.getType().isToOne() && relationship.getFetch() == FetchType.eager)
        relationship.getProperty(),
  ];

  /// {@template jetleaf_fetch_plan_eager_to_manys}
  /// Returns the paths of eager to-many relationships of [metadata], in
  /// declaration order.
  ///
  /// Collections are never joined, because a join would multiply the root rows.
  /// The repository batches them with a follow-up query instead.
  ///
  /// ### Parameters
  /// - [metadata]: the mapped description of the root entity.
  ///
  /// ### Returns
  /// The property names of relationships whose type is to-many and whose fetch
  /// type is [FetchType.eager]; empty when there are none.
  ///
  /// ### See Also
  /// - [eagerToOnes]
  /// - [toManyPaths]
  /// {@endtemplate}
  static List<String> eagerToManys(EntityMetadata<dynamic> metadata) => [
    for (final relationship in metadata.getRelationships())
      if (relationship.getType().isToMany() && relationship.getFetch() == FetchType.eager)
        relationship.getProperty(),
  ];

  /// {@template jetleaf_fetch_plan_merge_paths}
  /// Merges [explicit] fetch paths with [eager] ones, preserving order and
  /// dropping duplicates, blank entries and malformed paths.
  ///
  /// A path is malformed when it is empty, contains an empty segment or
  /// includes a segment that is not a plain property name. Invalid paths are
  /// skipped rather than rejected, so a bad hint never fails a query.
  ///
  /// ### Parameters
  /// - [explicit]: caller-supplied fetch paths, in priority order.
  /// - [eager]: paths implied by eager relationships.
  ///
  /// ### Returns
  /// The distinct, trimmed paths.
  ///
  /// ### Behavior
  /// Explicit paths come first, so they win the de-duplication: a path that
  /// appears in both inputs is kept once, at its explicit position. The result
  /// is unmodifiable.
  ///
  /// ### See Also
  /// - [toOnePaths]
  /// - [toManyPaths]
  /// {@endtemplate}
  static List<String> mergePaths(Iterable<String> explicit, Iterable<String> eager) {
    final merged = <String>[];
    final seen = <String>{};
    for (final raw in [...explicit, ...eager]) {
      final path = raw.trim();
      if (path.isEmpty) continue;
      final segments = path.split('.');
      if (segments.any((segment) => segment.isEmpty || segment.contains(' '))) continue;
      if (seen.add(path)) merged.add(path);
    }
    return List.unmodifiable(merged);
  }

  /// {@template jetleaf_fetch_plan_to_one_paths}
  /// Returns the effective to-one fetch paths for [metadata]: explicit paths
  /// first, then eager to-one relationships.
  ///
  /// This is the set the SQL renderer joins for a select of the root entity.
  ///
  /// ### Parameters
  /// - [metadata]: the mapped description of the root entity.
  /// - [explicit]: caller-supplied fetch hints, in priority order.
  ///
  /// ### Returns
  /// The de-duplicated, unmodifiable list produced by [mergePaths].
  ///
  /// ### See Also
  /// - [toManyPaths]
  /// - [eagerToOnes]
  /// {@endtemplate}
  static List<String> toOnePaths(EntityMetadata<dynamic> metadata, Iterable<String> explicit) =>
      mergePaths(explicit, eagerToOnes(metadata));

  /// {@template jetleaf_fetch_plan_to_many_paths}
  /// Returns the effective to-many fetch paths for [metadata]: explicit paths
  /// first, then eager to-many relationships.
  ///
  /// These paths are not joined. The repository uses them to decide which
  /// collections to load with a batched follow-up query and group back into
  /// their owners.
  ///
  /// ### Parameters
  /// - [metadata]: the mapped description of the root entity.
  /// - [explicit]: caller-supplied fetch hints, in priority order.
  ///
  /// ### Returns
  /// The de-duplicated, unmodifiable list produced by [mergePaths].
  ///
  /// ### See Also
  /// - [toOnePaths]
  /// - [eagerToManys]
  /// {@endtemplate}
  static List<String> toManyPaths(EntityMetadata<dynamic> metadata, Iterable<String> explicit) =>
      mergePaths(explicit, eagerToManys(metadata));

  @override
  List<Object?> equalizedProperties() => [runtimeType];
}
