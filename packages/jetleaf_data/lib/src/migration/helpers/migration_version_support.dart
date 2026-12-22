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

import '../core/migration.dart';
import '../core/migration_models.dart';
import '../core/migration_version.dart';

/// {@template jetleaf_data_migration_helpers_migration_version_support}
/// Version arithmetic shared by the migration engine and validator.
///
/// The history table stores versions as text, while migrations expose them as
/// [MigrationVersion] objects. This helper bridges the two: it scans history
/// rows and supplied migrations to answer the questions asked before a run -
/// where the baseline sits, how far the schema has advanced, what the newest
/// supplied migration is, and which version a generated migration should take.
///
/// It is stateless, so a single `const` instance can be shared. Repeatable
/// migrations have no numeric version and are skipped by the versioned
/// calculations; baselines are handled per operation.
///
/// ### Contract and invariants
/// - Unparsable version text never throws: [MigrationVersion.tryParse] is used
///   and a malformed row or migration is ignored.
/// - Ordering uses [MigrationVersion.compareTo], which compares numeric
///   segments, so `1.10` sorts after `1.2`.
/// - No method mutates its arguments.
///
/// ### Example
/// ```dart
/// const support = MigrationVersionSupport();
/// final next = support.next(available);
/// ```
///
/// ### See Also
/// - [MigrationVersion]
/// - [AppliedMigration]
/// - [Migration]
/// {@endtemplate}
final class MigrationVersionSupport with EqualsAndHashCode {
  /// {@template jetleaf_data_migration_helpers_migration_version_support_class}
  /// Reflective [Class] handle for [MigrationVersionSupport].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// It is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<MigrationVersionSupport> CLASS =
      Class<MigrationVersionSupport>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_helpers_migration_version_support_constructor}
  /// Creates a stateless version helper.
  ///
  /// The type holds no state, so the constructor is `const` and every instance
  /// behaves identically. Engine and validator constructors accept one as a
  /// collaborator and default to a shared instance, so a caller can pass an
  /// explicit helper when constructing them.
  /// {@endtemplate}
  const MigrationVersionSupport();

  /// {@template jetleaf_data_migration_helpers_migration_version_support_baseline_of}
  /// Returns the version recorded by the baseline row in [applied], if any.
  ///
  /// A baseline row marks a database as already migrated up to a version, so
  /// history rows at or below it are treated as applied and skipped by the
  /// engine and validator. This lookup exposes that cutoff.
  ///
  /// ### Parameters
  /// - [applied]: history rows as read from the repository, in repository
  ///   order.
  ///
  /// ### Returns
  /// The parsed version of the first row whose type is [MigrationType.baseline],
  /// or `null` when there is no baseline row or its version text cannot be
  /// parsed.
  ///
  /// ### Behavior
  /// The scan stops at the first baseline row; it does not pick the numerically
  /// largest one. Any later baseline rows are ignored.
  /// {@endtemplate}
  MigrationVersion? baselineOf(List<AppliedMigration> applied) {
    for (final row in applied) {
      if (row.getType() == MigrationType.baseline) {
        return MigrationVersion.tryParse(row.getVersion());
      }
    }
    return null;
  }

  /// {@template jetleaf_data_migration_helpers_migration_version_support_max_applied}
  /// Returns the highest versioned version recorded in [applied].
  ///
  /// It answers "how far has the schema advanced" and is used to reject
  /// out-of-order migrations when out-of-order execution is disabled.
  ///
  /// ### Parameters
  /// - [applied]: history rows, in any order.
  ///
  /// ### Returns
  /// The largest parsed version among rows that are neither
  /// [MigrationType.baseline] nor [MigrationType.repeatable], or `null` when no
  /// such row has a parsable version.
  ///
  /// ### Behavior
  /// Repeatables and baselines are skipped because they carry no forward
  /// version, and rows whose version text does not parse are ignored.
  ///
  /// ### See Also
  /// - [maxAvailable]
  /// {@endtemplate}
  MigrationVersion? maxApplied(List<AppliedMigration> applied) {
    MigrationVersion? max;
    for (final row in applied) {
      if (row.getType() == MigrationType.baseline || row.getType() == MigrationType.repeatable) {
        continue;
      }
      final version = MigrationVersion.tryParse(row.getVersion());
      if (version == null) continue;
      if (max == null || version.compareTo(max) > 0) max = version;
    }
    return max;
  }

  /// {@template jetleaf_data_migration_helpers_migration_version_support_max_available}
  /// Returns the highest versioned version among the supplied [available]
  /// migrations.
  ///
  /// It describes the newest migration the application knows about, and lets
  /// validation classify an applied row as `future` when the row is newer than
  /// anything supplied.
  ///
  /// ### Parameters
  /// - [available]: the resolved migration definitions.
  ///
  /// ### Returns
  /// The largest [Migration.getVersion] among non-repeatable migrations, or
  /// `null` when only repeatables are supplied.
  ///
  /// ### Behavior
  /// Unlike [maxApplied], it reads the version object directly instead of
  /// parsing text and does not special-case baselines; only
  /// [Migration.isRepeatable] is skipped.
  ///
  /// ### See Also
  /// - [maxApplied]
  /// {@endtemplate}
  MigrationVersion? maxAvailable(List<Migration> available) {
    MigrationVersion? max;
    for (final migration in available) {
      if (migration.isRepeatable()) continue;
      final version = migration.getVersion();
      if (max == null || version.compareTo(max) > 0) max = version;
    }
    return max;
  }

  /// {@template jetleaf_data_migration_helpers_migration_version_support_next}
  /// Allocates the next version for a generated migration.
  ///
  /// It finds the highest version across [migrations], then increments the last
  /// segment of that version, so `2.1` becomes `2.2` and `3` becomes `4`.
  ///
  /// ### Parameters
  /// - [migrations]: definitions and history adapters whose versions should be
  ///   considered.
  ///
  /// ### Returns
  /// The incremented version, or `1` (a single segment) when no versioned
  /// migration is present.
  ///
  /// ### Behavior
  /// Repeatable migrations are skipped and unparsable versions are ignored.
  /// The inputs are not mutated: the segments are copied before the last one is
  /// incremented.
  ///
  /// ### Example
  /// ```dart
  /// const support = MigrationVersionSupport();
  /// support.next(const <Migration>[]); // MigrationVersion.parse('1')
  /// ```
  /// {@endtemplate}
  MigrationVersion next(List<Migration> migrations) {
    MigrationVersion? max;
    for (final migration in migrations) {
      if (migration.isRepeatable()) continue;
      final version = MigrationVersion.tryParse(migration.getVersion().getValue());
      if (version == null) continue;
      if (max == null || version.compareTo(max) > 0) max = version;
    }

    if (max == null) {
      return MigrationVersion(const [1]);
    }

    final segments = [...max.getSegments()];
    segments[segments.length - 1] += 1;
    return MigrationVersion(segments);
  }

  @override
  List<Object?> equalizedProperties() => [runtimeType];
}