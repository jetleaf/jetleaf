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

import 'schema_snapshot.dart';
import 'schema_snapshot_repository.dart';

/// {@template jetleaf_in_memory_schema_snapshot_repository}
/// Process-local [SchemaSnapshotRepository], useful for tests and for
/// single-run generation where the snapshot need not survive a restart.
/// {@endtemplate}
final class InMemorySchemaSnapshotRepository implements SchemaSnapshotRepository {
  /// Reflective [Class] handle for [InMemorySchemaSnapshotRepository].
  static final Class<InMemorySchemaSnapshotRepository> CLASS = Class<InMemorySchemaSnapshotRepository>(null, PackageNames.DATA);
  SchemaSnapshot? _snapshot;

  /// {@macro jetleaf_in_memory_schema_snapshot_repository}
  InMemorySchemaSnapshotRepository([this._snapshot]);

  @override
  Future<SchemaSnapshot?> load() async => _snapshot;

  @override
  Future<void> save(SchemaSnapshot snapshot) async => _snapshot = snapshot;

  @override
  Future<void> clear() async => _snapshot = null;
}
