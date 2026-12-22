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

import './data_access_exception.dart';

/// {@template jetleaf_optimistic_lock_exception}
/// A versioned write lost a race with another writer.
///
/// It is thrown when an `UPDATE` or `DELETE` on an entity carrying
/// `@DataVersion` affects no row: the version in the entity is older than the
/// stored one, or the row no longer exists. The document update path can also
/// throw it when no document matches.
///
/// ### Why it happens
/// Two callers loaded the same row, both changed it, and the second write used
/// the old version in its predicate.
///
/// ### Handling
/// Reload the entity, reapply the change and retry - or surface the conflict
/// to the caller. Never ignore it: the write did not happen.
/// {@endtemplate}
class OptimisticLockException extends DataAccessException {
  /// {@template jetleaf_optimistic_lock_exception_constructor}
  /// Creates an optimistic-lock exception.
  ///
  /// ### Parameters
  /// - [message]: usually names the entity and id.
  /// - [cause]: the underlying error, if any.
  /// {@endtemplate}
  OptimisticLockException(super.message, [super.cause]);
}

/// {@template jetleaf_pessimistic_locking_failure_exception}
/// A pessimistic database lock could not be acquired, or a deadlock aborted
/// the statement.
///
/// Unlike [OptimisticLockException], no version check happened: the database
/// itself refused the lock (SQLite `database is locked`, MySQL lock wait
/// timeout, PostgreSQL deadlock, ...). The row was not necessarily changed by
/// another writer - the engine gave up waiting for exclusive access.
///
/// ### Why it happens
/// Another transaction holds a conflicting lock, a lock-ordering cycle turned
/// into a deadlock, or a statement waited longer than the configured timeout.
///
/// ### Handling
/// Retry the whole transaction after a short backoff, keep transactions short
/// and acquire locks in a consistent order. Reloading a single entity does not
/// help, because the problem is the lock, not a stale version.
///
/// ### See Also
/// - [OptimisticLockException]
/// - [DataAccessException]
/// {@endtemplate}
class PessimisticLockingFailureException extends DataAccessException {
  /// {@template jetleaf_pessimistic_locking_failure_exception_constructor}
  /// Creates a pessimistic-lock failure.
  ///
  /// ### Parameters
  /// - [message]: the failing statement and driver message.
  /// - [cause]: the underlying driver error, which usually carries the
  ///   engine's lock or deadlock code.
  ///
  /// ### Notes
  /// Pass the driver error as [cause] so a retry policy can inspect the engine
  /// code instead of parsing the message.
  /// {@endtemplate}
  PessimisticLockingFailureException(super.message, [super.cause]);
}