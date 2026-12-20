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

/// {@template jetleaf_data_access_exception}
/// Root exception class for all **data access and persistence errors** thrown
/// by the JetLeaf Data module.
///
/// Provides callers with a store-agnostic exception model across relational SQL and document
/// databases while preserving the underlying driver [cause].
///
/// ### Usage Example
/// ```dart
/// try {
///   await userRepository.save(user);
/// } on OptimisticLockException catch (e) {
///   // Handle concurrent modification conflict
/// } on DataAccessException catch (e) {
///   // Handle general persistence failure
/// }
/// ```
///
/// ### Exception hierarchy
/// - Grammar and constraints: [BadSqlGrammarException], [DuplicateKeyException].
/// - Concurrency: [OptimisticLockException].
/// - Results: [EntityNotFoundException], [IncorrectResultSizeDataAccessException],
///   [EmptyResultDataAccessException].
/// - Infrastructure: [CannotGetDatabaseConnectionException],
///   [DataAccessResourceFailureException], [QueryTimeoutException].
/// - Transactions: [TransactionException].
/// - Mapping and queries: [EntityMappingException], [QueryDerivationException].
/// - Migrations: [MigrationException].
///
/// ### See Also
/// - [OptimisticLockException]
/// - [DuplicateKeyException]
/// - [EntityMappingException]
/// - [QueryDerivationException]
/// - [TransactionException]
/// {@endtemplate}
class DataAccessException extends RuntimeException {
  /// Creates a data access exception.
  ///
  /// ### Parameters
  /// - [message]: a human-readable description.
  /// - [cause]: the underlying driver or lower-level error, if any. It is kept
  ///   for diagnosis and is not part of the message.
  DataAccessException(super.message, [Object? cause]) : super(cause: cause);
}

/// {@template jetleaf_bad_sql_grammar_exception}
/// The statement was rejected for invalid syntax or unknown tables/columns.
///
/// It distinguishes a query that the engine could not even parse from one that
/// failed at runtime. No code in `jetleaf_data` currently throws it: driver
/// adapters or application code translate engine errors into it.
/// {@endtemplate}
class BadSqlGrammarException extends DataAccessException {
  /// Creates a bad-grammar exception.
  ///
  /// ### Parameters
  /// - [message]: the engine's description.
  /// - [cause]: the underlying error.
  BadSqlGrammarException(super.message, [super.cause]);
}

/// {@template jetleaf_duplicate_key_exception}
/// A write violated a primary-key or unique-index constraint.
///
/// Catch it when an insert may race with another one, and retry or report a
/// conflict. No code in `jetleaf_data` currently throws it: driver adapters or
/// application code translate engine errors into it.
/// {@endtemplate}
class DuplicateKeyException extends DataAccessException {
  /// Creates a duplicate-key exception.
  ///
  /// ### Parameters
  /// - [message]: the engine's description.
  /// - [cause]: the underlying error.
  DuplicateKeyException(super.message, [super.cause]);
}

/// {@template jetleaf_optimistic_lock_exception}
/// A versioned write lost a race with another writer.
///
/// It is thrown when an `UPDATE` or `DELETE` on an entity carrying
/// `@DataVersion` affects no row: the version in the entity is older than the
/// stored one, or the row no longer exists. The document update path can also
/// throw it when no document matches.
///
/// Reload the entity and retry, or surface the conflict to the caller.
/// {@endtemplate}
class OptimisticLockException extends DataAccessException {
  /// Creates an optimistic-lock exception.
  ///
  /// ### Parameters
  /// - [message]: usually names the entity and id.
  /// - [cause]: the underlying error, if any.
  OptimisticLockException(super.message, [super.cause]);
}

/// {@template jetleaf_entity_not_found_exception}
/// An entity that was expected to exist is absent from the store.
///
/// It carries the entity type and the looked-up identifier so callers can build
/// a precise `404` response. No code in `jetleaf_data` currently throws it;
/// application code or a future repository API can.
/// {@endtemplate}
class EntityNotFoundException extends DataAccessException {
  /// The runtime type of the missing entity.
  final Type? entityType;

  /// The identifier that was looked up.
  final Object? id;

  /// Creates an entity-not-found exception.
  ///
  /// ### Parameters
  /// - [message]: a human-readable description.
  /// - [entityType]: the missing entity's type, if known.
  /// - [id]: the identifier that was looked up, if known.
  /// - [cause]: the underlying error, if any.
  EntityNotFoundException(
    String message, {
    this.entityType,
    this.id,
    Object? cause,
  }) : super(message, cause);

  /// Returns the runtime [Type] of the missing entity, if known.
  Type? getEntityType() => entityType;

  /// Returns the identifier that was looked up, if known.
  Object? getId() => id;
}

/// {@template jetleaf_incorrect_result_size_exception}
/// A query returned a different number of rows than expected (typically more
/// than one for a single-result method).
///
/// The repository proxy throws it when a method returning one entity matches
/// several rows. Fetch a collection or narrow the predicate instead.
/// {@endtemplate}
class IncorrectResultSizeDataAccessException extends DataAccessException {
  /// The expected number of rows.
  final int expectedSize;

  /// The actual number of rows returned, if known.
  final int? actualSize;

  /// Creates an incorrect-result-size exception.
  ///
  /// ### Parameters
  /// - [message]: a description, usually naming the method and counts.
  /// - [expectedSize]: the maximum expected rows.
  /// - [actualSize]: the rows actually returned.
  IncorrectResultSizeDataAccessException(
    super.message,
    this.expectedSize, [
    this.actualSize,
  ]);

  /// Returns the expected number of rows.
  int getExpectedSize() => expectedSize;

  /// Returns the actual number of rows returned, if known.
  int? getActualSize() => actualSize;
}

/// {@template jetleaf_empty_result_exception}
/// A query that must return exactly one value returned nothing.
///
/// This is the cardinality counterpart of
/// [IncorrectResultSizeDataAccessException]: zero rows for a required single
/// result is an error, while zero rows for a nullable single result yields
/// `null`. The shared executor throws it so generated and hand-written
/// repositories behave identically.
/// {@endtemplate}
class EmptyResultDataAccessException extends DataAccessException {
  /// The expected number of rows, normally `1`.
  final int expectedSize;

  /// Creates an empty-result exception.
  ///
  /// ### Parameters
  /// - [message]: a description naming the query.
  /// - [expectedSize]: the minimum expected rows, default `1`.
  EmptyResultDataAccessException(super.message, [this.expectedSize = 1]);

  /// Returns the expected number of rows.
  int getExpectedSize() => expectedSize;
}

/// {@template jetleaf_cannot_get_connection_exception}
/// A connection could not be acquired from a connection factory or pool.
///
/// Typical causes are a closed pool, exhausted capacity, or a checkout that
/// timed out. The pool throws it after its timeout, so treat it as
/// backpressure: shorten transactions or raise the pool size before retrying.
/// {@endtemplate}
class CannotGetDatabaseConnectionException extends DataAccessException {
  /// Creates a connection-acquisition exception.
  ///
  /// ### Parameters
  /// - [message]: the pool or factory's description.
  /// - [cause]: the underlying error, if any.
  CannotGetDatabaseConnectionException(super.message, [super.cause]);
}

/// Compatibility alias for [CannotGetDatabaseConnectionException].
///
/// Kept so code written against the older JDBC-flavoured name keeps compiling.
/// It is the same type, so catching either name catches both.
typedef CannotGetJdbcConnectionException = CannotGetDatabaseConnectionException;

/// {@template jetleaf_data_access_resource_failure_exception}
/// A data access resource (connection, cursor or result stream) failed
/// completely.
///
/// Unlike [CannotGetDatabaseConnectionException], which is about acquiring a
/// resource, this reports a resource that broke while in use. No code in
/// `jetleaf_data` currently throws it; driver adapters or application code do.
/// {@endtemplate}
class DataAccessResourceFailureException extends DataAccessException {
  /// Creates a resource-failure exception.
  ///
  /// ### Parameters
  /// - [message]: what failed.
  /// - [cause]: the underlying error, if any.
  DataAccessResourceFailureException(super.message, [super.cause]);
}

/// {@template jetleaf_query_timeout_exception}
/// Query execution exceeded its configured timeout.
///
/// It signals that the statement, not the connection, was too slow. No code in
/// `jetleaf_data` currently throws it; the transaction timeout is declarative
/// at present.
/// {@endtemplate}
class QueryTimeoutException extends DataAccessException {
  /// Creates a query-timeout exception.
  ///
  /// ### Parameters
  /// - [message]: the statement or timeout description.
  /// - [cause]: the underlying error, if any.
  QueryTimeoutException(super.message, [super.cause]);
}

/// {@template jetleaf_transaction_exception}
/// The base class for transaction management failures.
///
/// Catch it to handle any transaction problem; the concrete subclasses say
/// which one.
/// {@endtemplate}
class TransactionException extends DataAccessException {
  /// Creates a transaction exception.
  ///
  /// ### Parameters
  /// - [message]: what went wrong.
  /// - [cause]: the underlying error, if any.
  TransactionException(super.message, [super.cause]);
}

/// {@template jetleaf_mandatory_transaction_exception}
/// A method requiring an ambient transaction was called without one.
///
/// Thrown when `Propagation.mandatory` is used outside a transaction. The fix
/// is to call the method from within a transactional boundary.
/// {@endtemplate}
class MandatoryTransactionException extends TransactionException {
  /// Creates a mandatory-transaction exception.
  ///
  /// ### Parameters
  /// - [message]: what went wrong.
  /// - [cause]: the underlying error, if any.
  MandatoryTransactionException(super.message, [super.cause]);
}

/// {@template jetleaf_nested_transaction_exception}
/// A nested transaction or savepoint was requested where the driver does not
/// support it.
///
/// The current transaction model has no savepoints, so no code throws this
/// yet; it exists for drivers or extensions that add them.
/// {@endtemplate}
class NestedTransactionException extends TransactionException {
  /// Creates a nested-transaction exception.
  ///
  /// ### Parameters
  /// - [message]: what went wrong.
  /// - [cause]: the underlying error, if any.
  NestedTransactionException(super.message, [super.cause]);
}

/// {@template jetleaf_transaction_system_exception}
/// A general transaction system error.
///
/// It is thrown for a missing transaction manager (when a `@Transactional`
/// method is invoked with none bound) and for `Propagation.never` when a
/// transaction is already active.
/// {@endtemplate}
class TransactionSystemException extends TransactionException {
  /// Creates a transaction-system exception.
  ///
  /// ### Parameters
  /// - [message]: what went wrong.
  /// - [cause]: the underlying error, if any.
  TransactionSystemException(super.message, [super.cause]);
}

/// {@template jetleaf_entity_mapping_exception}
/// An entity class or attribute could not be mapped to or from its persistent
/// representation.
///
/// Raised for a missing `@Id` column, a delete of an entity without an
/// identifier, an unresolvable relationship target, or a contract type with no
/// inferable entity. The entity type is carried when known.
/// {@endtemplate}
class EntityMappingException extends DataAccessException {
  /// The entity type that failed to map.
  final Type? entityType;

  /// Creates an entity-mapping exception.
  ///
  /// ### Parameters
  /// - [message]: what could not be mapped.
  /// - [entityType]: the offending entity type, if known.
  /// - [cause]: the underlying error, if any.
  EntityMappingException(
    String message, {
    this.entityType,
    Object? cause,
  }) : super(message, cause);

  /// Returns the entity [Type] that failed to map, if known.
  Type? getEntityType() => entityType;
}

/// {@template jetleaf_query_derivation_exception}
/// A repository query method name could not be parsed, or referenced an
/// unmapped property path.
///
/// It is thrown at invocation time by the method-name parser, the parameter
/// binder and the repository proxy. The offending method name is carried when
/// known, so the message can point at the method.
/// {@endtemplate}
class QueryDerivationException extends DataAccessException {
  /// The repository method name that failed derivation.
  final String? methodName;

  /// Creates a query-derivation exception.
  ///
  /// ### Parameters
  /// - [message]: why derivation failed.
  /// - [methodName]: the repository method, if known.
  /// - [cause]: the underlying error, if any.
  QueryDerivationException(
    String message, {
    this.methodName,
    Object? cause,
  }) : super(message, cause);

  /// Returns the repository method name that failed derivation, if known.
  String? getMethodName() => methodName;
}

/// {@template jetleaf_migration_exception}
/// A schema migration failed validation, checksum verification or execution.
///
/// It is the common failure type of the migration subsystem: parsing, history,
/// locking, generation and per-migration execution all report through it, often
/// wrapping the original error as the cause.
/// {@endtemplate}
class MigrationException extends DataAccessException {
  /// Creates a migration exception.
  ///
  /// ### Parameters
  /// - [message]: what went wrong.
  /// - [cause]: the underlying error, if any.
  MigrationException(super.message, [super.cause]);
}