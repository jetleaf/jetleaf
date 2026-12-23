import 'package:jetleaf_core/lang.dart';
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

import './migration_resolver.dart';
import '../core/migration.dart';
import '../core/migration_models.dart';
import '../configuration/migration_properties.dart';
import '../core/migration_version.dart';

/// {@template jetleaf_data_migration_resolver_default_migration_resolver}
/// Default [MigrationResolver]: applies baseline suppression, target,
/// cherry-pick and deterministic ordering to the discovered migrations.
///
/// The engine calls [resolve] after loading the history and before executing
/// anything. The history is used only to find a baseline; every other filter
/// comes from [MigrationProperties]. The returned list is the ordered subset
/// of the discovered migrations that the engine will run or report.
///
/// Versioned migrations are ordered numerically by [Migration.getVersion] and
/// repeatable migrations run last, ordered by [Migration.getId].
///
/// ### Behavior
/// - A baseline row in the history suppresses versioned migrations at or below
///   its version (`<=`, so the baseline version itself is skipped).
/// - [MigrationProperties.target], when set, drops versioned migrations above
///   it. It is parsed with [MigrationVersion.parse], so an invalid target throws
///   a `MigrationException` instead of being ignored.
/// - [MigrationProperties.cherryPick], when non-empty, keeps only the listed
///   ids. Each entry is normalized: a parsable version becomes its canonical
///   dotted value, anything else is trimmed.
/// - Repeatable migrations bypass all three filters.
/// - The result is sorted: versioned migrations first by version, then
///   repeatable ones by id.
/// - History rows are never returned; only entries from the `available` list
///   are.
///
/// ### Notes
/// - The sort is not guaranteed stable: migrations with equal version and type
///   may appear in any order.
/// - The resolver performs no I/O and mutates neither input list; it builds a
///   new list.
///
/// ### See Also
/// - [MigrationResolver] for the contract.
/// - [AppliedMigration] for the history rows it reads.
/// - [MigrationProperties] for the configuration it honors.
/// {@endtemplate}
final class DefaultMigrationResolver implements MigrationResolver {
  /// {@template jetleaf_data_migration_resolver_default_migration_resolver_class_handle}
  /// Reflective [Class] handle for [DefaultMigrationResolver].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it carries the
  /// represented type and its owning package without `dart:mirrors`. The handle
  /// is registered in the materialized runtime registry, so `Class<T>()`
  /// equality and pod lookups can find this resolver by type. The migration
  /// initializer uses it when no custom resolver is bound.
  ///
  /// It is a `static final`, initialized once when the library loads, and is
  /// tagged with [PackageNames.DATA] because the class ships in `jetleaf_data`.
  ///
  /// ### See Also
  /// - [Class]
  /// - [MigrationResolver.CLASS]
  /// {@endtemplate}
  static final Class<DefaultMigrationResolver> CLASS = Class<DefaultMigrationResolver>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_resolver_default_migration_resolver_constructor}
  /// Creates a stateless resolver.
  ///
  /// It holds no configuration: every option is read from the
  /// [MigrationProperties] passed to [resolve]. Because it has no state it is
  /// `const`, and the engine shares one instance by default.
  ///
  /// ### Example
  /// ```dart
  /// const resolver = DefaultMigrationResolver();
  /// final pending = resolver.resolve(
  ///   available,
  ///   applied: history,
  ///   properties: properties,
  /// );
  /// ```
  ///
  /// ### See Also
  /// - [resolve]
  /// {@endtemplate}
  const DefaultMigrationResolver();

  @override
  List<Migration> resolve(
    List<Migration> available, {
    required List<AppliedMigration> applied,
    required MigrationProperties properties,
  }) {
    final baseline = _baselineVersion(applied);
    final target = properties.target != null ? MigrationVersion.parse(properties.target!) : null;
    final cherryPick = properties.cherryPick
      .map((value) => MigrationVersion.tryParse(value)?.getValue() ?? value.trim())
      .toSet();

    final resolved = <Migration>[];
    for (final migration in available) {
      if (!migration.isRepeatable()) {
        final version = migration.getVersion();
        if (baseline != null && version.compareTo(baseline) <= 0) continue;
        if (target != null && version.compareTo(target) > 0) continue;
        if (cherryPick.isNotEmpty && !cherryPick.contains(migration.getId())) continue;
      }
      resolved.add(migration);
    }

    resolved.sort((left, right) {
      if (left.isRepeatable() != right.isRepeatable()) {
        return left.isRepeatable() ? 1 : -1;
      }
      if (left.isRepeatable()) {
        return left.getId().compareTo(right.getId());
      }
      return left.getVersion().compareTo(right.getVersion());
    });

    return resolved;
  }

  /// {@template jetleaf_data_migration_resolver_default_migration_resolver_baseline_version}
  /// Finds the version recorded by a baseline row, if any.
  ///
  /// The baseline is the history row written by the `baseline` mode (or an
  /// equivalent marker). [resolve] uses it to suppress every versioned
  /// migration at or below the baseline, so a database recorded as already
  /// migrated does not replay them.
  ///
  /// ### Parameters
  /// - [applied]: the history rows read from the store, in store order.
  ///
  /// ### Returns
  /// The parsed version of the first [MigrationType.baseline] row, or `null`
  /// when no baseline row exists or its version text is not a valid version
  /// ([MigrationVersion.tryParse] returns `null` for it). A `null` result
  /// disables baseline suppression for the run.
  ///
  /// ### Behavior
  /// Rows are scanned in the order given and the first baseline wins. Repeated
  /// baseline rows are therefore ignored after the first, and an unparsable
  /// baseline silently suppresses nothing rather than failing the run.
  /// {@endtemplate}
  MigrationVersion? _baselineVersion(List<AppliedMigration> applied) {
    for (final row in applied) {
      if (row.getType() == MigrationType.baseline) {
        return MigrationVersion.tryParse(row.getVersion());
      }
    }
    return null;
  }
}