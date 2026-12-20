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

import 'abstract_migration_engine.dart';

/// {@template jetleaf_default_migration_engine}
/// Concrete [AbstractMigrationEngine] supplied by `DefaultMigrationEngineFactory`.
/// {@endtemplate}
final class DefaultMigrationEngine extends AbstractMigrationEngine {
  /// Reflective [Class] handle for [DefaultMigrationEngine].
  static final Class<DefaultMigrationEngine> CLASS = Class<DefaultMigrationEngine>(null, PackageNames.DATA);
  /// {@macro jetleaf_default_migration_engine}
  DefaultMigrationEngine({
    required super.client,
    required super.dialect,
    required super.historyRepository,
    super.lockManager,
    super.sources,
    super.resolver,
    super.checksum,
    super.callbacks,
    super.properties,
    super.operationsFactory,
    super.placeholders,
    super.generator,
    super.entityTypeProvider,
    super.versionSupport,
  });
}
