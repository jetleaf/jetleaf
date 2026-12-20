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

import '../core/migration_models.dart';

/// {@template jetleaf_migration_history_repository}
/// Persists the schema history (the Flyway `flyway_schema_history`
/// equivalent).
///
/// The default SQL implementation stores rows in a configurable table; the
/// document implementation stores the same rows in a collection. Both are
/// replaceable pods.
/// {@endtemplate}
abstract interface class MigrationHistoryRepository {
  /// Reflective [Class] handle for [MigrationHistoryRepository].
  static final Class<MigrationHistoryRepository> CLASS = Class<MigrationHistoryRepository>(null, PackageNames.DATA);

  /// Creates the history table/collection if it does not exist.
  Future<void> ensureInitialized();

  /// Returns `true` if the history table/collection already exists.
  Future<bool> exists();

  /// Returns every history row ordered by installation time.
  Future<List<AppliedMigration>> findAll();

  /// Inserts a successful history row.
  Future<void> recordApplied(AppliedMigration migration);

  /// Inserts a failed history row so the failure survives a restart.
  Future<void> recordFailed(AppliedMigration migration);

  /// Removes the row identified by [version].
  Future<void> remove(String version);

  /// Replaces the checksum of an existing row.
  Future<void> updateChecksum(String version, String checksum);

  /// Removes the history table/collection entirely.
  Future<void> drop();
}
