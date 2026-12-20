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

import 'dart:io';

import 'package:jetleaf_core/core.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/logging.dart';
import 'package:jetleaf_core/pod.dart';

import '../../annotation/entity.dart';
import '../../dialect/base/database_dialect.dart';
import '../../dialect/base/sql_dialect.dart';
import '../../dialect/registry/default_dialect_registry.dart';
import '../../dialect/registry/dialect_registry.dart';
import '../../driver/pool/connection_pool.dart';
import '../../driver/client/database_client.dart';
import '../../exception/migration_exception.dart';
import '../../mapping/entity_metadata_registry.dart';
import '../callback/migration_callback.dart';
import '../checksum/migration_checksum.dart';
import './migration_configurer.dart';
import '../engine/migration_engine_factory.dart';
import '../history/migration_history_repository.dart';
import '../lock/migration_lock_manager.dart';
import '../operations/migration_operations_factory.dart';
import '../naming/migration_naming_strategy.dart';
import '../resolver/migration_resolver.dart';
import '../resource/migration_resource_loader.dart';
import '../source/migration_source.dart';
import '../strategy/migration_strategy.dart';
import '../operations/client_migration_operations_factory.dart';
import '../engine/default_migration_engine_factory.dart';
import '../naming/default_migration_naming_strategy.dart';
import '../resolver/default_migration_resolver.dart';
import '../strategy/default_migration_strategy.dart';
import '../history/document_migration_history_repository.dart';
import '../source/file_migration_source.dart';
import '../resource/asset_migration_resource_loader.dart';
import '../resource/composite_migration_resource_loader.dart';
import '../resource/filesystem_migration_resource_loader.dart';
import '../checksum/fnv1a_migration_checksum.dart';
import '../lock/noop_migration_lock_manager.dart';
import '../helpers/placeholder_replacer.dart';
import '../source/pod_migration_source.dart';
import '../history/sql_migration_history_repository.dart';
import '../lock/table_migration_lock_manager.dart';
import '../../event/migration_event.dart';
import './migration_customization.dart';
import '../core/migration_models.dart';
import './migration_properties.dart';
import '../schema/script/default_migration_script_writer.dart';
import '../schema/diff/default_schema_differ.dart';
import '../schema/migration/entity_migration_generator.dart';
import '../schema/snapshot/file_schema_snapshot_repository.dart';
import '../schema/script/migration_script_writer.dart';
import '../schema/diff/schema_differ.dart';
import '../schema/snapshot/schema_snapshot_repository.dart';
import '../sql/sql_init_properties.dart';
import '../sql/sql_init_runner.dart';

/// {@template jetleaf_migration_initializer}
/// The application-lifecycle entry point of the migration subsystem.
///
/// It resolves the database client (directly or by leasing a pooled
/// connection), the dialect, and every overridable SPI pod, then delegates to
/// the configured [MigrationStrategy].
///
/// It is invoked from `DefaultRepositoryContext.onReady()` (before `ddl-auto`
/// runs) and, as a fallback for applications without a repository context, from
/// [SmartInitializingSingleton.onSingletonReady].
/// {@endtemplate}
abstract interface class MigrationInitializer {
  /// Reflective [Class] handle for [MigrationInitializer].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<MigrationInitializer> CLASS = Class<MigrationInitializer>(null, PackageNames.DATA);

  /// Runs the configured strategy once, re-running when [force] is set.
  ///
  /// ### Parameters
  /// - [force]: ignore a previous completion and run again (used on hot
  ///   reload; already-applied migrations are skipped by the engine).
  ///
  /// ### Returns
  /// The result of the run, or `null` when nothing ran (already completed,
  /// disabled, no dialect, or no client).
  ///
  /// ### Throws
  /// - [MigrationException] when a configured location is missing
  ///   (`failOnMissingLocations`) or a migration fails.
  /// - Connection errors when leasing from a pool still fails after the
  ///   configured retries.
  Future<MigrationResult?> runIfNeeded({bool force = false});
}

/// {@template jetleaf_default_migration_initializer}
/// The default [MigrationInitializer].
///
/// It is a context-aware, initializing pod and a smart singleton:
/// - [onReady] deliberately does nothing, because not every collaborator
///   exists yet when the context is merely initialized;
/// - [onSingletonReady] runs the migrations once all singletons exist.
///
/// It also participates as a [PackageIdentifier] for the data package.
///
/// ### What a run does
/// After the enabled/mode checks it resolves the dialect and a client (directly
/// or by leasing from a pool, with retries), assembles a
/// [MigrationCustomization], lets [MigrationConfigurer]s adjust it, builds the
/// engine, publishes started/completed/failed events, runs the strategy, and
/// finally runs `schema.sql`/`data.sql` initialization when enabled.
///
/// ### Idempotence
/// A completed run sets an internal flag, so later calls return `null` unless
/// `force` is passed. Skips (disabled, no dialect, no client) also set it.
/// {@endtemplate}
final class DefaultMigrationInitializer implements MigrationInitializer, ApplicationContextAware, InitializingPod, SmartInitializingSingleton, PackageIdentifier {
  /// Reflective [Class] handle for [DefaultMigrationInitializer].
  static final Class<DefaultMigrationInitializer> CLASS = Class<DefaultMigrationInitializer>(null, PackageNames.DATA);

  /// The context the initializer resolves pods from.
  ///
  /// Injected through [ApplicationContextAware]; it supplies the environment,
  /// the client or pool, and every SPI collaborator.
  late ApplicationContext _applicationContext;

  /// Whether a run has finished (or been skipped).
  ///
  /// Guards against repeating work; `runIfNeeded(force: true)` bypasses it.
  bool _completed = false;

  /// Logger tag `migrationInitializer`.
  ///
  /// It reports skips and the outcome of a run.
  final Log _logger = LogFactory.getLog('migrationInitializer');

  @override
  void setApplicationContext(ApplicationContext applicationContext) {
    _applicationContext = applicationContext;
  }

  @override
  String getPackageName() => PackageNames.DATA;

  @override
  Future<void> onReady() async {
    // Execution is deferred to runIfNeeded(): at this point not every
    // collaborator is guaranteed to exist.
  }

  @override
  Future<void> onSingletonReady() async {
    await runIfNeeded();
  }

  @override
  Future<MigrationResult?> runIfNeeded({bool force = false}) async {
    if (_completed && !force) return null;

    final properties = await _resolve(MigrationProperties.CLASS, MigrationProperties.new);
    if (!properties.enabled || properties.mode == MigrationMode.none) {
      _completed = true;
      return null;
    }

    var dialect = await _resolveNullable<DatabaseDialect>(DatabaseDialect.CLASS);
    dialect ??= await _defaultDialect();
    if (dialect == null) {
      _logger.info('No DatabaseDialect registered — skipping migrations');
      _completed = true;
      return null;
    }

    DatabaseClient? client;
    DatabaseClient? leased;
    if (await _applicationContext.containsType(DatabaseClient.CLASS)) {
      client = await _applicationContext.get(DatabaseClient.CLASS);
    } else if (await _applicationContext.containsType(ConnectionPool.CLASS)) {
      final pool = await _applicationContext.get(ConnectionPool.CLASS);
      final retries = properties.connectRetries < 0 ? 0 : properties.connectRetries;

      for (var attempt = 0; attempt <= retries; attempt++) {
        try {
          leased = await pool.getConnection();
          client = leased;
          break;
        } on Object {
          if (attempt == retries) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
      }
    }

    if (client == null) {
      _logger.info('No DatabaseClient or ConnectionPool registered — skipping migrations');
      _completed = true;
      return null;
    }

    try {
      final environment = _applicationContext.getEnvironment();
      properties.installedBy ??= Platform.environment['USER'] ?? Platform.environment['USERNAME'];

      if (properties.mode == MigrationMode.migrate &&
          properties.isGenerateMode(environment.getProperty(MigrationProperties.DDL_AUTO_PROPERTY))) {
        properties.mode = MigrationMode.generate;
      }

      final loader = await _resolve<MigrationResourceLoader>(
        MigrationResourceLoader.CLASS,
        () => const CompositeMigrationResourceLoader([
          FileSystemMigrationResourceLoader(),
          AssetMigrationResourceLoader(),
        ]),
      );
      final naming = await _resolve<MigrationNamingStrategy>(
        MigrationNamingStrategy.CLASS,
        () => DefaultMigrationNamingStrategy(
          versionedPrefix: properties.sqlMigrationPrefix,
          repeatablePrefix: properties.repeatableSqlMigrationPrefix,
          undoPrefix: properties.undoMigrationPrefix,
          separator: properties.separator,
          suffixes: properties.suffixes,
        ),
      );

      final history = await _resolve<MigrationHistoryRepository>(
        MigrationHistoryRepository.CLASS,
        () => dialect is SqlDialect
          ? SqlMigrationHistoryRepository(
              client: client!,
              dialect: dialect,
              tableName: properties.table,
              schema: properties.schema,
            )
          : DocumentMigrationHistoryRepository(client: client!, collectionName: properties.table),
      );

      final lock = await _resolve<MigrationLockManager>(
        MigrationLockManager.CLASS,
        () => dialect is SqlDialect
          ? TableMigrationLockManager(
              client: client!,
              dialect: dialect,
              schema: properties.schema,
            )
          : NoOpMigrationLockManager(),
      );

      if (properties.failOnMissingLocations) {
        for (final location in properties.locations) {
          if (!loader.supports(location)) continue;
          if (!await loader.exists(location)) {
            throw MigrationException('Migration location "$location" does not exist');
          }
        }
      }

      final sources = <MigrationSource>[
        PodMigrationSource(_applicationContext),
        FileMigrationSource(
          locations: properties.locations,
          loader: loader,
          namingStrategy: naming,
          encoding: properties.encoding,
          validateNaming: properties.validateMigrationNaming,
          suffixes: properties.suffixes,
        ),
        ...(await _podsOf<MigrationSource>(MigrationSource.CLASS)).values,
      ];

      final callbacks = (await _podsOf<MigrationCallback>(MigrationCallback.CLASS))
        .values
        .where((callback) => !properties.skipDefaultCallbacks || !callback.isDefault())
        .toList(growable: false);

      EntityMigrationGenerator? generator;
      if (dialect is SqlDialect && await _applicationContext.containsType(EntityMetadataRegistry.CLASS)) {
        final metadataRegistry = await _applicationContext.get(EntityMetadataRegistry.CLASS);
        generator = EntityMigrationGenerator(
          metadataRegistry: metadataRegistry,
          snapshotRepository: await _resolve<SchemaSnapshotRepository>(
            SchemaSnapshotRepository.CLASS,
            () => FileSchemaSnapshotRepository(loader: loader, location: properties.generateLocation),
          ),
          differ: await _resolve<SchemaDiffer>(SchemaDiffer.CLASS, DefaultSchemaDiffer.new),
          scriptWriter: await _resolve<MigrationScriptWriter>(
            MigrationScriptWriter.CLASS,
            DefaultMigrationScriptWriter.new,
          ),
          resourceLoader: loader,
          dialect: dialect,
          properties: properties,
        );
      }

      final customization = MigrationCustomization(
        historyRepository: history,
        lockManager: lock,
        sources: sources,
        callbacks: callbacks,
        resolver: await _resolve<MigrationResolver>(MigrationResolver.CLASS, DefaultMigrationResolver.new),
        checksum: await _resolve<MigrationChecksum>(MigrationChecksum.CLASS, FnV1aMigrationChecksum.new),
        operationsFactory: await _resolve<MigrationOperationsFactory>(
          MigrationOperationsFactory.CLASS,
          ClientMigrationOperationsFactory.new,
        ),
        placeholders: PlaceholderReplacer(
          placeholders: properties.placeholders,
          environment: environment,
          replacement: properties.placeholderReplacement,
          prefix: properties.placeholderPrefix,
          suffix: properties.placeholderSuffix,
        ),
        strategy: await _resolve<MigrationStrategy>(MigrationStrategy.CLASS, DefaultMigrationStrategy.new),
        generator: generator,
        entityTypeProvider: _discoverEntityTypes,
      );

      final configurers = (await _podsOf<MigrationConfigurer>(MigrationConfigurer.CLASS)).values.toList()
        ..sort((left, right) => left.getOrder().compareTo(right.getOrder()));
      for (final configurer in configurers) {
        configurer.configure(properties, customization);
      }

      final engineFactory = await _resolve<MigrationEngineFactory>(
        MigrationEngineFactory.CLASS,
        DefaultMigrationEngineFactory.new,
      );
      final engine = engineFactory.create(
        client: client,
        dialect: dialect,
        properties: properties,
        customization: customization,
      );


      _logger.info('Running migrations (${properties.mode.name})');
      await _applicationContext.publishEvent(MigrationStartedEvent(_applicationContext, properties.mode));

      final MigrationResult result;
      try {
        result = await customization.strategy.run(engine);
      } on Object catch (error) {
        await _applicationContext.publishEvent(MigrationFailedEvent(_applicationContext, properties.mode, error));
        rethrow;
      }

      await _applicationContext.publishEvent(MigrationCompletedEvent(_applicationContext, result));
      _logger.info(
        'Migration ${result.getMode().name} completed in ${result.getExecutionTime()}ms '
        '(${result.getApplied().length} applied, ${result.getReverted().length} reverted)',
      );

      await _runSqlInit(client: client, dialect: dialect, loader: loader);

      _completed = true;
      return result;
    } finally {
      if (leased != null) {
        await leased.close();
      }
    }
  }

  /// Runs `schema.sql`/`data.sql` initialization when enabled.
  ///
  /// Resolves [SqlInitProperties] (pod or default), returns immediately when
  /// disabled, and otherwise runs [SqlInitRunner] with the same client,
  /// dialect and loader as the migration run.
  Future<void> _runSqlInit({
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required MigrationResourceLoader loader,
  }) async {
    final properties = await _resolve<SqlInitProperties>(SqlInitProperties.CLASS, SqlInitProperties.new);
    if (!properties.enabled) return;

    await SqlInitRunner(
      client: client,
      dialect: dialect,
      loader: loader,
      properties: properties,
    ).run();
  }

  /// Returns the types of every non-abstract class annotated with `@Entity`.
  ///
  /// It walks the materialized runtime registry and checks direct annotations.
  /// Used as the customization's `entityTypeProvider` so migration generation
  /// covers exactly the entities the application declares.
  Future<DatabaseDialect?> _defaultDialect() async {
    final registry = await _applicationContext.containsType(DialectRegistry.CLASS)
        ? await _applicationContext.get(DialectRegistry.CLASS)
        : DefaultDialectRegistry.getSharedInstance();
    return registry.getDefaultDialect();
  }

  Iterable<Type> _discoverEntityTypes() {
    final types = <Type>[];
    for (final cls in Runtime.getAllClasses()) {
      if (cls.getIsAbstract()) continue;
      if (cls.getAnnotations().any((annotation) => annotation.getType() == Entity)) {
        types.add(cls.getType());
      }
    }
    return types;
  }

  /// Returns the pod for [type], or `null` when none is registered.
  ///
  /// It checks [ApplicationContext.containsType] first so a missing optional
  /// collaborator does not throw.
  Future<T?> _resolveNullable<T>(Class<T> type) async {
    if (!await _applicationContext.containsType(type)) return null;
    return _applicationContext.get(type);
  }

  /// Returns the pod for [type], or [fallback] when none is registered.
  ///
  /// This is how every overridable SPI collaborator is chosen: application pod
  /// first, framework default second.
  Future<T> _resolve<T>(Class<T> type, T Function() fallback) async {
    final existing = await _resolveNullable(type);
    return existing ?? fallback();
  }

  /// Returns every pod of [type], keyed by pod name.
  ///
  /// Used for the open-ended extension points: extra migration sources,
  /// callbacks and configurers.
  Future<Map<String, T>> _podsOf<T>(Class<T> type) => _applicationContext.getPodsOf<T>(type);
}
