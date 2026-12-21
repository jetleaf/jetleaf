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

import 'package:jetleaf_core/core.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/logging.dart';

import '../../../core/context/repository_context.dart';
import '../../../core/context/repository_context_participant.dart';
import '../../../dialect/base/database_dialect.dart';
import '../../../dialect/registry/default_dialect_registry.dart';
import '../../../dialect/registry/dialect_registry.dart';
import '../../../driver/pool/connection_pool.dart';
import '../../../driver/client/database_client.dart';
import '../../../mapping/default_entity_metadata_registry.dart';
import '../../../mapping/entity_metadata_registry.dart';
import '../../../mapping/entity_type_discoverer.dart';
import './schema_synchronizer.dart';
import './schema_synchronizer_factory.dart';

/// {@template jetleaf_schema_synchronization_participant}
/// Applies `ddl-auto` schema synchronization as a [RepositoryContextParticipant].
///
/// Running as a participant removes the direct `core` → `migration/schema`
/// dependency and lets the synchronization run after migrations.
/// {@endtemplate}
final class SchemaSynchronizationParticipant implements RepositoryContextParticipant, ApplicationContextAware {
  /// {@template jetleaf_schema_synchronization_participant_class}
  /// Reflective [Class] handle for [SchemaSynchronizationParticipant].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it pairs the runtime
  /// type with the package that owns it, so the repository-context participant
  /// registry and `Class<T>()` comparisons can identify this participant
  /// without `dart:mirrors`.
  ///
  /// ### See Also
  /// - [RepositoryContextParticipant]
  /// {@endtemplate}
  static final Class<SchemaSynchronizationParticipant> CLASS = Class<SchemaSynchronizationParticipant>(null, PackageNames.DATA);

  /// {@template jetleaf_schema_synchronization_participant_context}
  /// The application context injected before the repository context is ready.
  ///
  /// It is `null` until [setApplicationContext] is called. [_synchronize]
  /// reads the environment, connection pool or client, dialect, metadata
  /// registry and factory from it, and returns without doing anything while
  /// it is still `null`.
  /// {@endtemplate}
  ApplicationContext? _context;

  /// {@template jetleaf_schema_synchronization_participant_synchronizer}
  /// The synchronizer created by the last synchronization, if any.
  ///
  /// It is retained so [onRepositoryContextDestroy] can drop every table in
  /// `create-drop` mode. It is replaced on each successful [_synchronize] and
  /// stays `null` until one runs.
  /// {@endtemplate}
  SchemaSynchronizer? _synchronizer;

  /// {@template jetleaf_schema_synchronization_participant_entities}
  /// The entity types discovered by the last synchronization.
  ///
  /// It starts empty and is replaced after discovery. [onRepositoryContextDestroy]
  /// drops exactly these tables, so it must reflect what [_synchronize]
  /// actually created.
  /// {@endtemplate}
  List<Type> _entities = const [];

  /// {@template jetleaf_schema_synchronization_participant_discoverer}
  /// The discoverer that finds `@Entity` types in the application context.
  ///
  /// It is stateless and held as a constant, so it is shared safely between
  /// synchronization runs.
  /// {@endtemplate}
  final EntityTypeDiscoverer _discoverer = const EntityTypeDiscoverer();

  /// {@template jetleaf_schema_synchronization_participant_logger}
  /// Logger for synchronization warnings.
  ///
  /// It currently reports the refusal of destructive modes on hot reload,
  /// where the run is downgraded to [DdlAutoMode.update] to avoid data loss.
  /// {@endtemplate}
  final Log _logger = LogFactory.getLog('schemaSynchronization');


  /// {@macro jetleaf_schema_synchronization_participant}
  SchemaSynchronizationParticipant();

  @override
  void setApplicationContext(ApplicationContext applicationContext) => _context = applicationContext;

  @override
  int getOrder() => 10;

  @override
  Future<void> onRepositoryContextReady(RepositoryContext context) async {
    await _synchronize(hotReload: false);
  }

  @override
  Future<void> onRepositoryContextHotReload(RepositoryContext context, HotReloadDelta delta) async {
    await _synchronize(hotReload: true);
  }

  @override
  Future<void> onRepositoryContextDestroy(RepositoryContext context) async {
    final synchronizer = _synchronizer;
    if (synchronizer != null && synchronizer.getMode() == DdlAutoMode.createDrop && _entities.isNotEmpty) {
      await synchronizer.dropAll(_entities);
    }
  }

  /// {@template jetleaf_schema_synchronization_participant_synchronize}
  /// Runs one schema synchronization pass for the configured `ddl-auto` mode.
  ///
  /// The method resolves everything it needs from [_context] and returns early
  /// when a piece is missing, so a partially configured application simply
  /// skips synchronization:
  /// 1. Reads `jetleaf.data.ddl-auto` and parses it with [DdlAutoMode.parse],
  ///    defaulting to [DdlAutoMode.update] when the property is absent.
  ///    [DdlAutoMode.none] and [DdlAutoMode.generate] return immediately.
  /// 2. On hot reload, downgrades [DdlAutoMode.create] and
  ///    [DdlAutoMode.createDrop] to [DdlAutoMode.update], logging a warning,
  ///    because recreating tables would lose data.
  /// 3. Resolves a [ConnectionPool] or a [DatabaseClient]; returns when
  ///    neither is registered.
  /// 4. Resolves a [DatabaseDialect], or the default one from the
  ///    [DialectRegistry]; returns when no dialect is available.
  /// 5. Resolves an [EntityMetadataRegistry], falling back to the shared
  ///    default instance.
  /// 6. Discovers entity types and returns when there are none.
  /// 7. Resolves a [SchemaSynchronizerFactory], falling back to a default
  ///    instance, creates a synchronizer with the resolved resources and runs
  ///    [SchemaSynchronizer.synchronize].
  ///
  /// The created synchronizer and the discovered entities are stored in
  /// [_synchronizer] and [_entities] before the run, so a later destroy can
  /// drop the tables.
  ///
  /// ### Parameters
  /// - [hotReload]: `true` when triggered by a hot reload, which restricts the
  ///   allowed modes.
  ///
  /// ### Throws
  /// Whatever the synchronizer throws while applying DDL.
  /// {@endtemplate}
  Future<void> _synchronize({required bool hotReload}) async {
    final applicationContext = _context;
    if (applicationContext == null) return;

    final configuredMode = applicationContext.getEnvironment().getProperty('jetleaf.data.ddl-auto');
    var mode = configuredMode != null ? DdlAutoMode.parse(configuredMode) : DdlAutoMode.update;
    if (mode == DdlAutoMode.none || mode == DdlAutoMode.generate) {
      return;
    }

    if (hotReload && (mode == DdlAutoMode.create || mode == DdlAutoMode.createDrop)) {
      _logger.warn('Refusing ${mode.name} on hot reload to avoid data loss; using update instead');
      mode = DdlAutoMode.update;
    }

    ConnectionPool? pool;
    DatabaseClient? client;
    if (await applicationContext.containsType(ConnectionPool.CLASS)) {
      pool = await applicationContext.get(ConnectionPool.CLASS);
    } else if (await applicationContext.containsType(DatabaseClient.CLASS)) {
      client = await applicationContext.get(DatabaseClient.CLASS);
    } else {
      return;
    }

    DatabaseDialect? dialect;
    if (await applicationContext.containsType(DatabaseDialect.CLASS)) {
      dialect = await applicationContext.get(DatabaseDialect.CLASS);
    } else {
      final registry = await applicationContext.containsType(DialectRegistry.CLASS)
        ? await applicationContext.get(DialectRegistry.CLASS)
        : DefaultDialectRegistry.getSharedInstance();
      dialect = registry.getDefaultDialect();
    }
    if (dialect == null) return;

    final metadataRegistry = await applicationContext.containsType(EntityMetadataRegistry.CLASS)
      ? await applicationContext.get(EntityMetadataRegistry.CLASS)
      : DefaultEntityMetadataRegistry.getSharedInstance();

    final entityTypes = _discoverer.discoverFrom(applicationContext).toList(growable: false);
    if (entityTypes.isEmpty) return;

    final factory = await applicationContext.containsType(SchemaSynchronizerFactory.CLASS)
      ? await applicationContext.get(SchemaSynchronizerFactory.CLASS)
      : const DefaultSchemaSynchronizerFactory();

    final synchronizer = factory.create(
      client: client,
      connectionFactory: pool,
      dialect: dialect,
      metadataRegistry: metadataRegistry,
      mode: mode,
    );

    _synchronizer = synchronizer;
    _entities = entityTypes;
    await synchronizer.synchronize(entityTypes);
  }
}