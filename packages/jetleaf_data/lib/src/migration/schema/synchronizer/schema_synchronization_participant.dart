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
import 'schema_synchronizer.dart';
import 'schema_synchronizer_factory.dart';

/// {@template jetleaf_schema_synchronization_participant}
/// Applies `ddl-auto` schema synchronization as a [RepositoryContextParticipant].
///
/// Running as a participant removes the direct `core` → `migration/schema`
/// dependency and lets the synchronization run after migrations.
/// {@endtemplate}
final class SchemaSynchronizationParticipant implements RepositoryContextParticipant, ApplicationContextAware {
  /// Reflective [Class] handle for [SchemaSynchronizationParticipant].
  static final Class<SchemaSynchronizationParticipant> CLASS =
      Class<SchemaSynchronizationParticipant>(null, PackageNames.DATA);

  ApplicationContext? _context;
  SchemaSynchronizer? _synchronizer;
  List<Type> _entities = const [];
  final EntityTypeDiscoverer _discoverer = const EntityTypeDiscoverer();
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
    if (synchronizer != null &&
        synchronizer.getMode() == DdlAutoMode.createDrop &&
        _entities.isNotEmpty) {
      await synchronizer.dropAll(_entities);
    }
  }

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

    final entityTypes = _discoverer.discover().toList(growable: false);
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