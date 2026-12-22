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

/// {@template jetleaf_data_migration_history_historical_migration}
/// Adapter that presents one schema-history row as a [Migration].
///
/// A history row outlives the migration definition that created it: the
/// migration may be deleted, renamed or moved out of the scanned locations
/// while its row stays in the history table. Validation, `info` and repair
/// still have to describe such rows, and their APIs are written against
/// [Migration] rather than [AppliedMigration]. This class bridges the two by
/// wrapping the row and answering the migration contract from the recorded
/// values.
///
/// It is a read-only view:
/// - [getVersion] parses the stored version text with
///   [MigrationVersion.tryParse] and falls back to version `0` with the
///   description `historical` when the text cannot be parsed;
/// - [getType] and [getId] delegate to the row;
/// - [getDescription] returns the row's description, or its version text when
///   the row has none;
/// - [up] is overridden as a no-op, so executing an adapter by mistake does not
///   change the database.
///
/// ### Contract and invariants
/// - The wrapped row is never copied or mutated; [getRow] returns it as given.
/// - Equality is based on the wrapped row, so two adapters for the same row are
///   equal.
///
/// ### Example
/// ```dart
/// final row = AppliedMigration(
///   version: '1.2',
///   description: 'add users table',
///   type: MigrationType.versioned,
///   checksum: '9f2c41ab',
/// );
/// final migration = HistoricalMigration(row);
///
/// print(migration.getVersion().getValue()); // 1.2
/// print(migration.getDescription());        // add users table
/// ```
///
/// ### See Also
/// - [Migration]
/// - [AppliedMigration]
/// - [MigrationState]
/// {@endtemplate}
final class HistoricalMigration extends Migration {
  /// {@template jetleaf_data_migration_history_historical_migration_class}
  /// Reflective [Class] handle for [HistoricalMigration].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it carries the runtime
  /// type and the package that owns it, so registry lookups and `Class<T>()`
  /// comparisons work without mirrors.
  ///
  /// The descriptor is created once on first access and shared afterwards, and
  /// it is registered under [PackageNames.DATA].
  ///
  /// ### See Also
  /// - [Migration]
  /// {@endtemplate}
  static final Class<HistoricalMigration> CLASS = Class<HistoricalMigration>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_history_historical_migration_row}
  /// The history row this adapter exposes.
  ///
  /// It holds the version, type, description, checksum and timestamps recorded
  /// when the migration ran. The adapter delegates to it and returns it
  /// unchanged from [getRow]; nothing in this class writes to it.
  /// {@endtemplate}
  final AppliedMigration _row;

  /// {@template jetleaf_data_migration_history_historical_migration_constructor}
  /// Wraps a history row as a [Migration].
  ///
  /// The constructor stores the row without validating it, so an empty or
  /// malformed version is only noticed when the version is read, where it
  /// falls back to `0`/`historical`.
  ///
  /// ### Parameters
  /// - [_row]: the history record whose version, type and description the
  ///   adapter exposes.
  ///
  /// ### Example
  /// ```dart
  /// final historical = HistoricalMigration(appliedRow);
  /// print(historical.getRow().getVersion());
  /// ```
  /// {@endtemplate}
  HistoricalMigration(this._row);

  /// {@template jetleaf_data_migration_history_historical_migration_get_row}
  /// Returns the history row backing this adapter.
  ///
  /// The `info` and validation paths read it to report the recorded state,
  /// such as the stored checksum and installation time, which the [Migration]
  /// contract does not expose.
  ///
  /// ### Returns
  /// The [AppliedMigration] passed to the constructor, unchanged.
  ///
  /// ### See Also
  /// - [AppliedMigration]
  /// {@endtemplate}
  AppliedMigration getRow() => _row;

  @override
  MigrationVersion getVersion() => MigrationVersion.tryParse(_row.getVersion()) ?? MigrationVersion(const [0], 'historical');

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