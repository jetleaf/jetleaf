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

import 'schema_snapshot.dart';

/// {@template jetleaf_schema_snapshot_repository}
/// Persists the last known [SchemaSnapshot] used for entity-driven migration
/// generation.
/// {@endtemplate}
abstract interface class SchemaSnapshotRepository {
  /// Reflective [Class] handle for [SchemaSnapshotRepository].
  static final Class<SchemaSnapshotRepository> CLASS = Class<SchemaSnapshotRepository>(null, PackageNames.DATA);

  /// Loads the stored snapshot, or `null` if none has been written yet.
  Future<SchemaSnapshot?> load();

  /// Stores [snapshot], replacing any previous value.
  Future<void> save(SchemaSnapshot snapshot);

  /// Removes the stored snapshot.
  Future<void> clear();
}
