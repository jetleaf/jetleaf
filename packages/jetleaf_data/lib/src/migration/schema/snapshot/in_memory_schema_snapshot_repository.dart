import 'package:jetleaf_core/lang.dart';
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

import './schema_snapshot.dart';
import './schema_snapshot_repository.dart';

/// {@template jetleaf_in_memory_schema_snapshot_repository}
/// Process-local [SchemaSnapshotRepository] backed by a single nullable field.
///
/// It exists for tests and for single-run generation, where the snapshot only
/// has to live as long as the object: nothing is serialized, so the value that
/// [load] returns is the exact [SchemaSnapshot] instance that [save] received.
/// Because there is no I/O, every operation completes immediately and none of
/// them can fail.
///
/// Unlike [FileSchemaSnapshotRepository], there is no "supported location"
/// check: loading before the first save returns `null`, and the optional
/// constructor argument lets a test seed the initial state without a prior
/// save.
///
/// ### Contract and invariants
/// - [load] returns the last saved instance, or `null` when none was saved or
///   after [clear].
/// - [save] replaces the stored reference; it never merges snapshots.
/// - [clear] leaves the repository equivalent to a freshly constructed one.
///
/// ### See Also
/// - [FileSchemaSnapshotRepository] for a durable JSON-backed store.
/// - [SchemaSnapshot]
/// {@endtemplate}
final class InMemorySchemaSnapshotRepository implements SchemaSnapshotRepository {
  /// {@template jetleaf_in_memory_schema_snapshot_repository_class}
  /// Reflective [Class] handle for [InMemorySchemaSnapshotRepository].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it identifies the
  /// type in the materialized runtime registry so `Class<T>()` comparisons and
  /// lookups work without `dart:mirrors`. The container reads the handle when
  /// it registers or resolves the repository by type.
  /// {@endtemplate}
  static final Class<InMemorySchemaSnapshotRepository> CLASS = Class<InMemorySchemaSnapshotRepository>(null, PackageNames.DATA);

  /// {@template jetleaf_in_memory_schema_snapshot_repository_snapshot_field}
  /// The most recently saved snapshot, or `null` before the first save and
  /// after a [clear].
  ///
  /// It holds the object itself, not a copy, so callers of [load] share the
  /// same instance that was passed to [save]. It can be seeded through the
  /// constructor.
  /// {@endtemplate}
  SchemaSnapshot? _snapshot;

  /// {@template jetleaf_in_memory_schema_snapshot_repository_constructor}
  /// Creates an in-memory repository, optionally pre-seeded with a snapshot.
  ///
  /// ### Parameters
  /// - [_snapshot]: the initial value returned by the first [load]. Omit it to
  ///   start empty, in which case the first load returns `null` until a save.
  ///
  /// The argument is positional and optional, and it is stored by reference.
  /// {@endtemplate}
  InMemorySchemaSnapshotRepository([this._snapshot]);

  @override
  Future<SchemaSnapshot?> load() async => _snapshot;

  @override
  Future<void> save(SchemaSnapshot snapshot) async => _snapshot = snapshot;

  @override
  Future<void> clear() async => _snapshot = null;
}
