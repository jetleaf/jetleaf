---
title: Multi-tenancy
description: "Carry a tenant in a zone, resolve it from a request, and scope document and SQL operations to it."
---

# Multi-tenancy

Tenant support is a zone value plus a client decorator. `TenantContext` holds
the current tenant, `TenantResolver` decides it from a request, and
`TenantAwareDatabaseClient` scopes operations to it. Nothing in the layer
creates separate databases or schemas for you; it adds a tenant predicate to the
operations that pass through the decorated client.

## The pieces

| Type | Library | Role |
| --- | --- | --- |
| `TenantContext` | `tenancy.dart` | Zone-scoped current tenant |
| `TenantResolver` | `tenancy.dart` | Decides a tenant from a `TenantResolutionContext` |
| `TenantResolutionContext` | `tenancy.dart` | Request headers available to a resolver |
| `FixedTenantResolver`, `HeaderTenantResolver` | `tenancy.dart` | Supplied resolvers |
| `TenantAwareDatabaseClient` | `tenancy.dart` | `DatabaseClient` decorator that scopes operations |
| `SqlTenantPredicateRenderer` | `tenancy.dart` | Hook that rewrites SQL for a tenant |
| `TenantSqlPredicate` | `tenancy.dart` | The rewritten statement and its parameters |

## The current tenant

```dart title="lib/invoice_service.dart"
import 'package:jetleaf_data/tenancy.dart';

await TenantContext.run('acme', () async {
  final invoices = await invoiceRepository.findAll();
});
```

| Member | Behavior |
| --- | --- |
| `getCurrent()` | The tenant of the current zone, or `null`. |
| `requireCurrent()` | The tenant, or `IllegalStateException` when none is bound. |
| `hasTenant()` | `true` when `getCurrent()` is non-null. |
| `run(tenantId, body)` | Runs an async body in a forked zone bound to `tenantId`. |
| `runSync(tenantId, body)` | Synchronous variant. |

The value lives in a forked `Zone` under a private symbol, so it follows
`await` boundaries and cannot be forged by name. Passing `null` to `run` binds
`null` explicitly, which hides an outer tenant for the duration of the body.

Use `requireCurrent()` in code that cannot run meaningfully without a tenant:

```dart
final tenant = TenantContext.requireCurrent();
```

## Resolving a tenant

`TenantResolver.resolve(TenantResolutionContext)` returns `FutureOr<String?>`:

```dart
abstract class TenantResolver {
  FutureOr<String?> resolve(TenantResolutionContext context);
}
```

`TenantResolutionContext` carries headers:

```dart
const context = TenantResolutionContext(headers: {'x-tenant-id': 'acme'});
context.getHeaders();          // all headers
context.getHeader('X-Tenant-Id'); // case-insensitive lookup
```

| Resolver | Behavior |
| --- | --- |
| `FixedTenantResolver('acme')` | Always returns the given tenant. Useful for tests, workers and single-tenant deployments. |
| `HeaderTenantResolver(headerName: 'X-Tenant-Id', fallbackHeader: ...)` | Reads the configured header (default `X-Tenant-Id`), falls back to the second header, and normalizes the value. |

```dart title="lib/tenant.dart"
final resolver = const HeaderTenantResolver(headerName: 'X-Tenant-Id');
final tenant = await resolver.resolve(
  TenantResolutionContext(headers: {'x-tenant-id': 'acme'}),
);
```

A resolver may return `null`, meaning "no tenant". The client then falls back
to `TenantContext`.

## Scoping the client

```dart title="lib/data_config.dart"
@Configuration()
class DataConfig {
  @Pod()
  DatabaseClient databaseClient(DatabaseClient driver) => TenantAwareDatabaseClient(
    delegate: driver,
    resolver: const HeaderTenantResolver(headerName: 'X-Tenant-Id'),
    contextProvider: () => TenantResolutionContext(
      headers: RequestContext.current.headers,
    ),
    tenantField: 'tenant_id',
    sqlPredicateRenderer: MySqlTenantRenderer(),
  );
}
```

| Constructor option | Default | Meaning |
| --- | --- | --- |
| `delegate` | required | The client every operation is forwarded to |
| `resolver` | `null` | Resolver consulted before the ambient tenant |
| `contextProvider` | `null` | Supplies the context passed to the resolver; an empty context otherwise |
| `tenantField` | `tenant_id` | Document field used for isolation |
| `sqlPredicateRenderer` | `null` | Optional SQL rewriter |

### Resolution order

1. The resolver is consulted with the context from `contextProvider`.
2. If it returns `null` (or no resolver is configured), `TenantContext.getCurrent()` is used.
3. If both are `null`, the operation runs without tenant scoping.

### What is scoped

| Operation | Behavior |
| --- | --- |
| `findDocuments` / `findDocumentsWithOptions` | Tenant field added to the filter |
| `openDocumentCursor` | Tenant field added to the filter |
| `countDocuments` | Tenant field added to the filter |
| `updateDocuments` / `deleteDocuments` | Tenant field added to the filter |
| `insertDocument` | Tenant field added to the inserted document |
| `query`, `execute`, `queryWithOptions`, `executeWithOptions`, `openCursor` | Rewritten only when a `SqlTenantPredicateRenderer` is configured |
| Transaction control, savepoints, `close`, `isValid` | Forwarded unchanged |

### Filter merging

When the filter has no tenant field, the client adds a plain entry:

```text
{'active': true}  →  {'active': true, 'tenant_id': 'acme'}
```

When the caller already targeted a tenant, the values are combined with
`$and` instead of overwriting:

```text
{'tenant_id': 'other'}  →  {'$and': [{'tenant_id': 'other'}, {'tenant_id': 'acme'}]}
```

The result matches nothing, which is the honest outcome: the caller and the
ambient tenant disagree.

## SQL scoping

A SQL statement cannot be tenant-scoped by appending a map entry. The predicate
has to be injected into the correct clause with the dialect's placeholder
syntax, and the parameter list has to be updated consistently. The decorator
deliberately does not parse SQL: without a renderer the SQL path passes
statements through **unchanged**.

Implement the hook for your dialect:

```dart title="lib/mysql_tenant_renderer.dart"
final class MySqlTenantRenderer implements SqlTenantPredicateRenderer {
  const MySqlTenantRenderer();

  @override
  TenantSqlPredicate render(String sql, List<Object?> parameters, String tenantId) {
    final marker = 'WHERE';
    final index = sql.toUpperCase().indexOf(marker);
    if (index < 0) {
      return TenantSqlPredicate(
        '$sql WHERE tenant_id = ?',
        [...parameters, tenantId],
      );
    }
    final insertAt = index + marker.length;
    return TenantSqlPredicate(
      '${sql.substring(0, insertAt)} tenant_id = ? AND ${sql.substring(insertAt)}',
      [...parameters, tenantId],
    );
  }
}
```

This sketch is intentionally naive: real renderers must understand joins,
subqueries, `UNION`, and existing `WHERE` clauses, and must place placeholders
in parameter order. Write one per dialect, or rely on row-level security in the
database.

`TenantSqlPredicate` exposes `getSql()` and `getParameters()`.

## Request flow

```dart title="lib/invoice_controller.dart"
@Controller()
class InvoiceController {
  InvoiceController(this._invoices);

  final InvoiceRepository _invoices;

  @Get('/invoices')
  Future<List<Invoice>> list(@Header('X-Tenant-Id') String tenant) {
    return TenantContext.run(tenant, () => _invoices.findAll());
  }
}
```

Binding the tenant at the edge keeps the repository code tenant-agnostic. An
interceptor or middleware can do the same for every request.

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import 'package:my_app/data_config.dart';

@Entity()
@Table(name: 'invoices')
class Invoice {
  @Id()
  @GeneratedValue()
  int? id;

  @Column(name: 'total_cents')
  int totalCents = 0;

  Invoice();
}

@Repository()
abstract class InvoiceRepository extends JetleafRepository<Invoice, int> {}

@JetleafApplicationStarter()
class TenantApplication implements CommandLineRunner {
  TenantApplication(this._invoices);

  final InvoiceRepository _invoices;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    await TenantContext.run('acme', () => _invoices.findAll());
  }
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    TenantApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

`TenantContext` is imported from `package:jetleaf_data/tenancy.dart`.

## Testing

```dart
await TenantContext.run('acme', () async {
  final client = TenantAwareDatabaseClient(delegate: InMemoryDocumentClient());
  await client.insertDocument('invoices', {'total': 10});
  final rows = await client.findDocuments('invoices', {});
  assert(rows.single['tenant_id'] == 'acme');
});
```

## Caveats

- Without a tenant the decorator does nothing. Decide whether a missing tenant
  is an error in your application and call `requireCurrent()` where it is.
- SQL scoping is opt-in through the renderer. Documents are scoped always.
- A tenant field is a filter, not a database-level security boundary. Row-level
  security, separate schemas or separate databases give stronger isolation.
- Tenant values in a zone are not validated; normalize them in the resolver.
- Inserts get the field, but pre-existing documents without it are invisible to
  scoped reads.
- The decorator forwards transaction control; it does not start a transaction
  per tenant.
- A resolver is async-capable; do not perform slow I/O on every statement
  without caching the result.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Queries return every tenant's rows | No tenant bound and no resolver | Bind `TenantContext` or configure a resolver |
| SQL is not scoped | No `SqlTenantPredicateRenderer` | Supply one for the dialect |
| `requireCurrent` throws | Called outside `TenantContext.run` | Bind the tenant earlier |
| Header is ignored | Header name differs (lookup is case-insensitive) | Match the configured name |
| Inserted document lacks the field | A different client is in use | Wrap the actual client |
| Scoped read misses old rows | Rows predate the tenant field | Backfill the field |
| `$and` filter matches nothing | Caller and ambient tenant disagree | Pass one tenant consistently |
