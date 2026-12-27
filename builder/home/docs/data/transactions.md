---
title: Transactions
description: "Declare boundaries with @Transactional, choose propagation and isolation, and manage transactions programmatically."
---

# Transactions

A transaction is a unit of work that either fully happens or does not happen at all. If you transfer money between two accounts and the second write fails, the first write must be undone; otherwise the books no longer balance.

Jetleaf gives you two ways to express that:

- **Declarative**: annotate a method with `@Transactional()` and let the AOP container open, commit, or roll back the boundary for you.
- **Programmatic**: ask a `PlatformTransactionManager` for a `TransactionStatus`, or run a callback with `TransactionTemplate`.

Both go through the same engine, so propagation, savepoints, timeouts, and rollback rules behave identically.

## The mental model

Think of a transaction as a **sticky note attached to the current asynchronous execution**.

- When a transactional method starts and no note exists, Jetleaf takes a database connection, starts a transaction, writes a note, and sticks it to the current `Zone`.
- Any repository call made from that code, including after an `await`, reads the same note and reuses the same connection.
- A nested transactional call either **joins** the existing note (shares the transaction), **shadows** it with a new note (`requiresNew`, `notSupported`), or **creates a savepoint** inside it (`nested`).
- When the outermost method finishes, the note is removed and the connection is committed or rolled back and returned to the pool.

This is why transactions survive `await` boundaries and why calling a transactional method with `this.method()` bypasses them: the proxy never runs, so no note is created.

## The lifecycle

1. The generated proxy sees `@Transactional` and asks the bound `PlatformTransactionManager` for a `TransactionStatus`.
2. The manager applies the propagation rule, possibly starting a physical transaction and leasing a connection.
3. The interceptor runs the method inside a child `Zone` bound to the transaction context.
4. On normal return it calls `commit(status)`.
5. On a throwable that matches `rollbackFor` (and not `noRollbackFor`) it calls `rollback(status)`.
6. The manager triggers completion callbacks, commits or rolls back the connection, and releases it only if this participant started the physical transaction.

A **joined** participant leaves the connection with its outer owner: its `commit` is a no-op, and its `rollback` marks the shared transaction rollback-only.

## `@Transactional`

Annotate a method, or a whole class:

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

| Option | Default | Meaning |
| --- | --- | --- |
| `propagation` | `Propagation.required` | How an existing transaction is handled. |
| `isolation` | `Isolation.defaultIsolation` | Requested isolation level. The database default is used unless you set one, and unsupported levels fail loudly. |
| `timeoutSeconds` | `30` | Maximum duration. `0` disables the timeout. Enforced at commit time. |
| `readOnly` | `false` | Read-only hint applied when a new transaction starts. It is a hint, not a write blocker. |
| `rollbackFor` | `[ClassType<Exception>(), ClassType<Error>()]` | Throwable types that roll back. |
| `noRollbackFor` | `[]` | Throwable types that commit instead; checked before `rollbackFor`. |

`@Transactional` only works through proxies. The class must be a pod, and AOT applications must be rebuilt after changing the annotation.

## Propagation

Propagation answers one question: *a transaction is (or is not) already running, what should this call do?*

| Propagation | Existing transaction | No transaction |
| --- | --- | --- |
| `required` | Join it. | Start one. |
| `requiresNew` | Suspend it and start an independent one. | Start one. |
| `mandatory` | Join it. | Throw `MandatoryTransactionException`. |
| `supports` | Join it. | Run without a transaction. |
| `notSupported` | Suspend it. | Run without a transaction. |
| `never` | Throw `TransactionSystemException`. | Run without a transaction. |
| `nested` | Create a savepoint inside it. | Start one. |

"Suspension" is implemented by shadowing the outer context in a child `Zone`. The outer physical transaction stays open and keeps its connection while the inner call runs. An independent `requiresNew` transaction therefore needs a **second** connection, and the manager fails fast with a clear `TransactionSystemException` when the pool's maximum is one instead of deadlocking.

### Examples

```dart title="lib/audit_service.dart"
@Transactional(propagation: Propagation.requiresNew)
Future<void> writeAudit(AuditEntry entry) async {
  // Commits even if the caller's transaction later rolls back.
  await _audits.save(entry);
}
```

```dart title="lib/report_service.dart"
@Transactional(propagation: Propagation.supports, readOnly: true)
Future<Report> buildReport(ReportRequest request) async {
  // Joins a caller's transaction, or runs without one.
  // Never forces a transaction just to read.
}
```

## Isolation

Isolation decides how much a transaction can see of other concurrent transactions.

| Value | Prevents |
| --- | --- |
| `defaultIsolation` | Nothing by itself; the database's default applies. |
| `readUncommitted` | Nothing; allows dirty, non-repeatable and phantom reads. |
| `readCommitted` | Dirty reads. |
| `repeatableRead` | Dirty and non-repeatable reads. |
| `serializable` | Dirty, non-repeatable and phantom reads. |

The manager applies the level through `DatabaseClient.setIsolationLevel` when the request is not `defaultIsolation`. If the driver reports `supportsIsolationLevels() == false`, the transaction is rolled back and a `TransactionSystemException` explains why. A level is never silently ignored.

Joining an existing transaction with a different explicit isolation level (or with `readOnly: true` against a read-write transaction) is rejected with `IllegalStateException`, because the outer transaction already chose its semantics.

## Timeouts

`timeoutSeconds` is a real deadline measured from the start of the physical transaction. When it elapses:

- `commit` rolls the transaction back and throws `TransactionTimedOutException`.
- A timeout of `0` disables the check.

The timeout does not interrupt a running statement; it guarantees that an overlong transaction is not committed.

## Read-only transactions

`readOnly: true` is applied to the connection when a new transaction starts. It is useful for multi-query reads and can let a database optimize. It is **not** a guarantee that writes fail. Keep writes out of read-only methods.

## Rollback rules

By default, `Exception` and `Error` roll back. Use `rollbackFor` and `noRollbackFor` when a specific failure should not undo successful writes, or a custom error must force a rollback.

```dart title="lib/report_service.dart"
@Transactional(
  rollbackFor: [ClassType<DomainException>()],
  noRollbackFor: [ClassType<DuplicateNotificationException>()],
  timeoutSeconds: 10,
  readOnly: true,
)
Future<Report> buildReport(ReportRequest request) async {
  // ...
}
```

An exception caught *inside* the method does not trigger a rollback. Rethrow it, or call `status.setRollbackOnly()`.

## Global rollback: `UnexpectedRollbackException`

Inner participants share the outer transaction. If an inner `required` call fails, it marks the shared transaction rollback-only. The outer caller may have swallowed the error and continued, but the transaction can no longer commit.

Jetleaf refuses to pretend: the outer `commit` rolls back and throws `UnexpectedRollbackException`. If you see it, an inner transactional call failed and its error was swallowed. Do not catch and ignore exceptions from transactional calls without a plan.

## The manager hierarchy

```text
PlatformTransactionManager                 (contract)
  └─ AbstractPlatformTransactionManager     (propagation, suspension, completion,
                                            timeout, global rollback, synchronization)
       └─ DataSourceTransactionManager      (pooled connection resource only)
```

`AbstractPlatformTransactionManager` is a template: it owns the algorithm and delegates resource work to hooks you can override in a custom manager:

| Hook | Responsibility |
| --- | --- |
| `doGetTransaction()` | Return the ambient `TransactionContext`, if any. |
| `doBegin(context, definition)` | Start the physical transaction and attach a resource. |
| `doCommit(context)` / `doRollback(context)` | Finish the physical transaction. |
| `doSetRollbackOnly(context)` | Mark the shared transaction rollback-only. |
| `doClose(context)` | Release the resource. |
| `doSuspend(context)` / `doResume(context)` | Optional resource-level suspension. |
| `getMaxConnections()` | Capacity hint used to fail fast for `requiresNew`. |

A custom manager for another resource implements those hooks; propagation, savepoints, synchronization and timeout handling come for free.

## Programmatic transactions

### `TransactionTemplate` (recommended)

```dart title="lib/import_service.dart"
@Service()
class ImportService {
  final TransactionTemplate _template;
  final ImportBatchRepository _batches;

  ImportService(PlatformTransactionManager tx, this._batches)
    : _template = TransactionTemplate(
        tx,
        definition: const DefaultTransactionDefinition(
          propagation: Propagation.requiresNew,
          timeoutSeconds: 120,
        ),
      );

  Future<void> importBatch(List<Record> records) async {
    await _template.execute((status) async {
      for (final record in records) {
        await _batches.insert(record);
      }
    });
  }
}
```

`execute` commits on a normal return and rolls back when the callback throws, then rethrows. The callback runs inside the transaction's zone, so synchronization callbacks and repository calls behave exactly as under `@Transactional`.

### Manual manager

```dart title="lib/import_service.dart"
final definition = const DefaultTransactionDefinition(
  propagation: Propagation.requiresNew,
  isolation: Isolation.serializable,
  timeoutSeconds: 120,
);

final status = await transactionManager.getTransaction(definition);
try {
  await doWork();
  await transactionManager.commit(status);
} catch (_) {
  await transactionManager.rollback(status);
  rethrow;
}
```

`TransactionStatus` exposes:

| Member | Meaning |
| --- | --- |
| `getDefinition()` | The definition governing this participant. |
| `isNewTransaction()` | This participant started the physical transaction. |
| `isNestedTransaction()` / `hasSavepoint()` / `getSavepointName()` | Savepoint details for `nested`. |
| `isRollbackOnly()` / `setRollbackOnly()` | Shared rollback mark. |
| `isCompleted()` / `markCompleted()` | Completion state; a status cannot complete twice. |
| `isReadOnly()` | The definition's read-only flag. |
| `getSuspendedResources()` | Outer resources suspended by `requiresNew`/`notSupported`. |
| `getContext()` | The shared `TransactionContext`, or `null` when unbound. |

## Completion callbacks

Register work that must run around commit or rollback:

```dart title="lib/audit_service.dart"
final class AuditSynchronization extends AbstractTransactionSynchronization {
  @override
  Future<void> afterCommit() async => await audit.flush();

  @override
  Future<void> afterCompletion(TransactionOutcome outcome) async {
    log.info('transaction finished: ${outcome.name}');
  }
}

@Transactional()
Future<void> updateProfile(Profile profile) async {
  await _profiles.save(profile);

  TransactionSynchronizationManager.registerSynchronization(AuditSynchronization());
}
```

`TransactionSynchronization` has `suspend`, `resume`, `beforeCommit(readOnly)`, `beforeCompletion`, `afterCommit` and `afterCompletion(TransactionOutcome)`. `TransactionOutcome` is `committed`, `rolledBack`, or `unknown`. `afterCompletion` runs in reverse registration order. Registration is available only while a transaction context is bound to the current zone.

## Nested transactions and savepoints

`Propagation.nested` uses a database savepoint when joining an existing transaction:

```dart
@Transactional(propagation: Propagation.nested)
Future<void> importOne(Record record) async {
  await _records.insert(record); // rolled back to the savepoint if this throws
}
```

If the nested call fails, Jetleaf rolls back to its savepoint; the outer transaction can catch the error and continue. This requires `DatabaseClient.supportsSavepoints()`. Without savepoint support, the manager throws `NestedTransactionException`.

## Resolving the manager

`DataAutoConfiguration` registers a `TransactionInterceptor`, a `TransactionManagerBinder`, and, when a `ConnectionFactory` pod exists, a `PlatformTransactionManager`. At startup the binder resolves:

1. An explicit `PlatformTransactionManager` pod.
2. Otherwise a `DataSourceTransactionManager` built from the `ConnectionFactory`.
3. Otherwise the interceptor stays unbound and the first `@Transactional` call throws `TransactionSystemException`.

```dart title="lib/transaction_config.dart"
@Configuration()
class TransactionConfig {
  @Pod()
  PlatformTransactionManager transactionManager(ConnectionFactory connections) =>
      DataSourceTransactionManager(connections);
}
```

## A complete application

The short snippets above show one API at a time; this section wires them into a Jetleaf application.

The `TransferService` above is a pod; this runner starts the container and
calls it.

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/data_config.dart';
import 'package:my_app/transfer_service.dart';

@JetleafApplicationStarter()
class TransferApplication implements CommandLineRunner {
  TransferApplication(this._transfers);

  final TransferService _transfers;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    await _transfers.transfer('acct-1', 'acct-2', 500);
  }
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    TransferApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

With a `ConnectionFactory` pod, auto-configuration supplies the
`PlatformTransactionManager`; the `DataConfig` from [Data overview](./overview.md)
provides the pool. Register an explicit manager pod when you want a custom one.

## Common pitfalls

- A self-call (`this.method()`) bypasses the proxy and the transaction.
- Long HTTP calls inside a transaction hold a connection. Keep transactions to persistence work.
- `readOnly: true` is a hint, not a write blocker.
- Swallowed exceptions lead to `UnexpectedRollbackException` at the outer commit.
- `requiresNew` needs a second connection; ensure the pool can provide one.
- `nested` needs savepoint support in the driver.
- AOT applications must be rebuilt after changing `@Transactional` annotations.

## Errors

| Error | When |
| --- | --- |
| `MandatoryTransactionException` | `mandatory` without an active transaction. |
| `NestedTransactionException` | `nested` without savepoint support. |
| `UnexpectedRollbackException` | Commit attempted on a rollback-only transaction. |
| `TransactionTimedOutException` | The timeout elapsed before commit. |
| `TransactionSystemException` | No manager bound, `never` with an active transaction, isolation unsupported, or commit/rollback failure. |

For the persistence context that can share this boundary, see
[Persistence and unit of work](./persistence.md). For the exceptions, see
[Data exceptions](./errors.md).