---
title: Data exceptions
description: "The jetleaf_data exception hierarchy, when each error is thrown, and how to catch and handle them."
---

# Data exceptions

Every persistence error in `jetleaf_data` derives from `DataAccessException`. That gives you one catch-all across SQL and document stores while preserving the driver error as the `cause`.

```dart title="lib/user_service.dart"
@Service()
class UserService {
  UserService(this._users);

  final UserRepository _users;

  Future<void> save(User user) async {
    try {
      await _users.save(user);
    } on OptimisticLockException catch (error) {
      // reload and retry
    } on DataAccessException catch (error, stackTrace) {
      // log the cause, return a generic failure
    }
  }
}
```

Two rules:

- **Catch the most specific type first.** The hierarchy is designed for ordering.
- **Do not parse messages.** Branch on the type; inspect `cause` for driver details.

## The hierarchy

```text
DataAccessException
├─ BadSqlGrammarException
├─ DuplicateKeyException
├─ OptimisticLockException
├─ PessimisticLockingFailureException
├─ EntityNotFoundException
├─ IncorrectResultSizeDataAccessException
├─ EmptyResultDataAccessException
├─ CannotGetDatabaseConnectionException   (alias CannotGetJdbcConnectionException)
├─ DataAccessResourceFailureException
├─ QueryTimeoutException
├─ DynamicProjectionException
├─ RepositoryMetadataVersionException
├─ TransactionException
│  ├─ MandatoryTransactionException
│  ├─ NestedTransactionException
│  ├─ TransactionSystemException
│  ├─ UnexpectedRollbackException
│  └─ TransactionTimedOutException
├─ EntityMappingException
├─ QueryDerivationException
└─ MigrationException
```

## Statement and constraint errors

### `BadSqlGrammarException`

The statement was rejected for invalid syntax or an unknown table/column.

- **Cause**: generated SQL that does not match the schema, a stale schema, or a dialect mismatch.
- **Handle**: log the statement and parameters, then fix the query, dialect, or schema. Retrying an unchanged statement fails the same way.

### `DuplicateKeyException`

A write violated a primary-key or unique-index constraint.

- **Cause**: the row already exists, often a race between inserts or a manually assigned id.
- **Handle**: treat it as a conflict: retry with a fresh id or return `409`. Never retry blindly with the same key.

## Concurrency

### `OptimisticLockException`

A versioned `UPDATE` or `DELETE` affected no row because another writer changed the entity first, or the row disappeared.

- **Handle**: reload the entity, reapply the change, retry, or surface the conflict. Never ignore it: the write did not happen.

### `PessimisticLockingFailureException`

A row could not be locked - a lock wait timed out or a deadlock was detected.

- **Handle**: retry the whole transaction with backoff, or shorten the lock scope. Do not retry inside a transaction that is already doomed.

## Result cardinality

### `EntityNotFoundException`

An entity expected to exist is absent. Carries `entityType` and `id` when known.

- **Handle**: map it to `404` at the API edge.

### `IncorrectResultSizeDataAccessException`

A query returned more rows than a single-result method allows. Carries `expectedSize` and `actualSize`.

- **Handle**: fetch a collection, narrow the predicate, or add a limit. Do not silently take the first row.

### `EmptyResultDataAccessException`

A query that required exactly one value returned none. The zero-row counterpart of the previous type.

- **Handle**: treat absence as `404`, or make the method nullable if absence is expected.

## Connection and resource failures

### `CannotGetDatabaseConnectionException`

A connection could not be acquired from the pool. The alias `CannotGetJdbcConnectionException` is the same type.

- **Cause**: closed pool, exhausted capacity, checkout timeout.
- **Handle**: shorten transactions or raise the pool size before retrying; an immediate retry usually fails again. Ensure every lease is closed.

### `DataAccessResourceFailureException`

A connection, cursor, or result stream broke while in use.

- **Handle**: discard the connection, do not reuse it, and retry the whole unit of work if it is safe to repeat.

### `QueryTimeoutException`

A statement or transaction exceeded its timeout.

- **Handle**: inspect the statement and its indexes; retry only if the load was transient.

## Transaction errors

### `TransactionException`

Base type for transaction management failures. Catch it to handle any transaction problem.

### `MandatoryTransactionException`

`Propagation.mandatory` was used with no active transaction.

- **Handle**: call from inside a transactional boundary, or change the propagation to `required`.

### `NestedTransactionException`

`Propagation.nested` was requested but the resource does not support savepoints.

- **Handle**: enable savepoints in the driver, or use `required`.

### `TransactionSystemException`

A general transaction failure: no manager bound, `never` with an active transaction, unsupported isolation, or a commit/rollback failure.

- **Handle**: register a manager, stop calling the method inside a transaction, implement the driver capability, or inspect the cause.

### `UnexpectedRollbackException`

The caller asked to commit, but the transaction had been marked rollback-only by a participant, so it rolled back instead.

- **Cause**: an inner `@Transactional` call failed and its exception was swallowed.
- **Handle**: do not ignore exceptions from transactional calls. Fix the inner failure; the outer work was not committed.

### `TransactionTimedOutException`

The transaction exceeded `timeoutSeconds` and was rolled back.

- **Handle**: shorten the work, raise the timeout, or move long operations out of the transaction.

## Mapping and query derivation

### `EntityMappingException`

An entity class or attribute could not be mapped: a missing `@Id`, a delete without an identifier, an unresolvable relationship target, or a contract type with no inferable entity. Carries `entityType` when known.

- **Handle**: fix the annotations, id field, or repository contract. It is not transient.

### `QueryDerivationException`

A repository method name could not be parsed or referenced an unmapped property path. Carries `methodName` when known.

- **Handle**: rename the method, fix the operator or property, or replace it with an explicit `@Query`.

### `DynamicProjectionException`

A dynamic projection parameter could not be resolved: more than one projection parameter, a missing argument, a `Type` that is not registered, or `dynamic`.

- **Handle**: declare exactly one `Class`/`Type` parameter and pass a concrete projection type.

### `RepositoryMetadataVersionException`

A generated repository descriptor has a schema version the runtime does not support.

- **Handle**: rebuild the project with the matching `jl build` and toolchain versions.

## Migrations

### `MigrationException`

A migration failed validation, checksum verification, locking, or execution. The migration subsystem reports through it and wraps the original error as the cause.

- **Handle**: read the message and cause, fix the migration or schema, and rerun. A failed history row may need `repair` before migrating again.

## Catching correctly

```dart title="lib/import_service.dart"
@Service()
class ImportService {
  ImportService(this._unitOfWork);

  final UnitOfWork _unitOfWork;

  Future<void> importAll() async {
    try {
      await _unitOfWork.run((context) async {
        // repository calls that share the context
      });
    } on OptimisticLockException {
      // retryable
    } on DuplicateKeyException {
      // conflict
    } on DataAccessResourceFailureException {
      // connection lost: retry the whole unit of work
    } on UnexpectedRollbackException {
      // an inner transaction failed and was swallowed: do not report success
    } on MigrationException catch (error) {
      // schema/deployment problem: surface it with its cause
      rethrow;
    } on DataAccessException catch (error) {
      // last resort
    }
  }
}
```

The `cause` is preserved on every level, so `error.cause` (or the `RuntimeException` cause accessor) still holds the driver failure for logging.