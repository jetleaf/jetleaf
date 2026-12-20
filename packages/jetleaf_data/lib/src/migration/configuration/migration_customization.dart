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

import '../callback/migration_callback.dart';
import '../checksum/migration_checksum.dart';
import '../history/migration_history_repository.dart';
import '../lock/migration_lock_manager.dart';
import '../operations/migration_operations_factory.dart';
import '../resolver/migration_resolver.dart';
import '../source/migration_source.dart';
import '../strategy/migration_strategy.dart';
import '../operations/client_migration_operations_factory.dart';
import '../resolver/default_migration_resolver.dart';
import '../strategy/default_migration_strategy.dart';
import '../checksum/fnv1a_migration_checksum.dart';
import '../lock/noop_migration_lock_manager.dart';
import '../helpers/placeholder_replacer.dart';
import '../schema/migration/entity_migration_generator.dart';

/// {@template jetleaf_migration_customization}
/// The mutable bag of engine collaborators.
///
/// The migration initializer assembles it (resolving one pod per collaborator),
/// hands it to every migration configurer, and finally passes it to the engine
/// factory, which builds the engine from it.
///
/// Two kinds of member:
/// - `sources` and `callbacks` are final lists. `sources` is growable;
///   `callbacks` is fixed-length when supplied by the default initializer, so
///   configurers should replace entries rather than add or remove them.
/// - every other collaborator is a replaceable field; configurers assign a
///   different implementation.
///
/// ### See Also
/// - `MigrationConfigurer` in `migration_configurer.dart`.
/// - `MigrationEngineFactory` in `../engine/`.
/// {@endtemplate}
final class MigrationCustomization with EqualsAndHashCode {
  /// Reflective [Class] handle for [MigrationCustomization].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<MigrationCustomization> CLASS = Class<MigrationCustomization>(null, PackageNames.DATA);

  /// Migration sources, in resolution order.
  ///
  /// A [MigrationSource] contributes the available migration entries (for
  /// example from the filesystem). The list is growable, so a configurer can
  /// add or remove a source before the engine is built.
  final List<MigrationSource> sources;

  /// Callbacks, executed in ascending callback order.
  ///
  /// Each [MigrationCallback] receives lifecycle hooks around a run and around
  /// each migration. The engine sorts this list by `getOrder()`.
  ///
  /// Whether it is growable depends on who supplied it: the default
  /// initializer passes a fixed-length list, so adding or removing entries
  /// throws `UnsupportedError` there. Replace an element instead.
  final List<MigrationCallback> callbacks;

  /// The repository that reads and writes migration history.
  ///
  /// It records applied, failed and baseline rows and answers what has run.
  /// Required: there is no default.
  MigrationHistoryRepository historyRepository;

  /// Coordinates exclusive access between migration processes.
  ///
  /// Defaults to [NoOpMigrationLockManager], which takes no lock. Replace it
  /// when several instances could migrate the same database.
  MigrationLockManager lockManager;

  /// Decides which migrations are pending and in what order.
  ///
  /// Defaults to [DefaultMigrationResolver].
  MigrationResolver resolver;

  /// Fingerprints migrations for history integrity checks.
  ///
  /// Defaults to [FnV1aMigrationChecksum].
  MigrationChecksum checksum;

  /// Creates the operations handle migrations execute with.
  ///
  /// Defaults to [ClientMigrationOperationsFactory].
  MigrationOperationsFactory operationsFactory;

  /// Replaces placeholders in migration scripts.
  ///
  /// Required: there is no default.
  PlaceholderReplacer placeholders;

  /// The strategy the initializer invokes.
  ///
  /// Defaults to [DefaultMigrationStrategy], which dispatches on the
  /// configured mode.
  MigrationStrategy strategy;

  /// Optional entity-driven migration generator.
  ///
  /// When present, the engine can generate migration scripts from the
  /// difference between entities and the recorded schema snapshot.
  MigrationGenerator? generator;

  /// Optional provider of entity types for [generator].
  ///
  /// It is a function so the set can be resolved lazily, at generation time,
  /// rather than at configuration time.
  Iterable<Type> Function()? entityTypeProvider;

  /// Creates the customization bag.
  ///
  /// ### Parameters
  /// - [historyRepository]: required; the history store.
  /// - [placeholders]: required; the placeholder replacer.
  /// - [sources]: migration sources; defaults to an empty growable list.
  /// - [callbacks]: lifecycle callbacks; defaults to an empty growable list.
  /// - [lockManager]: defaults to [NoOpMigrationLockManager].
  /// - [resolver]: defaults to [DefaultMigrationResolver].
  /// - [checksum]: defaults to [FnV1aMigrationChecksum].
  /// - [operationsFactory]: defaults to [ClientMigrationOperationsFactory].
  /// - [strategy]: defaults to [DefaultMigrationStrategy].
  /// - [generator], [entityTypeProvider]: optional generation support.
  ///
  /// ### Notes
  /// The defaults mostly mirror what the initializer resolves when no
  /// application pod overrides them. The exception is [lockManager]: the
  /// initializer chooses a table lock for SQL dialects and a no-op otherwise,
  /// while this constructor always defaults to the no-op.
  ///
  /// {@macro jetleaf_migration_customization}
  MigrationCustomization({
    required this.historyRepository,
    required this.placeholders,
    List<MigrationSource>? sources,
    List<MigrationCallback>? callbacks,
    MigrationLockManager? lockManager,
    MigrationResolver? resolver,
    MigrationChecksum? checksum,
    MigrationOperationsFactory? operationsFactory,
    MigrationStrategy? strategy,
    this.generator,
    this.entityTypeProvider,
  })  : sources = sources ?? [],
        callbacks = callbacks ?? [],
        lockManager = lockManager ?? NoOpMigrationLockManager(),
        resolver = resolver ?? const DefaultMigrationResolver(),
        checksum = checksum ?? const FnV1aMigrationChecksum(),
        operationsFactory = operationsFactory ?? const ClientMigrationOperationsFactory(),
        strategy = strategy ?? const DefaultMigrationStrategy();

  @override
  List<Object?> equalizedProperties() => [
    sources,
    callbacks,
    historyRepository,
    lockManager,
    resolver,
    checksum,
    operationsFactory,
    placeholders,
    strategy,
    generator,
  ];
}
