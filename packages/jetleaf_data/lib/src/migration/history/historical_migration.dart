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

/// {@template jetleaf_historical_migration}
/// Adapter that represents a schema-history row whose migration definition is
/// no longer supplied by any source.
///
/// Used by validation and info so missing/failed rows can flow through APIs
/// that require a [Migration].
/// {@endtemplate}
final class HistoricalMigration extends Migration {
  /// Reflective [Class] handle for [HistoricalMigration].
  static final Class<HistoricalMigration> CLASS =
      Class<HistoricalMigration>(null, PackageNames.DATA);

  final AppliedMigration _row;

  /// {@macro jetleaf_historical_migration}
  HistoricalMigration(this._row);

  /// Returns the history row backing this adapter.
  AppliedMigration getRow() => _row;

  @override
  MigrationVersion getVersion() =>
      MigrationVersion.tryParse(_row.getVersion()) ?? MigrationVersion(const [0], 'historical');

  @override
  MigrationType getType() => _row.getType();

  @override
  String getId() => _row.getVersion();

  @override
  String getDescription() => _row.getDescription() ?? _row.getVersion();

  @override
  Future<void> up(MigrationOperations operations) async {}

  @override
  List<Object?> equalizedProperties() => [_row];
}
