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

import '../core/migration_models.dart';
import 'migration_engine.dart';

/// {@template jetleaf_migration_generation_engine}
/// Engine capability that generates migrations from entity changes.
/// {@endtemplate}
abstract interface class MigrationGenerationEngine implements MigrationEngine {
  /// Generates a migration from entity changes and applies it.
  Future<MigrationResult> generate(Iterable<Type> entityTypes);
}
