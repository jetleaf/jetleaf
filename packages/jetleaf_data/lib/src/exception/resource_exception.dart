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

/// {@template jetleaf_cannot_get_connection_exception}
/// A connection could not be acquired from a connection factory or pool.
///
/// Typical causes are a closed pool, exhausted capacity, or a checkout that
/// timed out. The pool throws it after its timeout, so treat it as
/// backpressure rather than a transient glitch.
///
/// ### Handling
/// Shorten transactions or raise the pool size before retrying; an immediate
/// retry usually fails again. Ensure every lease is closed.
/// {@endtemplate}
class CannotGetDatabaseConnectionException extends DataAccessException {
  /// {@template jetleaf_cannot_get_connection_exception_constructor}
  /// Creates a connection-acquisition exception.
  ///
  /// ### Parameters
  /// - [message]: the pool or factory's description.
  /// - [cause]: the underlying error, if any.
  /// {@endtemplate}
  CannotGetDatabaseConnectionException(super.message, [super.cause]);
}

/// {@template jetleaf_cannot_get_jdbc_connection_exception}
/// Compatibility alias for [CannotGetDatabaseConnectionException].
///
/// It is the same type under the older JDBC-flavoured name, so code written
/// against either name keeps compiling and catching either name catches both.
/// Prefer the database-neutral name in new code.
/// {@endtemplate}
typedef CannotGetJdbcConnectionException = CannotGetDatabaseConnectionException;

/// {@template jetleaf_data_access_resource_failure_exception}
/// A data access resource failed completely while in use.
///
/// A connection, cursor or result stream broke - unlike
/// [CannotGetDatabaseConnectionException], which is about acquiring one.
///
/// ### Notes
/// No code in `jetleaf_data` currently throws it; driver adapters or
/// application code do.
///
/// ### Handling
/// Treat it as a connection loss: discard the connection, do not reuse it, and
/// retry the whole unit of work if it is safe to repeat.
/// {@endtemplate}
class DataAccessResourceFailureException extends DataAccessException {
  /// {@template jetleaf_data_access_resource_failure_exception_constructor}
  /// Creates a resource-failure exception.
  ///
  /// ### Parameters
  /// - [message]: what failed.
  /// - [cause]: the underlying error, if any.
  /// {@endtemplate}
  DataAccessResourceFailureException(super.message, [super.cause]);
}

/// {@template jetleaf_query_timeout_exception}
/// Query execution exceeded its configured timeout.
///
/// It signals that the statement, not the connection, was too slow.
///
/// ### Notes
/// No code in `jetleaf_data` currently throws it; the transaction timeout is
/// declarative at present.
///
/// ### Handling
/// Inspect the statement and its indexes; a retry only helps if the load was
/// transient.
/// {@endtemplate}
class QueryTimeoutException extends DataAccessException {
  /// {@template jetleaf_query_timeout_exception_constructor}
  /// Creates a query-timeout exception.
  ///
  /// ### Parameters
  /// - [message]: the statement or timeout description.
  /// - [cause]: the underlying error, if any.
  /// {@endtemplate}
  QueryTimeoutException(super.message, [super.cause]);
}
