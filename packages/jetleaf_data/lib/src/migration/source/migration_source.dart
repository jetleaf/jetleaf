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

/// {@template jetleaf_migration_source}
/// Supplies [Migration]s to the migration engine.
///
/// Implementations are registered as pods and composed by
/// `CompositeMigrationSource`, so applications can contribute migrations from
/// Dart classes, SQL files, or generated schema diffs without changing the
/// engine.
/// {@endtemplate}
abstract interface class MigrationSource {
  /// Reflective [Class] handle for [MigrationSource].
  static final Class<MigrationSource> CLASS = Class<MigrationSource>(null, PackageNames.DATA);

  /// Returns a short diagnostic name for this source.
  String getName();

  /// Resolves all migrations currently available from this source.
  Future<List<Migration>> resolve();
}
