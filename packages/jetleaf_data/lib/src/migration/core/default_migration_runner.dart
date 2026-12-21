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
import 'package:jetleaf_core/logging.dart';

import '../../dialect/base/database_dialect.dart';
import '../../dialect/base/sql_dialect.dart';
import '../../driver/client/database_client.dart';
import '../callback/migration_callback.dart';
import '../checksum/fnv1a_migration_checksum.dart';
import '../checksum/migration_checksum.dart';
import '../configuration/migration_properties.dart';
import '../engine/configurable_migration_engine.dart';
import '../engine/default_migration_engine.dart';
import '../helpers/placeholder_replacer.dart';
import '../history/document_migration_history_repository.dart';
import '../history/migration_history_repository.dart';
import '../history/sql_migration_history_repository.dart';
import '../lock/migration_lock_manager.dart';
import '../lock/noop_migration_lock_manager.dart';
import '../operations/client_migration_operations_factory.dart';
import '../operations/migration_operations_factory.dart';
import '../resolver/default_migration_resolver.dart';
import '../resolver/migration_resolver.dart';
import '../source/list_migration_source.dart';
import './migration.dart';
import './migration_models.dart';
import './migration_runner.dart';
import './migration_version.dart';

/// {@template jetleaf_default_migration_runner}
/// The default [MigrationRunner], backed by [DefaultMigrationEngine].
///
/// It is registered as a pod when an application defines no other runner.
/// Give it a client and a dialect, and optionally override any engine
/// collaborator; whatever is not supplied is chosen here:
///
/// | Collaborator | Default |
/// | --- | --- |
/// | History repository | SQL table or document collection, from the dialect |
/// | Lock manager | [NoOpMigrationLockManager] |
/// | Resolver | [DefaultMigrationResolver] |
/// | Checksum | [FnV1aMigrationChecksum] |
/// | Operations factory | [ClientMigrationOperationsFactory] |
/// | Callbacks | None |
/// | Placeholders | Built from the properties |
///
/// ### Execution flow
/// `createEngine` builds a [DefaultMigrationEngine] with a list source for the
/// supplied migrations, a history repository chosen by dialect, and the
/// default or overridden collaborators.
///
/// `migrate` runs that engine, then reads the history and partitions the input:
/// a migration is *skipped* when it was not applied in this run but a
/// successful row already exists for it. It returns those two version lists.
///
/// `validate` ensures the history exists and compares each recorded checksum
/// with a freshly computed one, returning the mismatched versions.
///
/// ### See Also
/// - [MigrationRunner] for the contract.
/// - [DefaultMigrationEngine] for the execution engine.
/// {@endtemplate}
final class DefaultMigrationRunner with EqualsAndHashCode implements MigrationRunner {
  /// Reflective [Class] handle for [DefaultMigrationRunner].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<DefaultMigrationRunner> CLASS = Class<DefaultMigrationRunner>(null, PackageNames.DATA);

  /// The client statements execute on.
  final DatabaseClient _client;

  /// The dialect that renders statements and selects the history backend.
  final DatabaseDialect _dialect;

  /// The configuration, shared with the engine.
  final MigrationProperties _properties;

  /// Optional history repository override.
  ///
  /// When null, a SQL table or document collection repository is created from
  /// the dialect and [_properties].
  final MigrationHistoryRepository? _historyRepository;

  /// Optional lock manager override; defaults to a no-op.
  final MigrationLockManager? _lockManager;

  /// Optional resolver override; defaults to the standard resolver.
  final MigrationResolver? _resolver;

  /// Optional checksum override; defaults to FNV-1a.
  final MigrationChecksum? _checksum;

  /// Optional operations-factory override.
  final MigrationOperationsFactory? _operationsFactory;

  /// Optional callbacks; empty by default.
  final List<MigrationCallback>? _callbacks;

  /// Optional placeholder replacer; built from [_properties] by default.
  final PlaceholderReplacer? _placeholders;

  /// Logger tag `migrationRunner`.
  final Log _logger = LogFactory.getLog('migrationRunner');

  /// Creates a runner.
  ///
  /// ### Parameters
  /// - [client]: the database client.
  /// - [dialect]: the rendering dialect.
  /// - [tableName]: the history table/collection; when it differs from
  ///   [MigrationRunner.MIGRATIONS_TABLE] it overwrites `properties.table`.
  /// - [properties]: the configuration; defaults to a new
  ///   [MigrationProperties].
  /// - [historyRepository], [lockManager], [resolver], [checksum],
  ///   [operationsFactory], [callbacks], [placeholders]: optional overrides for
  ///   the engine collaborators.
  ///
  /// ### Example
  /// ```dart
  /// final runner = DefaultMigrationRunner(client, const PostgreSqlDialect());
  /// final result = await runner.migrate([CreateUsers()]);
  /// ```
  ///
  /// {@macro jetleaf_default_migration_runner}
  DefaultMigrationRunner(
    this._client,
    this._dialect, {
    String tableName = MigrationRunner.MIGRATIONS_TABLE,
    MigrationProperties? properties,
    MigrationHistoryRepository? historyRepository,
    MigrationLockManager? lockManager,
    MigrationResolver? resolver,
    MigrationChecksum? checksum,
    MigrationOperationsFactory? operationsFactory,
    List<MigrationCallback>? callbacks,
    PlaceholderReplacer? placeholders,
  })  : _properties = properties ?? MigrationProperties(),
        _historyRepository = historyRepository,
        _lockManager = lockManager,
        _resolver = resolver,
        _checksum = checksum,
        _operationsFactory = operationsFactory,
        _callbacks = callbacks,
        _placeholders = placeholders {
    if (tableName != MigrationRunner.MIGRATIONS_TABLE) {
      _properties.table = tableName;
    }
  }

  @override
  String getTableName() => _properties.table;

  @override
  DatabaseClient getClient() => _client;

  @override
  DatabaseDialect getDialect() => _dialect;

  @override
  MigrationProperties getProperties() => _properties;

  @override
  ConfigurableMigrationEngine createEngine(List<Migration> migrations) {
    final history = _historyRepository ?? (_dialect is SqlDialect
      ? SqlMigrationHistoryRepository(
          client: _client,
          dialect: _dialect,
          tableName: _properties.table,
          schema: _properties.schema,
        )
      : DocumentMigrationHistoryRepository(
          client: _client,
          collectionName: _properties.table,
        ));

    return DefaultMigrationEngine(
      client: _client,
      dialect: _dialect,
      historyRepository: history,
      lockManager: _lockManager ?? NoOpMigrationLockManager(),
      sources: [ListMigrationSource(migrations)],
      resolver: _resolver ?? const DefaultMigrationResolver(),
      checksum: _checksum ?? const FnV1aMigrationChecksum(),
      operationsFactory: _operationsFactory ?? const ClientMigrationOperationsFactory(),
      callbacks: _callbacks ?? const [],
      properties: _properties,
      placeholders: _placeholders ?? PlaceholderReplacer(
        placeholders: _properties.placeholders,
        replacement: _properties.placeholderReplacement,
        prefix: _properties.placeholderPrefix,
        suffix: _properties.placeholderSuffix,
      ),
    );
  }

  @override
  Future<MigrationRunResult> migrate(List<Migration> migrations) async {
    final engine = createEngine(migrations);
    final result = await engine.migrate();

    final rows = await engine.getHistoryRepository().findAll();
    final appliedIds = result.getApplied().map((row) => row.getVersion()).toSet();
    final skipped = <MigrationVersion>[];

    for (final migration in migrations) {
      if (appliedIds.contains(migration.getId())) continue;
      if (rows.any((row) => row.getVersion() == migration.getId() && row.isSuccess())) {
        skipped.add(migration.getVersion());
      }
    }

    _logger.info('Migration complete — ${result.getApplied().length} applied, ${skipped.length} already up to date');

    return MigrationRunResult(
      applied: List.unmodifiable(result.getApplied().map(_versionOf)),
      skipped: List.unmodifiable(skipped),
    );
  }

  @override
  Future<List<MigrationVersion>> validate(List<Migration> migrations) async {
    final engine = createEngine(migrations);
    final history = engine.getHistoryRepository();

    await history.ensureInitialized();
    final rows = await history.findAll();
    final checksum = engine.getChecksumStrategy();
    final mismatches = <MigrationVersion>[];

    for (final migration in migrations) {
      AppliedMigration? row;
      for (final candidate in rows) {
        if (candidate.getVersion() == migration.getId()) {
          row = candidate;
          break;
        }
      }

      if (row == null) continue;
      if (checksum.compute(migration) != row.getChecksum()) {
        mismatches.add(migration.getVersion());
      }
    }

    return mismatches;
  }

  /// Converts a history row back to a [MigrationVersion].
  ///
  /// Versioned rows store a dotted version string, which parses directly.
  /// Repeatable rows have no numeric version - they are keyed by description -
  /// so the parse fails and the fallback builds version `[0]` with the
  /// description (or the raw string) as its label. That keeps every row usable
  /// as an identifier without pretending a repeatable has a version.
  ///
  /// ### Parameters
  /// - [row]: the history row.
  ///
  /// ### Returns
  /// The parsed version, or `MigrationVersion([0], label)` for a repeatable or
  /// otherwise unparsable key.
  ///
  /// ### Example
  /// ```dart
  /// // row.version == '2.1'          -> MigrationVersion segments [2, 1]
  /// // row.version == 'seed users'   -> MigrationVersion([0], 'seed users')
  /// ```
  MigrationVersion _versionOf(AppliedMigration row) =>
    MigrationVersion.tryParse(row.getVersion()) ??
    MigrationVersion(const [0], row.getDescription() ?? row.getVersion());

  @override
  List<Object?> equalizedProperties() => [_client, _dialect, _properties];
}