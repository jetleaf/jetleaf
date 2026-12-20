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

import './schema_snapshot.dart';

/// {@template jetleaf_schema_snapshot_repository}
/// Persists the last known [SchemaSnapshot] used for entity-driven migration
/// generation.
///
/// A snapshot is the application's memory of the schema it believes is
/// applied. Generation diffs the current entity model against it, and after a
/// successful apply the new snapshot is saved back, so the next run starts from
/// the applied state instead of relying on the live database alone. That is why
/// loading returns `null` rather than an error for a brand-new project: there
/// is simply no memory yet.
///
/// Implementations decide where the snapshot lives: a JSON file, memory or a
/// remote store. The built-in ones are [InMemorySchemaSnapshotRepository] and
/// [FileSchemaSnapshotRepository].
///
/// ### Contract and invariants
/// - [load] returns `null` when nothing has been stored yet; callers treat that
///   as an empty schema.
/// - [save] replaces the previous value; it never appends.
/// - [clear] leaves the repository in the same state as before the first save.
///
/// ### See Also
/// - [SchemaSnapshot]
/// - [MigrationGenerator], the consumer that loads and saves snapshots.
/// {@endtemplate}
abstract interface class SchemaSnapshotRepository {
  /// {@template jetleaf_schema_snapshot_repository_class}
  /// Reflective [Class] handle for [SchemaSnapshotRepository].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it identifies the
  /// type in the materialized runtime registry so `Class<T>()` comparisons and
  /// lookups work without `dart:mirrors`.
  /// {@endtemplate}
  static final Class<SchemaSnapshotRepository> CLASS = Class<SchemaSnapshotRepository>(null, PackageNames.DATA);

  /// {@template jetleaf_schema_snapshot_repository_load}
  /// Loads the stored snapshot, or `null` if none has been written yet.
  ///
  /// ### Returns
  /// The last saved [SchemaSnapshot], or `null` when the repository is empty:
  /// nothing saved yet, cleared, or the backing resource is missing. Callers
  /// treat `null` as an empty schema and diff against an empty snapshot.
  ///
  /// Implementations should not throw for an absent snapshot; a missing file
  /// or document is an empty repository, not a failure.
  /// {@endtemplate}
  Future<SchemaSnapshot?> load();

  /// {@template jetleaf_schema_snapshot_repository_save}
  /// Stores [snapshot], replacing any previous value.
  ///
  /// ### Parameters
  /// - [snapshot]: the snapshot to persist; it describes the schema after a
  ///   successful apply.
  ///
  /// ### Behavior
  /// Implementations overwrite the existing value rather than appending. A
  /// persistence failure is reported to the caller, because a lost snapshot
  /// makes the next run regenerate the same change.
  /// {@endtemplate}
  Future<void> save(SchemaSnapshot snapshot);

  /// {@template jetleaf_schema_snapshot_repository_clear}
  /// Removes the stored snapshot.
  ///
  /// Afterwards [load] returns `null` until the next [save]. Use it to reset
  /// generation, for example in tests or after dropping the schema.
  /// {@endtemplate}
  Future<void> clear();
}
