---
title: Transactions
description: Declare transactional boundaries with @Transactional, choose propagation and isolation, and programmatically manage transactions with PlatformTransactionManager.
---

# Transactions

Persistent work that spans several repository calls should commit or roll back as one unit. Jetleaf provides declarative transactions with `@Transactional` and a programmatic API through `PlatformTransactionManager`.

## The transaction lifecycle

The interceptor is a generated proxy around the annotated method. On entry it asks the `TransactionManagerBinder` for the `PlatformTransactionManager`, obtains a `TransactionStatus`, and binds it to a forked `Zone`. On exit it commits if the method returned and the status is not rollback-only, or rolls back if it threw or was marked rollback-only. The connection returns to the pool after either outcome.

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

If the method throws, the transaction rolls back and the exception propagates. If it returns normally, the transaction commits.

| Option | Default | Description |
| --- | --- | --- |
| `propagation` | `Propagation.required` | How an existing transaction is handled. |
| `isolation` | `Isolation.readCommitted` | Database isolation level. |
| `timeoutSeconds` | `30` | Transaction timeout for the manager. |
| `readOnly` | `false` | Marks the transaction read-only. |
| `rollbackFor` | `[ClassType<Exception>(), ClassType<Error>()]` | Throwable types that trigger rollback. |
| `noRollbackFor` | `[]` | Throwable types that commit instead of rolling back. |

`@Transactional` works on service methods invoked through generated proxies. Make sure the class is a pod, and run `jl build` after adding or changing methods.

## Propagation

| Value | Existing transaction | No transaction |
| --- | --- | --- |
| `required` | Joins the outer transaction. | Starts a new transaction. |
| `requiresNew` | Suspends the outer transaction and starts an independent one. | Starts a new transaction. |
| `mandatory` | Joins the outer transaction. | Throws an exception. |
| `supports` | Joins the outer transaction. | Runs without a transaction. |
| `notSupported` | Suspends the outer transaction. | Runs without a transaction. |
| `never` | Throws an exception. | Runs without a transaction. |

The ambient transaction is tracked in a forked `Zone`. `requiresNew` truly suspends the outer transaction, and a `rollbackOnly` mark on a joined participant propagates to the outermost owner so the whole unit rolls back.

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

Use the weakest level that meets your consistency requirements. The database engine must support the requested level.

## Read-only transactions

`readOnly: true` marks the transaction read-only with the manager and can pass a hint to the driver. It is not a guarantee that writes fail. Use it for multi-query reads, and keep real writes out of those methods.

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
3. Otherwise, startup fails with a `TransactionSystemException`.

To use an explicit manager, register it as a pod:

```dart title="lib/transaction_config.dart"
@Configuration()
class TransactionConfig {
  @Pod()
  PlatformTransactionManager transactionManager(ConnectionFactory connections) =>
      DataSourceTransactionManager(connections);
}
```

`DataSourceTransactionManager` supports transaction-aware connections through `ConnectionFactory` (including `DefaultConnectionPool`) and releases connections after commit or rollback. Any uncommitted transaction is rolled back when a leased connection returns to the pool.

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
