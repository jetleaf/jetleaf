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

import 'dart:io';

import 'package:jetleaf_core/lang.dart';

import 'package:jetleaf_core/logging.dart';

import '../../dialect/base/database_dialect.dart';
import '../../driver/client/database_client.dart';
import '../../exception/migration_exception.dart';
import '../callback/migration_callback.dart';
import '../checksum/migration_checksum.dart';
import '../history/migration_history_repository.dart';
import '../lock/migration_lock_manager.dart';
import '../operations/migration_operations_factory.dart';
import '../resolver/migration_resolver.dart';
import '../source/migration_source.dart';
import '../operations/client_migration_operations_factory.dart';
import '../resolver/default_migration_resolver.dart';
import '../checksum/fnv1a_migration_checksum.dart';
import '../lock/noop_migration_lock_manager.dart';
import '../helpers/placeholder_replacer.dart';
import '../operations/recording_migration_operations.dart';
import '../core/migration.dart';
import '../core/migration_models.dart';
import '../configuration/migration_properties.dart';
import '../core/migration_version.dart';
import '../generation/migration_generator.dart';
import './configurable_migration_engine.dart';
import '../history/historical_migration.dart';
import '../helpers/migration_ignore_pattern.dart';
import '../helpers/migration_version_support.dart';

/// {@template jetleaf_data_migration_engine_abstract_migration_engine_type}
/// The shared implementation of [ConfigurableMigrationEngine].
///
/// It owns the migration lifecycle - resolve, baseline, validate, lock,
/// apply, record, maintain, generate - and the collaborators it needs. A
/// concrete engine extends it and supplies a constructor.
///
/// ### Execution pipeline
/// A `migrate` run:
/// 1. resolves available migrations from every source and rejects duplicates;
/// 2. initializes history and acquires the lock;
/// 3. runs `initSqls`, optionally baselines, validates, and resolves;
/// 4. honors `skip-executing` and `dry-run`;
/// 5. fires callbacks, optionally groups everything in one transaction, and
///    applies each pending migration (recording success or failure);
/// 6. returns a [MigrationResult] and releases the lock.
///
/// The other modes (`validate`, `info`, `baseline`, `repair`, `clean`, `undo`,
/// `generate`) reuse the same collaborators and history.
/// {@endtemplate}
abstract class AbstractMigrationEngine with EqualsAndHashCode implements ConfigurableMigrationEngine {
  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_class}
  /// Reflective [Class] handle for [AbstractMigrationEngine].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// The value is a `static final`, created once per isolate and shared by
  /// every engine instance. Use it to register or look up the engine type in
  /// the pod container instead of relying on runtime type reflection.
  /// {@endtemplate}
  static final Class<AbstractMigrationEngine> CLASS = Class<AbstractMigrationEngine>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_client}
  /// The client statements run on.
  ///
  /// It is the client every statement, transaction and history query of a
  /// run goes through, so the engine, the history repository and the
  /// operations handle share one session. It is never null.
  /// {@endtemplate}
  final DatabaseClient _client;

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_dialect}
  /// The dialect that renders statements.
  ///
  /// Besides rendering statements it answers whether the database is
  /// relational, which is what gates transactions and grouped runs. It is
  /// never null.
  /// {@endtemplate}
  final DatabaseDialect _dialect;

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_history_repository}
  /// The history store.
  ///
  /// It is the single source of truth for what already ran: the engine calls
  /// it to initialize the store, list rows, record success or failure, remove
  /// a row, update a checksum and drop the store. Every maintenance operation
  /// works through it, and it is never null.
  /// {@endtemplate}
  final MigrationHistoryRepository _historyRepository;

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_lock_manager}
  /// Coordinates exclusive access between migration processes.
  ///
  /// Defaults to a [NoOpMigrationLockManager], which always succeeds and
  /// protects nothing; supply a database-backed manager when more than one
  /// instance can migrate the same schema.
  /// {@endtemplate}
  final MigrationLockManager _lockManager;

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_sources}
  /// Where migrations come from.
  ///
  /// Each source is queried in order and the results are concatenated; the
  /// list may be empty, in which case no migration is ever available.
  /// {@endtemplate}
  final List<MigrationSource> _sources;

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_resolver}
  /// Orders and filters migrations against the history.
  ///
  /// It receives the available list, the applied rows and the properties, and
  /// returns the migrations this run should consider. Defaults to
  /// [DefaultMigrationResolver].
  /// {@endtemplate}
  final MigrationResolver _resolver;

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_checksum}
  /// Fingerprints migrations.
  ///
  /// Defaults to [FnV1aMigrationChecksum]. The same strategy must be used for
  /// every row in one history table, otherwise validation reports old rows as
  /// changed.
  /// {@endtemplate}
  final MigrationChecksum _checksum;

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_callbacks}
  /// Lifecycle callbacks, sorted by order before use.
  ///
  /// The engine never reorders this list in place: each run sorts a copy, so
  /// the configured order is preserved here. It may be empty.
  /// {@endtemplate}
  final List<MigrationCallback> _callbacks;

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_properties}
  /// The configuration.
  ///
  /// It is never null: when none is supplied the engine creates a
  /// [MigrationProperties] with its defaults. It drives mode selection,
  /// validation, locking, placeholders and generation.
  /// {@endtemplate}
  final MigrationProperties _properties;

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_operations_factory}
  /// Creates the operations handle migrations execute with.
  ///
  /// Defaults to [ClientMigrationOperationsFactory]. It receives the client and
  /// the placeholder replacer, and its handle is what migrations and callbacks
  /// execute against.
  /// {@endtemplate}
  final MigrationOperationsFactory _operationsFactory;

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_versions}
  /// Version ordering and baseline helpers.
  ///
  /// Defaults to a stateless `const MigrationVersionSupport()`. It is the one
  /// place version parsing, baseline detection and next-version arithmetic
  /// live.
  /// {@endtemplate}
  final MigrationVersionSupport _versions;

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_generator}
  /// Optional entity-driven migration generator.
  ///
  /// It is null when the engine was built without generation support, and
  /// [MigrationMode.generate] then fails with a [MigrationException]. When
  /// present it produces a migration from entity types and persists the new
  /// schema snapshot after the migration is applied.
  /// {@endtemplate}
  final MigrationGenerator? _generator;

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_entity_type_provider}
  /// Optional entity-type provider for [generate].
  ///
  /// It is null when not supplied. [generate] calls it only when the caller
  /// passes an empty entity-type iterable; when the provider is null too, the
  /// run is a no-op.
  /// {@endtemplate}
  final Iterable<Type> Function()? _entityTypeProvider;

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_placeholders}
  /// Resolves `${...}` placeholders in migration scripts.
  ///
  /// Built from [_properties] unless one was supplied to the constructor.
  ///
  /// The constructor assigns it once, either to the supplied replacer or to
  /// one built from [MigrationProperties.placeholders],
  /// [MigrationProperties.placeholderReplacement],
  /// [MigrationProperties.placeholderPrefix] and
  /// [MigrationProperties.placeholderSuffix]. The operations factory uses it
  /// to expand placeholders in scripts.
  /// {@endtemplate}
  late final PlaceholderReplacer _placeholders;

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_logger}
  /// Logger tag `migrationEngine`.
  ///
  /// The tag groups every engine message under `migrationEngine` in the log
  /// output. It is created once per engine instance and never null.
  /// {@endtemplate}
  final Log _logger = LogFactory.getLog('migrationEngine');

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_constructor}
  /// Creates an engine.
  ///
  /// ### Parameters
  /// - [client], [dialect], [historyRepository]: required infrastructure.
  /// - [lockManager]: defaults to [NoOpMigrationLockManager].
  /// - [sources]: defaults to none.
  /// - [resolver], [checksum]: default to the standard resolver and FNV-1a.
  /// - [callbacks]: defaults to none.
  /// - [properties]: defaults to a new [MigrationProperties].
  /// - [operationsFactory]: defaults to [ClientMigrationOperationsFactory].
  /// - [placeholders]: built from [properties] when omitted.
  /// - [generator], [entityTypeProvider]: optional generation support.
  /// - [versionSupport]: defaults to the standard support.
  ///
  /// Every collaborator is stored as given and the optional ones fall back to
  /// the defaults listed above, so the engine is usable with only the three
  /// required arguments. The placeholder replacer is assigned in the
  /// constructor body, after the fields.
  ///
  /// {@macro jetleaf_data_migration_engine_abstract_migration_engine_type}
  /// {@endtemplate}
  AbstractMigrationEngine({
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required MigrationHistoryRepository historyRepository,
    MigrationLockManager? lockManager,
    List<MigrationSource> sources = const [],
    MigrationResolver resolver = const DefaultMigrationResolver(),
    MigrationChecksum checksum = const FnV1aMigrationChecksum(),
    List<MigrationCallback> callbacks = const [],
    MigrationProperties? properties,
    MigrationOperationsFactory? operationsFactory,
    PlaceholderReplacer? placeholders,
    MigrationGenerator? generator,
    Iterable<Type> Function()? entityTypeProvider,
    MigrationVersionSupport? versionSupport,
  })  : _client = client,
        _dialect = dialect,
        _historyRepository = historyRepository,
        _lockManager = lockManager ?? NoOpMigrationLockManager(),
        _sources = sources,
        _resolver = resolver,
        _checksum = checksum,
        _callbacks = callbacks,
        _properties = properties ?? MigrationProperties(),
        _operationsFactory = operationsFactory ?? const ClientMigrationOperationsFactory(),
        _versions = versionSupport ?? const MigrationVersionSupport(),
        _generator = generator,
        _entityTypeProvider = entityTypeProvider {
    _placeholders = placeholders ??
        PlaceholderReplacer(
          placeholders: _properties.placeholders,
          replacement: _properties.placeholderReplacement,
          prefix: _properties.placeholderPrefix,
          suffix: _properties.placeholderSuffix,
        );
  }

  @override
  DatabaseClient getClient() => _client;

  @override
  DatabaseDialect getDialect() => _dialect;

  @override
  MigrationHistoryRepository getHistoryRepository() => _historyRepository;

  @override
  MigrationLockManager getLockManager() => _lockManager;

  @override
  List<MigrationSource> getSources() => _sources;

  @override
  MigrationResolver getResolver() => _resolver;

  @override
  MigrationChecksum getChecksumStrategy() => _checksum;

  @override
  List<MigrationCallback> getCallbacks() => _callbacks;

  @override
  MigrationProperties getProperties() => _properties;

  @override
  MigrationOperationsFactory getOperationsFactory() => _operationsFactory;

  @override
  MigrationVersionSupport getVersionSupport() => _versions;

  @override
  MigrationMode getMode() => _properties.mode;

  @override
  Future<MigrationResult> execute(MigrationMode mode, {Iterable<Type> entityTypes = const []}) {
    return switch (mode) {
      MigrationMode.none => Future.value(MigrationResult(mode: MigrationMode.none)),
      MigrationMode.migrate => migrate(),
      MigrationMode.validate => validate(),
      MigrationMode.info => info(),
      MigrationMode.baseline => baseline(),
      MigrationMode.repair => repair(),
      MigrationMode.clean => clean(),
      MigrationMode.undo => undo(),
      MigrationMode.generate => generate(entityTypes),
    };
  }

  // ---------------------------------------------------------------------------
  // MigrationExecutorEngine
  // ---------------------------------------------------------------------------

  @override
  Future<MigrationResult> migrate() => _migrate();

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_migrate}
  /// The shared migration pipeline behind `migrate` and `generate`.
  ///
  /// ### Parameters
  /// - [additional]: extra migrations appended to the resolved ones (used by
  ///   generation).
  /// - [mode]: reported in the result and passed to callbacks.
  /// - [allowBaseline]: whether `baseline-on-migrate` may run first.
  ///
  /// ### Pipeline
  /// 1. Resolve every source, append [additional], reject duplicate ids.
  /// 2. Initialize history and acquire the lock (released in `finally`).
  /// 3. Execute `initSqls`, then optionally baseline, then reload history.
  /// 4. When `validateOnMigrate`, validate; on failure either rethrow or -
  ///    with `cleanOnValidationError` and clean enabled - drop and reinitialize
  ///    the history.
  /// 5. Resolve the pending list, honoring `skipExecutingMigrations`
  ///    (returns without applying) and `dryRun` (runs `up()` against a
  ///    recording operations object and optionally writes the statements).
  /// 6. Fire `beforeMigrate`, optionally open one transaction for the whole run
  ///    (`group` with a SQL client and dialect), apply each migration, commit
  ///    or roll back, and fire `afterMigrate`.
  ///
  /// ### Returns
  /// A [MigrationResult] with the rows applied by this run.
  ///
  /// ### Throws
  /// [MigrationException] when two migrations share an id, when validation
  /// fails, when a pending migration is older than the newest applied one and
  /// `out-of-order` is disabled, when a migration fails, or when the lock
  /// cannot be acquired.
  ///
  /// ### Notes
  /// The lock is released in a `finally` block, so it is not held after the
  /// returned future completes. A dry run executes `up()` against a recording
  /// handle and never writes to the database; it can still write the recorded
  /// statements to `dry-run-output`.
  /// {@endtemplate}
  Future<MigrationResult> _migrate({
    List<Migration> additional = const [],
    MigrationMode mode = MigrationMode.migrate,
    bool allowBaseline = true,
  }) async {
    final stopwatch = Stopwatch()..start();
    final available = _checkDuplicates([...await _resolveAvailable(), ...additional]);
    await _historyRepository.ensureInitialized();
    await _acquireLock();

    try {
      final appliedNow = <AppliedMigration>[];
      final callbacks = _sortedCallbacks();

      for (final sql in _properties.initSqls) {
        await _client.execute(sql);
      }

      var applied = await _historyRepository.findAll();

      if (allowBaseline) {
        await _maybeBaseline(applied, available);
        applied = await _historyRepository.findAll();
      }

      if (_properties.validateOnMigrate) {
        try {
          _validateOrThrow(available, applied);
        } on MigrationException {
          if (!_properties.cleanOnValidationError) rethrow;
          if (_properties.cleanDisabled) {
            throw MigrationException('Validation failed and clean-on-validation-error is enabled, but clean is disabled');
          }
          _logger.warn('Validation failed — cleaning the schema history because clean-on-validation-error is enabled');
          await _historyRepository.drop();
          await _historyRepository.ensureInitialized();
          applied = await _historyRepository.findAll();
        }
      }

      final resolved = _resolver.resolve(available, applied: applied, properties: _properties);
      final appliedById = {for (final row in applied) row.getVersion(): row};
      final maxApplied = _versions.maxApplied(applied);

      if (_properties.skipExecutingMigrations) {
        _logger.info('skip-executing-migrations is enabled — ${resolved.length} migrations resolved but not executed');
        stopwatch.stop();
        return MigrationResult(mode: mode, executionTime: stopwatch.elapsedMilliseconds);
      }

      final operations = _operationsFactory.create(_client, _placeholders);

      if (_properties.dryRun) {
        final recording = RecordingMigrationOperations(_logger);
        for (final migration in resolved) {
          if (migration.getType() == MigrationType.undo || migration.getType() == MigrationType.baseline) {
            continue;
          }

          final row = appliedById[migration.getId()];
          final alreadyApplied = migration.isRepeatable()
            ? row != null && row.isSuccess() && row.getChecksum() == _checksum.compute(migration)
            : row != null && row.isSuccess();
          if (alreadyApplied) continue;
          await migration.up(recording);
        }

        final output = _properties.dryRunOutput;
        if (output != null && output.isNotEmpty) {
          final statements = recording.getStatements();
          if (statements.isNotEmpty) {
            final file = File(output);
            await file.parent.create(recursive: true);
            await file.writeAsString('${statements.join(';\n\n')};\n');
          }
        }

        stopwatch.stop();
        return MigrationResult(mode: mode, executionTime: stopwatch.elapsedMilliseconds);
      }

      await _fire(
        callbacks,
        (callback, event) => callback.beforeMigrate(event),
        MigrationCallbackContext(mode: mode, operations: operations),
      );

      final grouped = _properties.group && _client.supportsSql() && _dialect.isRelational();
      if (grouped) {
        await _client.beginTransaction();
      }

      try {
        for (final migration in resolved) {
          if (migration.getType() == MigrationType.undo || migration.getType() == MigrationType.baseline) {
            continue;
          }

          final row = appliedById[migration.getId()];

          if (migration.isRepeatable()) {
            if (row != null && row.isSuccess() && row.getChecksum() == _checksum.compute(migration)) {
              continue;
            }
          } else if (row != null && row.isSuccess()) {
            continue;
          }

          if (!migration.isRepeatable() &&
              row == null &&
              maxApplied != null &&
              migration.getVersion().compareTo(maxApplied) < 0 &&
              !_properties.outOfOrder
          ) {
            throw MigrationException(
              'Out-of-order migration ${migration.getId()} is older than the latest applied '
              'version ${maxApplied.getValue()} — enable jetleaf.data.migration.out-of-order to allow it',
            );
          }

          appliedNow.add(await _applyOne(
            migration,
            callbacks,
            operations,
            existsAlready: row != null,
            manageTransaction: !grouped,
            mode: mode,
          ));
        }

        if (grouped) {
          await _client.commitTransaction();
        }
      } on Object {
        if (grouped) {
          await _client.rollbackTransaction();
        }
        rethrow;
      }

      await _fire(
        callbacks,
        (callback, event) => callback.afterMigrate(event),
        MigrationCallbackContext(mode: mode, operations: operations),
      );

      stopwatch.stop();
      return MigrationResult(
        mode: mode,
        applied: List.unmodifiable(appliedNow),
        executionTime: stopwatch.elapsedMilliseconds,
      );
    } finally {
      await _lockManager.releaseLock();
    }
  }

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_apply_one}
  /// Applies one migration and records the outcome.
  ///
  /// ### Parameters
  /// - [migration]: the migration to run.
  /// - [callbacks]: sorted callbacks for this run.
  /// - [operations]: the operations handle.
  /// - [existsAlready]: whether a history row already exists (it is replaced).
  /// - [manageTransaction]: whether this call owns the transaction (false
  ///   when the whole run is grouped).
  /// - [mode]: reported to callbacks.
  ///
  /// ### Behavior
  /// Fires `beforeEach`, opens a transaction when the migration is
  /// transactional (or `mixed`) and the client and dialect are SQL, runs
  /// `up()`, writes the success row, commits and fires `afterEach`.
  ///
  /// On error it rolls back, records a failed row (when it owns the
  /// transaction), fires `onError`, and rethrows as [MigrationException].
  ///
  /// ### Returns
  /// The success row written for the migration.
  ///
  /// ### Throws
  /// [MigrationException] wrapping the original error, after the failed row
  /// is recorded and the `onError` callbacks have run.
  /// {@endtemplate}
  Future<AppliedMigration> _applyOne(
    Migration migration,
    List<MigrationCallback> callbacks,
    MigrationOperations operations, {
    required bool existsAlready,
    required bool manageTransaction,
    required MigrationMode mode,
  }) async {
    final id = migration.getId();
    final stopwatch = Stopwatch()..start();
    final context = MigrationCallbackContext(
      mode: mode,
      migration: migration,
      operations: operations,
    );

    await _fire(callbacks, (callback, event) => callback.beforeEach(event), context);

    final transactional = manageTransaction &&
      (_properties.mixed || migration.isTransactional()) &&
      _client.supportsSql() &&
      _dialect.isRelational();

    if (transactional) {
      await _client.beginTransaction();
    }

    try {
      await migration.up(operations);

      final row = AppliedMigration(
        version: id,
        description: migration.getDescription(),
        type: migration.getType(),
        checksum: _checksum.compute(migration),
        installedBy: _installedBy(),
        installedOn: DateTime.now().toUtc(),
        executionTime: stopwatch.elapsedMilliseconds,
        success: true,
      );

      if (existsAlready) {
        await _historyRepository.remove(id);
      }
      await _historyRepository.recordApplied(row);

      if (transactional) {
        await _client.commitTransaction();
      }

      _logger.info('Applied migration $id (${migration.getDescription()})');
      await _fire(callbacks, (callback, event) => callback.afterEach(event), context);
      return row;
    } on Object catch (error) {
      if (transactional) {
        await _client.rollbackTransaction();
      }

      if (manageTransaction) {
        try {
          await _historyRepository.recordFailed(
            AppliedMigration(
              version: id,
              description: migration.getDescription(),
              type: migration.getType(),
              checksum: _checksum.compute(migration),
              installedBy: _installedBy(),
              installedOn: DateTime.now().toUtc(),
              executionTime: stopwatch.elapsedMilliseconds,
              success: false,
            ),
          );
        } on Object catch (historyError) {
          _logger.warn('Could not record failed migration $id: $historyError');
        }
      }

      await _fire(
        callbacks,
        (callback, event) => callback.onError(event),
        MigrationCallbackContext(
          mode: mode,
          migration: migration,
          error: error,
          operations: operations,
        ),
      );
      throw MigrationException('Migration $id failed: $error', error);
    }
  }

  // ---------------------------------------------------------------------------
  // Read-only operations
  // ---------------------------------------------------------------------------

  @override
  Future<MigrationResult> validate() async {
    await _historyRepository.ensureInitialized();
    final available = _checkDuplicates(await _resolveAvailable());
    final applied = await _historyRepository.findAll();

    _validateOrThrow(available, applied);

    return MigrationResult(
      mode: MigrationMode.validate,
      infos: _buildInfos(available, applied),
    );
  }

  @override
  Future<MigrationResult> info() async {
    await _historyRepository.ensureInitialized();
    final available = _checkDuplicates(await _resolveAvailable());
    final applied = await _historyRepository.findAll();
    final infos = _buildInfos(available, applied);

    _logger.info(
      'Migration info: ${infos.length} known, '
      '${infos.where((info) => info.getState() == MigrationState.pending).length} pending',
    );
    return MigrationResult(mode: MigrationMode.info, infos: infos);
  }

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_validate_or_throw}
  /// Throws when [_validationErrors] finds anything.
  ///
  /// The message lists each problem as a bullet under "Migration validation
  /// failed".
  ///
  /// ### Parameters
  /// - [available]: the migrations the sources supply.
  /// - [applied]: the rows read from the schema history.
  ///
  /// ### Throws
  /// [MigrationException] listing every message from [_validationErrors] as
  /// a bullet, when the list is not empty.
  /// {@endtemplate}
  void _validateOrThrow(List<Migration> available, List<AppliedMigration> applied) {
    final errors = _validationErrors(available, applied);
    if (errors.isNotEmpty) {
      throw MigrationException('Migration validation failed:\n- ${errors.join('\n- ')}');
    }
  }

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_validation_errors}
  /// Collects the reasons the current state is inconsistent.
  ///
  /// Checks, in order:
  /// - applied rows that failed (they need `repair`);
  /// - applied rows whose migration is missing, future, or whose checksum
  ///   changed (repeatables are exempt from the checksum check);
  /// - pending migrations older than the newest applied one when `outOfOrder`
  ///   is disabled.
  ///
  /// Rows at or below the baseline version are skipped, and
  /// `ignoreMigrationPatterns`, `ignoreMissingMigrations` and
  /// `ignoreFutureMigrations` suppress the corresponding reports.
  ///
  /// ### Returns
  /// A list of human-readable errors, empty when the state is consistent.
  ///
  /// ### Parameters
  /// - [available]: the migrations the sources supply.
  /// - [applied]: the rows read from the schema history.
  ///
  /// ### Notes
  /// It only collects messages; use [_validateOrThrow] to turn them into an
  /// exception. The order of the checks is the order of the returned list.
  /// {@endtemplate}
  List<String> _validationErrors(List<Migration> available, List<AppliedMigration> applied) {
    final errors = <String>[];
    final availableById = {for (final migration in available) migration.getId(): migration};
    final appliedVersions = {for (final row in applied) row.getVersion()};
    final baseline = _versions.baselineOf(applied);
    final maxApplied = _versions.maxApplied(applied);
    final maxAvailable = _versions.maxAvailable(available);
    final ignorePatterns = MigrationIgnorePattern.parseAll(_properties.ignoreMigrationPatterns);

    bool isIgnored(MigrationType type, String version, String state) =>
        ignorePatterns.any((pattern) => pattern.matches(type, version, state));

    for (final row in applied) {
      if (row.getType() == MigrationType.baseline) continue;

      final version = MigrationVersion.tryParse(row.getVersion());
      if (baseline != null && version != null && version.compareTo(baseline) <= 0) {
        continue;
      }

      final migration = availableById[row.getVersion()];
      final isFuture = migration == null &&
          maxAvailable != null &&
          version != null &&
          version.compareTo(maxAvailable) > 0;

      final state = !row.isSuccess()
          ? 'failed'
          : migration == null
              ? (isFuture ? 'future' : 'missing')
              : (!migration.isRepeatable() && row.getChecksum() != _checksum.compute(migration))
                  ? 'changed'
                  : 'applied';

      if (isIgnored(row.getType(), row.getVersion(), state)) continue;

      if (!row.isSuccess()) {
        errors.add('Migration ${row.getVersion()} previously failed; run repair before migrating again');
        continue;
      }

      if (migration == null) {
        if (isFuture && _properties.ignoreFutureMigrations) continue;
        if (!isFuture && _properties.ignoreMissingMigrations) continue;
        errors.add(
          isFuture
              ? 'Applied migration ${row.getVersion()} is newer than every supplied migration'
              : 'Applied migration ${row.getVersion()} is missing from the supplied set',
        );
        continue;
      }

      if (state == 'changed') {
        errors.add(
          'Checksum mismatch for migration ${row.getVersion()} — it was applied and has since been modified',
        );
      }
    }

    if (maxApplied != null && !_properties.outOfOrder) {
      for (final migration in available) {
        if (migration.isRepeatable()) continue;
        if (appliedVersions.contains(migration.getId())) continue;
        if (migration.getVersion().compareTo(maxApplied) < 0) {
          if (isIgnored(migration.getType(), migration.getId(), 'pending')) continue;
          errors.add(
            'Out-of-order migration ${migration.getId()} is older than the latest applied version ${maxApplied.getValue()}',
          );
        }
      }
    }

    return errors;
  }

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_build_infos}
  /// Builds the state view used by `info` and `validate`.
  ///
  /// Every supplied migration (except undo scripts) becomes a [MigrationInfo]
  /// with state `pending`, `failed`, `baseline`, `changed` or `applied`.
  /// Applied rows that are no longer supplied are added as
  /// [HistoricalMigration]s with state `baseline`, `missing` or `failed`.
  /// The list is sorted by parsed version, falling back to id text.
  ///
  /// ### Parameters
  /// - [available]: the migrations the sources supply.
  /// - [applied]: the rows read from the schema history.
  ///
  /// ### Returns
  /// One [MigrationInfo] per supplied migration and per unmatched history
  /// row, sorted by parsed version.
  /// {@endtemplate}
  List<MigrationInfo> _buildInfos(List<Migration> available, List<AppliedMigration> applied) {
    final appliedById = {for (final row in applied) row.getVersion(): row};
    final availableById = {for (final migration in available) migration.getId(): migration};
    final infos = <MigrationInfo>[];

    for (final migration in available) {
      if (migration.getType() == MigrationType.undo) continue;

      final row = appliedById[migration.getId()];
      MigrationState state;
      if (row == null) {
        state = MigrationState.pending;
      } else if (!row.isSuccess()) {
        state = MigrationState.failed;
      } else if (row.getType() == MigrationType.baseline) {
        state = MigrationState.baseline;
      } else if (row.getChecksum() != _checksum.compute(migration)) {
        state = MigrationState.changed;
      } else {
        state = MigrationState.applied;
      }

      infos.add(MigrationInfo(migration: migration, state: state, applied: row));
    }

    for (final row in applied) {
      if (availableById.containsKey(row.getVersion())) continue;
      if (row.getType() == MigrationType.baseline) {
        infos.add(MigrationInfo(
          migration: HistoricalMigration(row),
          state: MigrationState.baseline,
          applied: row,
        ));
        continue;
      }
      infos.add(
        MigrationInfo(
          migration: HistoricalMigration(row),
          state: row.isSuccess() ? MigrationState.missing : MigrationState.failed,
          applied: row,
        ),
      );
    }

    infos.sort((left, right) {
      final leftVersion = MigrationVersion.tryParse(left.getMigration().getId());
      final rightVersion = MigrationVersion.tryParse(right.getMigration().getId());
      if (leftVersion == null || rightVersion == null) {
        return left.getMigration().getId().compareTo(right.getMigration().getId());
      }
      return leftVersion.compareTo(rightVersion);
    });

    return infos;
  }

  // ---------------------------------------------------------------------------
  // MigrationMaintenanceEngine
  // ---------------------------------------------------------------------------

  @override
  Future<MigrationResult> baseline() async {
    await _historyRepository.ensureInitialized();
    final applied = await _historyRepository.findAll();
    if (applied.isNotEmpty) {
      throw MigrationException('Cannot baseline: the schema history is not empty');
    }

    await _acquireLock();
    try {
      final version = MigrationVersion.parse(_properties.baselineVersion);
      final row = AppliedMigration(
        version: version.getValue(),
        description: _properties.baselineDescription,
        type: MigrationType.baseline,
        checksum: '',
        installedBy: _installedBy(),
        installedOn: DateTime.now().toUtc(),
        success: true,
      );
      await _historyRepository.recordApplied(row);
      return MigrationResult(mode: MigrationMode.baseline, applied: [row]);
    } finally {
      await _lockManager.releaseLock();
    }
  }

  @override
  Future<MigrationResult> repair() async {
    await _historyRepository.ensureInitialized();
    final available = _checkDuplicates(await _resolveAvailable());
    final availableById = {for (final migration in available) migration.getId(): migration};

    await _acquireLock();
    final removed = <AppliedMigration>[];
    try {
      final applied = await _historyRepository.findAll();
      for (final row in applied) {
        if (!row.isSuccess()) {
          await _historyRepository.remove(row.getVersion());
          removed.add(row);
          continue;
        }

        final migration = availableById[row.getVersion()];
        if (migration == null) continue;

        final checksum = _checksum.compute(migration);
        if (checksum != row.getChecksum()) {
          await _historyRepository.updateChecksum(row.getVersion(), checksum);
        }
      }
      return MigrationResult(mode: MigrationMode.repair, reverted: removed);
    } finally {
      await _lockManager.releaseLock();
    }
  }

  @override
  Future<MigrationResult> clean() async {
    if (_properties.cleanDisabled) {
      throw MigrationException('Refusing to clean: jetleaf.data.migration.clean-disabled is true');
    }

    await _acquireLock();
    try {
      await _historyRepository.drop();
      return MigrationResult(mode: MigrationMode.clean);
    } finally {
      await _lockManager.releaseLock();
    }
  }

  @override
  Future<MigrationResult> undo() async {
    await _historyRepository.ensureInitialized();
    final available = _checkDuplicates(await _resolveAvailable());
    final availableById = {for (final migration in available) migration.getId(): migration};
    final target = _properties.target != null ? MigrationVersion.parse(_properties.target!) : null;

    await _acquireLock();
    try {
      final reverted = <AppliedMigration>[];
      final applied = await _historyRepository.findAll();
      applied.sort((left, right) {
        final leftVersion = MigrationVersion.tryParse(left.getVersion());
        final rightVersion = MigrationVersion.tryParse(right.getVersion());
        if (leftVersion == null || rightVersion == null) return 0;
        return rightVersion.compareTo(leftVersion);
      });

      for (final row in applied) {
        if (row.getType() != MigrationType.versioned || !row.isSuccess()) continue;
        final version = MigrationVersion.tryParse(row.getVersion());
        if (version == null) continue;
        if (target != null && version.compareTo(target) <= 0) break;

        final migration = availableById['U${row.getVersion()}'] ?? availableById[row.getVersion()];
        if (migration == null) {
          throw MigrationException('Cannot undo ${row.getVersion()}: no migration or undo script supplied');
        }

        final operations = _operationsFactory.create(_client, _placeholders);
        final transactional = _client.supportsSql() && _dialect.isRelational();

        if (transactional) await _client.beginTransaction();
        try {
          await migration.down(operations);
          await _historyRepository.remove(row.getVersion());
          if (transactional) await _client.commitTransaction();
          reverted.add(row);
        } on Object catch (error) {
          if (transactional) await _client.rollbackTransaction();
          throw MigrationException('Undo of ${row.getVersion()} failed: $error', error);
        }
      }

      return MigrationResult(mode: MigrationMode.undo, reverted: reverted);
    } finally {
      await _lockManager.releaseLock();
    }
  }

  // ---------------------------------------------------------------------------
  // MigrationGenerationEngine
  // ---------------------------------------------------------------------------

  @override
  Future<MigrationResult> generate(Iterable<Type> entityTypes) async {
    final generator = _generator;
    if (generator == null) {
      throw MigrationException('Migration generation requires an EntityMigrationGenerator');
    }

    final types = entityTypes.isNotEmpty ? entityTypes : (_entityTypeProvider?.call() ?? const <Type>[]);
    if (types.isEmpty) {
      return MigrationResult(mode: MigrationMode.generate);
    }

    await _historyRepository.ensureInitialized();
    final available = _checkDuplicates(await _resolveAvailable());
    final applied = await _historyRepository.findAll();
    final nextVersion = _versions.next([...available, ...applied.map(HistoricalMigration.new)]);

    final generated = await generator.generate(types, nextVersion: nextVersion);
    final migration = generated.getMigration();
    if (migration == null) {
      _logger.info('No entity changes detected — nothing to generate');
      return MigrationResult(mode: MigrationMode.generate);
    }

    if (_properties.dryRun) {
      if (migration is SqlMigration) {
        for (final statement in migration.getStatements()) {
          _logger.info('[dry-run] $statement');
        }
      }
      return MigrationResult(mode: MigrationMode.generate);
    }

    final result = await _migrate(
      additional: [migration],
      mode: MigrationMode.generate,
      allowBaseline: false,
    );
    await generator.persist(generated);
    return result;
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_resolve_available}
  /// Resolves every source into one list of migrations.
  ///
  /// Sources are queried in order and their results concatenated. No duplicate
  /// check is done here; [_checkDuplicates] does it.
  ///
  /// ### Returns
  /// The concatenated migrations, in source order.
  /// {@endtemplate}
  Future<List<Migration>> _resolveAvailable() async {
    final migrations = <Migration>[];
    for (final source in _sources) {
      migrations.addAll(await source.resolve());
    }
    return migrations;
  }

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_check_duplicates}
  /// Rejects migrations that share an id.
  ///
  /// Two migrations with the same [Migration.getId] would make the history
  /// ambiguous, so this throws before anything is applied.
  ///
  /// ### Returns
  /// The same list, when it is unique.
  ///
  /// ### Throws
  /// [MigrationException] naming the duplicated identity.
  ///
  /// ### Parameters
  /// - [migrations]: the combined migrations to check.
  /// {@endtemplate}
  List<Migration> _checkDuplicates(List<Migration> migrations) {
    final seen = <String>{};
    for (final migration in migrations) {
      if (!seen.add(migration.getId())) {
        throw MigrationException('Duplicate migration identity ${migration.getId()} in the supplied set');
      }
    }
    return migrations;
  }

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_maybe_baseline}
  /// Records a baseline row when the history is empty and migrations exist.
  ///
  /// Only when `baselineOnMigrate` is enabled, nothing has been applied and at
  /// least one migration is available. The row uses `baselineVersion` and
  /// `baselineDescription`.
  ///
  /// ### Parameters
  /// - [applied]: the rows currently in the history.
  /// - [available]: the migrations the sources supply.
  /// {@endtemplate}
  Future<void> _maybeBaseline(List<AppliedMigration> applied, List<Migration> available) async {
    if (!_properties.baselineOnMigrate || applied.isNotEmpty || available.isEmpty) {
      return;
    }

    final version = MigrationVersion.parse(_properties.baselineVersion);
    await _historyRepository.recordApplied(
      AppliedMigration(
        version: version.getValue(),
        description: _properties.baselineDescription,
        type: MigrationType.baseline,
        checksum: '',
        installedBy: _installedBy(),
        installedOn: DateTime.now().toUtc(),
        success: true,
      ),
    );
    _logger.info('Baselined schema history at version ${version.getValue()}');
  }

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_acquire_lock}
  /// Acquires the migration lock, retrying.
  ///
  /// Makes at least one attempt (`lockRetryCount` is clamped to a minimum of
  /// one), waiting 100 ms between attempts.
  ///
  /// ### Throws
  /// [MigrationException] when every attempt fails.
  ///
  /// ### Behavior
  /// It calls [MigrationLockManager.acquireLock] up to `lockRetryCount` times
  /// (at least once), waiting 100 milliseconds between failed attempts.
  /// {@endtemplate}
  Future<void> _acquireLock() async {
    final attempts = _properties.lockRetryCount < 1 ? 1 : _properties.lockRetryCount;
    for (var attempt = 0; attempt < attempts; attempt++) {
      if (await _lockManager.acquireLock()) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    throw MigrationException('Could not acquire the migration lock after $attempts attempts');
  }

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_sorted_callbacks}
  /// Returns the callbacks sorted by ascending order.
  ///
  /// It copies the list first, so the configured callbacks are not reordered.
  /// The sort is not stable: equal orders have no guaranteed relative order.
  ///
  /// ### Returns
  /// A new list, sorted by [MigrationCallback.getOrder].
  /// {@endtemplate}
  List<MigrationCallback> _sortedCallbacks() {
    final callbacks = [..._callbacks];
    OrderComparator.sortList(callbacks);
    return callbacks;
  }

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_fire}
  /// Invokes one hook on every callback, in order.
  ///
  /// Each call is awaited, so callbacks run sequentially. An exception stops
  /// the sequence and propagates to the caller.
  ///
  /// ### Parameters
  /// - [callbacks]: the sorted hooks to invoke.
  /// - [invoke]: the adapter that calls the right hook on one callback.
  /// - [event]: the context passed to every call.
  /// {@endtemplate}
  Future<void> _fire(
    List<MigrationCallback> callbacks,
    Future<void> Function(MigrationCallback callback, MigrationCallbackContext event) invoke,
    MigrationCallbackContext event,
  ) async {
    for (final callback in callbacks) {
      await invoke(callback, event);
    }
  }

  /// {@template jetleaf_data_migration_engine_abstract_migration_engine_installed_by}
  /// The principal recorded on history rows.
  ///
  /// Uses `installedBy` when configured, otherwise `jetleaf`.
  ///
  /// ### Returns
  /// [MigrationProperties.installedBy] when set, otherwise the literal
  /// `jetleaf`.
  /// {@endtemplate}
  String _installedBy() => _properties.installedBy ?? 'jetleaf';

  @override
  List<Object?> equalizedProperties() => [_client, _dialect, _properties, _operationsFactory];
}