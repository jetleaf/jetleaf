// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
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
import '../generation/migration_generator.dart';

/// {@template jetleaf_data_migration_configuration_migration_customization_migration_customization}
/// The mutable bag of engine collaborators.
///
/// The migration initializer assembles it (resolving one pod per collaborator),
/// hands it to every migration configurer, and finally passes it to the engine
/// factory, which builds the engine from it.
///
/// Two kinds of member:
/// - [sources] and [callbacks] are final lists. [sources] is growable;
///   [callbacks] is fixed-length when supplied by the default initializer, so
///   configurers should replace entries rather than add or remove them.
/// - every other collaborator is a replaceable field; configurers assign a
///   different implementation.
///
/// ### See Also
/// - [MigrationConfigurer]
/// - [MigrationProperties]
/// {@endtemplate}
final class MigrationCustomization with EqualsAndHashCode {
  /// {@template jetleaf_data_migration_configuration_migration_customization_class}
  /// Reflective [Class] handle for [MigrationCustomization].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()` comparisons
  /// and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [MigrationCustomization]
  /// {@endtemplate}
  static final Class<MigrationCustomization> CLASS = Class<MigrationCustomization>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_configuration_migration_customization_sources}
  /// Migration sources, in resolution order.
  ///
  /// A [MigrationSource] contributes the available migration entries (for
  /// example from the filesystem). The list is growable, so a configurer can
  /// add or remove a source before the engine is built.
  /// {@endtemplate}
  final List<MigrationSource> sources;

  /// {@template jetleaf_data_migration_configuration_migration_customization_callbacks}
  /// Callbacks, executed in ascending callback order.
  ///
  /// Each [MigrationCallback] receives lifecycle hooks around a run and around
  /// each migration. The engine sorts this list by `getOrder()`.
  ///
  /// Whether it is growable depends on who supplied it: the default
  /// initializer passes a fixed-length list, so adding or removing entries
  /// throws `UnsupportedError` there. Replace an element instead.
  /// {@endtemplate}
  final List<MigrationCallback> callbacks;

  /// {@template jetleaf_data_migration_configuration_migration_customization_history_repository}
  /// The repository that reads and writes migration history.
  ///
  /// It records applied, failed and baseline rows and answers what has run.
  /// Required: there is no default.
  /// {@endtemplate}
  MigrationHistoryRepository historyRepository;

  /// {@template jetleaf_data_migration_configuration_migration_customization_lock_manager}
  /// Coordinates exclusive access between migration processes.
  ///
  /// Defaults to [NoOpMigrationLockManager], which takes no lock. Replace it
  /// when several instances could migrate the same database.
  /// {@endtemplate}
  MigrationLockManager lockManager;

  /// {@template jetleaf_data_migration_configuration_migration_customization_resolver}
  /// Decides which migrations are pending and in what order.
  ///
  /// Defaults to [DefaultMigrationResolver].
  /// {@endtemplate}
  MigrationResolver resolver;

  /// {@template jetleaf_data_migration_configuration_migration_customization_checksum}
  /// Fingerprints migrations for history integrity checks.
  ///
  /// Defaults to [FnV1aMigrationChecksum].
  /// {@endtemplate}
  MigrationChecksum checksum;

  /// {@template jetleaf_data_migration_configuration_migration_customization_operations_factory}
  /// Creates the operations handle migrations execute with.
  ///
  /// Defaults to [ClientMigrationOperationsFactory].
  /// {@endtemplate}
  MigrationOperationsFactory operationsFactory;

  /// {@template jetleaf_data_migration_configuration_migration_customization_placeholders}
  /// Replaces placeholders in migration scripts.
  ///
  /// Required: there is no default.
  /// {@endtemplate}
  PlaceholderReplacer placeholders;

  /// {@template jetleaf_data_migration_configuration_migration_customization_strategy}
  /// The strategy the initializer invokes.
  ///
  /// Defaults to [DefaultMigrationStrategy], which dispatches on the
  /// configured mode.
  /// {@endtemplate}
  MigrationStrategy strategy;

  /// {@template jetleaf_data_migration_configuration_migration_customization_generator}
  /// Optional entity-driven migration generator.
  ///
  /// When present, the engine can generate migration scripts from the
  /// difference between entities and the recorded schema snapshot.
  /// {@endtemplate}
  MigrationGenerator? generator;

  /// {@template jetleaf_data_migration_configuration_migration_customization_entity_type_provider}
  /// Optional provider of entity types for [generator].
  ///
  /// It is a function so the set can be resolved lazily, at generation time,
  /// rather than at configuration time.
  /// {@endtemplate}
  Iterable<Type> Function()? entityTypeProvider;

  /// {@template jetleaf_data_migration_configuration_migration_customization_constructor}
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
  /// ### See Also
  /// - [MigrationCustomization]
  /// {@endtemplate}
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