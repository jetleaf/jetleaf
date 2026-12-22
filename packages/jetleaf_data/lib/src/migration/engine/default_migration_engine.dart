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

import './abstract_migration_engine.dart';

/// {@template jetleaf_data_migration_engine_default_migration_engine_type}
/// The concrete migration engine supplied by `DefaultMigrationEngineFactory`.
///
/// It adds no behavior of its own: the lifecycle (resolve, validate, lock,
/// apply, record, maintain, generate) lives in [AbstractMigrationEngine]. This
/// class only makes that implementation instantiable and forwards every
/// collaborator to it.
///
/// Normally you get one from the factory rather than constructing it directly.
/// {@endtemplate}
final class DefaultMigrationEngine extends AbstractMigrationEngine {
  /// {@template jetleaf_data_migration_engine_default_migration_engine_class}
  /// Reflective [Class] handle for [DefaultMigrationEngine].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<DefaultMigrationEngine> CLASS = Class<DefaultMigrationEngine>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_engine_default_migration_engine_constructor}
  /// Creates the engine, forwarding every collaborator to
  /// [AbstractMigrationEngine].
  ///
  /// ### Parameters
  /// - [client], [dialect], [historyRepository]: required.
  /// - [lockManager], [sources], [resolver], [checksum], [callbacks],
  ///   [properties], [operationsFactory], [placeholders], [generator],
  ///   [entityTypeProvider], [versionSupport]: optional, with the base class
  ///   defaults.
  ///
  /// {@macro jetleaf_data_migration_engine_default_migration_engine_type}
  ///
  /// ### See Also
  /// - [AbstractMigrationEngine] for the lifecycle it inherits.
  /// - `DefaultMigrationEngineFactory` for the usual way to obtain one.
  /// {@endtemplate}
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