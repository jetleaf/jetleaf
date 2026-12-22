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

import '../migration/core/migration_models.dart';

/// {@template jetleaf_data_event_migration_event_migration_started_event}
/// Published just before the migration strategy runs.
///
/// Emitted by the migration initializer once the engine, sources, history
/// repository and strategy are ready, immediately before
/// `MigrationStrategy.run` executes. It marks the beginning of one migration
/// operation, so listeners can open resources, start timers or log what is
/// about to happen.
///
/// The event carries the [MigrationMode] selected for the run (for example
/// `migrate`, `validate` or `info`) in [mode]. The [ApplicationContext] that
/// published it is available from [getSource] or [getApplicationContext].
///
/// Listeners register as `ApplicationEventListener<MigrationStartedEvent>`
/// on the application context. The event is informational: the migration
/// proceeds regardless of what listeners do, and an exception thrown by a
/// listener is caught and logged by the event publisher.
///
/// ### Example
/// ```dart
/// class MigrationStartedLogger implements ApplicationEventListener<MigrationStartedEvent> {
///   @override
///   void onApplicationEvent(MigrationStartedEvent event) {
///     print('Migration ${event.mode.name} started');
///   }
/// }
/// ```
///
/// ### See Also
/// - [MigrationCompletedEvent]
/// - [MigrationFailedEvent]
/// - [MigrationMode]
/// {@endtemplate}
class MigrationStartedEvent extends ApplicationContextEvent {
  /// {@template jetleaf_data_event_migration_event_migration_started_event_mode}
  /// Operation about to run.
  ///
  /// The [MigrationMode] configured through `jetleaf.data.migration.mode`,
  /// such as `migrate`, `validate` or `info`. Read it to know which work the
  /// run will perform; the same mode is reported later by
  /// [MigrationCompletedEvent.result] or [MigrationFailedEvent.mode].
  ///
  /// ### See Also
  /// - [MigrationMode]
  /// - [MigrationStartedEvent]
  /// {@endtemplate}
  final MigrationMode mode;

  /// {@template jetleaf_data_event_migration_event_migration_started_event_constructor}
  /// Creates an event announcing the start of a migration run.
  ///
  /// ### Parameters
  /// - [source]: the [ApplicationContext] publishing the event.
  /// - [mode]: the [MigrationMode] that is about to run.
  ///
  /// ### See Also
  /// - [MigrationStartedEvent]
  /// {@endtemplate}
  MigrationStartedEvent(super.source, this.mode);

  @override
  String getPackageName() => PackageNames.DATA;
}

/// {@template jetleaf_data_event_migration_event_migration_completed_event}
/// Published after the migration strategy completes successfully.
///
/// Emitted by the migration initializer when `MigrationStrategy.run` returns
/// without throwing, carrying the [MigrationResult] it produced in [result].
/// Together with [MigrationStartedEvent] and [MigrationFailedEvent] it forms
/// the lifecycle of one migration operation: after the started event, exactly
/// one of this event or the failed event follows.
///
/// The result describes what the run did: the mode, the applied and reverted
/// history rows, the states observed by info or validation, the execution time
/// and the success flag. Which lists are populated depends on the mode.
///
/// Listeners register as `ApplicationEventListener<MigrationCompletedEvent>`.
/// A listener that throws does not change the outcome: the publisher catches
/// and logs the error.
///
/// ### Example
/// ```dart
/// class MigrationCompletedLogger implements ApplicationEventListener<MigrationCompletedEvent> {
///   @override
///   void onApplicationEvent(MigrationCompletedEvent event) {
///     final result = event.result;
///     print('${result.getMode().name} finished in ${result.getExecutionTime()}ms');
///   }
/// }
/// ```
///
/// ### See Also
/// - [MigrationStartedEvent]
/// - [MigrationFailedEvent]
/// - [MigrationResult]
/// {@endtemplate}
class MigrationCompletedEvent extends ApplicationContextEvent {
  /// {@template jetleaf_data_event_migration_event_migration_completed_event_result}
  /// Summary produced by the engine.
  ///
  /// The [MigrationResult] returned by the strategy: the mode, the history
  /// rows applied or reverted, the states reported by info or validation, the
  /// elapsed time and the success flag. Use [MigrationResult.getMode] to decide
  /// which of its lists are meaningful. This event is published only for a
  /// successful run; a failure is reported by [MigrationFailedEvent] instead.
  ///
  /// ### See Also
  /// - [MigrationResult]
  /// - [MigrationCompletedEvent]
  /// {@endtemplate}
  final MigrationResult result;

  /// {@template jetleaf_data_event_migration_event_migration_completed_event_constructor}
  /// Creates an event reporting a successful migration run.
  ///
  /// ### Parameters
  /// - [source]: the [ApplicationContext] publishing the event.
  /// - [result]: the [MigrationResult] produced by the strategy.
  ///
  /// ### See Also
  /// - [MigrationCompletedEvent]
  /// {@endtemplate}
  MigrationCompletedEvent(super.source, this.result);

  @override
  String getPackageName() => PackageNames.DATA;
}

/// {@template jetleaf_data_event_migration_event_migration_failed_event}
/// Published when the migration strategy throws.
///
/// Emitted by the migration initializer from the `catch` around
/// `MigrationStrategy.run`: it publishes this event and then rethrows the
/// error, so the original exception still propagates to the caller. It tells
/// listeners that the run in [mode] did not complete and gives them the
/// [error] object.
///
/// No [MigrationCompletedEvent] is published for the same run. The event
/// carries the raw error (a `MigrationException`, a database error, or any
/// other object the strategy threw); it does not wrap or filter it.
///
/// Listeners register as `ApplicationEventListener<MigrationFailedEvent>`.
/// They are meant for logging, metrics and cleanup; they cannot suppress the
/// rethrow.
///
/// ### Example
/// ```dart
/// class MigrationFailureLogger implements ApplicationEventListener<MigrationFailedEvent> {
///   @override
///   void onApplicationEvent(MigrationFailedEvent event) {
///     print('Migration ${event.mode.name} failed: ${event.error}');
///   }
/// }
/// ```
///
/// ### See Also
/// - [MigrationStartedEvent]
/// - [MigrationCompletedEvent]
/// - [MigrationMode]
/// {@endtemplate}
class MigrationFailedEvent extends ApplicationContextEvent {
  /// {@template jetleaf_data_event_migration_event_migration_failed_event_mode}
  /// Operation that failed.
  ///
  /// The [MigrationMode] the run was performing when the strategy threw, the
  /// same value carried by the preceding [MigrationStartedEvent]. Use it to
  /// attribute the failure to a mode such as `migrate` or `undo`.
  ///
  /// ### See Also
  /// - [MigrationMode]
  /// - [MigrationFailedEvent]
  /// {@endtemplate}
  final MigrationMode mode;

  /// {@template jetleaf_data_event_migration_event_migration_failed_event_error}
  /// Error raised by the engine.
  ///
  /// The object the strategy threw, unwrapped. It is typically a
  /// `MigrationException` with a message and a cause, but any `Object` can
  /// appear here, so check `error is MigrationException` before reading
  /// migration-specific details. The initializer rethrows the same object
  /// after publishing the event.
  ///
  /// ### See Also
  /// - [MigrationFailedEvent]
  /// {@endtemplate}
  final Object error;

  /// {@template jetleaf_data_event_migration_event_migration_failed_event_constructor}
  /// Creates an event reporting a failed migration run.
  ///
  /// ### Parameters
  /// - [source]: the [ApplicationContext] publishing the event.
  /// - [mode]: the [MigrationMode] that was running when the failure occurred.
  /// - [error]: the object thrown by the strategy.
  ///
  /// ### See Also
  /// - [MigrationFailedEvent]
  /// {@endtemplate}
  MigrationFailedEvent(super.source, this.mode, this.error);

  @override
  String getPackageName() => PackageNames.DATA;
}