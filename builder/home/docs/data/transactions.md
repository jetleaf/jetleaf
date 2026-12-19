---
title: Transactions
description: Declare transactional boundaries with @Transactional, choose propagation and isolation, and programmatically manage transactions with PlatformTransactionManager.
---

# Transactions

Persistent work that spans several repository calls should commit or roll back as one unit. Jetleaf provides declarative transactions with `@Transactional` and a programmatic API through `PlatformTransactionManager`.

## The transaction lifecycle

The interceptor is a generated proxy around the annotated method. The `TransactionManagerBinder` resolves the `PlatformTransactionManager` once at startup and binds it to the interceptor. On entry the interceptor obtains a `TransactionStatus` and runs the method inside a forked `Zone` bound to a `TransactionContext`. On exit it commits if the method returned and the status is not rollback-only, or rolls back if it threw or was marked rollback-only.

Only the participant that started the physical transaction releases the connection. A joined participant (`required`, `mandatory`, or `supports` with an existing transaction) leaves the connection leased by the outer owner: its commit is a no-op, and its rollback only marks the shared context rollback-only.

The `Zone` binding is what lets repository calls deeper in the call graph join the same transaction, including across `await` boundaries. It is also why a direct self-call bypasses the boundary: the proxy is never entered.

## `@Transactional`

Annotate a method or an entire class:

```dart title="lib/transfer_service.dart"
@Service()
class TransferService {
  final AccountRepository _accounts;

  TransferService(this._accounts);

  @Transactional()
  Future<void> transfer(String fromId, String toId, int cents) async {
    final from = await _accounts.findById(fromId);
    final to = await _accounts.findById(toId);
    if (from == null || to == null || from.balance < cents) {
      throw InsufficientFundsException();
    }

    await _accounts.save(from..balance -= cents);
    await _accounts.save(to..balance += cents);
  }
}
```

If the method throws, the interceptor checks the thrown object against `noRollbackFor` first and `rollbackFor` second. A match rolls back; otherwise the transaction is committed and the exception still propagates. If the method returns normally, the transaction commits.

| Option | Default | Description |
| --- | --- | --- |
| `propagation` | `Propagation.required` | How an existing transaction is handled. |
| `isolation` | `Isolation.readCommitted` | Declared isolation level. The built-in manager stores it but does not apply it. |
| `timeoutSeconds` | `30` | Declared timeout. The built-in manager does not enforce it. |
| `readOnly` | `false` | Marks the transaction read-only; applied only when a new transaction starts. |
| `rollbackFor` | `[ClassType<Exception>(), ClassType<Error>()]` | Object types that trigger rollback. |
| `noRollbackFor` | `[]` | Object types that commit instead of rolling back; checked first. |

`@Transactional` works on service methods invoked through generated proxies. Make sure the class is a pod, and run `jl build` after adding or changing methods.

## Propagation

| Value | Existing transaction | No transaction |
| --- | --- | --- |
| `required` | Joins the outer transaction. | Starts a new transaction. |
| `requiresNew` | Suspends the outer transaction and starts an independent one. | Starts a new transaction. |
| `mandatory` | Joins the outer transaction. | Throws `MandatoryTransactionException`. |
| `supports` | Joins the outer transaction. | Runs without a transaction. |
| `notSupported` | Suspends the outer transaction. | Runs without a transaction. |
| `never` | Throws `TransactionSystemException`. | Runs without a transaction. |

The ambient transaction is tracked in a forked `Zone`. `requiresNew` shadows the outer transaction in a child zone and starts an independent one; it does not suspend or release the outer physical transaction, which stays open holding its connection. A nested `requiresNew` therefore needs a second pooled connection and can time out with `CannotGetDatabaseConnectionException` when the pool is small. A `rollbackOnly` mark on a joined participant propagates to the outermost owner so the whole unit rolls back.

Joining an existing transaction ignores the inner `isolation`, `timeoutSeconds` and `readOnly`; they only apply when a new transaction starts.

```dart title="lib/audit_service.dart"
@Transactional(propagation: Propagation.requiresNew)
Future<void> writeAudit(AuditEntry entry) async {
  await _audits.save(entry);
}
```

In this example the audit entry commits even if the caller's transaction later rolls back, because it runs in a separate transaction.

## Isolation

`Isolation` values map to the standard SQL levels:

| Value | Prevents |
| --- | --- |
| `readUncommitted` | Nothing; permits dirty, non-repeatable, and phantom reads. |
| `readCommitted` | Dirty reads. |
| `repeatableRead` | Dirty and non-repeatable reads. |
| `serializable` | Dirty, non-repeatable, and phantom reads. |

Use the weakest level that meets your consistency requirements.

`isolation` is currently metadata only: `DataSourceTransactionManager` never issues `SET TRANSACTION ISOLATION LEVEL`, and `DatabaseClient` has no isolation hook. A custom `PlatformTransactionManager` could read it from `status.getDefinition()`; the built-in one does not.

## Read-only transactions

`readOnly: true` marks the transaction read-only with the manager and can pass a hint to the driver. It is applied only when the call starts a new transaction, and it is not a guarantee that writes fail. Use it for multi-query reads, and keep real writes out of those methods.

## Rollback rules

By default, `Exception` and `Error` roll back the transaction. Use `rollbackFor` and `noRollbackFor` to refine this when a checked failure should not undo successful writes, or when a custom error should force rollback:

```dart title="lib/report_service.dart"
@Transactional(
  rollbackFor: [ClassType<DomainException>()],
  noRollbackFor: [ClassType<DuplicateNotificationException>()],
  timeoutSeconds: 10,
  readOnly: true,
)
Future<Report> buildReport(ReportRequest request) async {
  // read-only transaction; no rollback for duplicate notification skips
}
```

## Transaction manager resolution

`DataAutoConfiguration` registers `TransactionalMethodInterceptor` and a `TransactionManagerBinder`. At startup the manager is resolved in this order:

1. An explicit `PlatformTransactionManager` pod, if registered.
2. Otherwise, a `DataSourceTransactionManager` built from the available `ConnectionFactory` pod.
3. Otherwise the interceptor stays unbound: the application still starts, and the first `@Transactional` call throws `TransactionSystemException`.

To use an explicit manager, register it as a pod:

```dart title="lib/transaction_config.dart"
@Configuration()
class TransactionConfig {
  @Pod()
  PlatformTransactionManager transactionManager(ConnectionFactory connections) =>
      DataSourceTransactionManager(connections);
}
```

`DataSourceTransactionManager` supports transaction-aware connections through `ConnectionFactory` (including `DefaultConnectionPool`) and releases the connection when the transaction that started it commits or rolls back. Any uncommitted transaction is rolled back when a leased connection returns to the pool.

There are no savepoints and no `nested` propagation, and the package has no transaction-template helper: the manual `getTransaction`/`commit`/`rollback` pattern below is the programmatic option.

## Programmatic transactions

When you need fine-grained control, inject `PlatformTransactionManager` and use `DefaultTransactionDefinition`:

```dart title="lib/import_service.dart"
@Service()
class ImportService {
  final PlatformTransactionManager _tx;
  final ImportBatchRepository _batches;

  ImportService(this._tx, this._batches);

  Future<void> importBatch(List<Record> records) async {
    final definition = const DefaultTransactionDefinition(
      propagation: Propagation.requiresNew,
      isolation: Isolation.serializable,
      timeoutSeconds: 120,
    );

    final status = await _tx.getTransaction(definition);
    try {
      for (final record in records) {
        await _batches.insert(record);
      }
      await _tx.commit(status);
    } catch (_) {
      if (!status.isCompleted()) {
        await _tx.rollback(status);
      }
      rethrow;
    }
  }
}
```

`TransactionStatus` exposes `isNewTransaction()`, `isRollbackOnly()`, `setRollbackOnly()`, `isCompleted()`, and `getContext()`. Calling `setRollbackOnly()` marks the transaction so the manager rolls back at commit time.

## Transaction naming

For logging, tracing, and debugging, `DefaultTransactionDefinition` accepts a `name`. Include the business operation so slow-transaction logs identify the feature rather than just the service class.

## Common pitfalls

- Calling a `@Transactional` method directly with `this.method()` bypasses the proxy. Inject the service through its interface or call from another pod.
- Long-running HTTP calls inside a transaction hold database connections. Keep transactions to persistence work.
- `readOnly: true` is a hint; the database may enforce it, and the manager marks the transaction accordingly.
- Exceptions caught inside the method do not trigger rollback. Rethrow or mark the transaction rollback-only.
- AOT apps must be rebuilt after changing `@Transactional` annotations so interception metadata stays current.
