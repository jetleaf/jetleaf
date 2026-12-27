---
title: Data configuration reference
description: "Every environment property the data layer reads (ddl-auto, migrations, SQL initialization) and how pods override them."
---

# Data configuration reference

The data layer reads three property families from the environment. Everything
else (connection pools, transaction managers, dialects, converters, caches,
tenant resolvers) is configured by registering pods in Dart.

| Prefix | Owner | Read by |
| --- | --- | --- |
| `jetleaf.data.ddl-auto` | Automatic schema synchronization | `SchemaSynchronizationParticipant`, `MigrationProperties` |
| `jetleaf.data.migration.*` | Migration engine | `MigrationProperties` |
| `jetleaf.data.sql.init.*` | Non-versioned SQL initialization | `SqlInitProperties` |

Binding is relaxed: `baseline-on-migrate`, `baselineOnMigrate` and
`baseline_on_migrate` all work. Values are read through the application
environment, so a file value, a command-line argument and a profile-specific
value use the same keys.

Each family is also documented with its behavior:

| Family | Detail page |
| --- | --- |
| `ddl-auto` | [Schema management](./schema-management.md) |
| `migration.*` | [Migrations](./migrations.md) |
| `sql.init.*` | [Migrations](./migrations.md#sql-initialization) |

## Precedence

1. A pod you register yourself (for example your own `MigrationResolver` or
   `PlatformTransactionManager`) wins over the default.
2. Properties tune the defaults that auto-configuration registers.
3. Hard-coded defaults apply last.

Command-line arguments override file-based properties, which is useful for a
one-off run:

```bash
dart run bin/main.dart --jetleaf.data.ddl-auto=validate
```

## `jetleaf.data.ddl-auto`

| Value | Behavior |
| --- | --- |
| `none` | No schema synchronization. |
| `validate` | Verifies tables and columns exist; throws `MigrationException` on mismatch. Executes no DDL. |
| `update` | Creates missing tables, indexes and columns; alters type or nullability where the dialect supports it. Default when unset. |
| `update-drop` | Like `update`, and drops unmapped indexes, columns and tables. Destructive. |
| `create` | Drops and recreates entity tables. Destructive. |
| `create-drop` | Like `create`, then drops tables on shutdown. Destructive. |
| `generate` | Writes a versioned migration from the entity diff and applies it through the migration engine. |

`create`, `create-drop` and `update-drop` are downgraded to `update` during hot
reload. An unsupported value throws `MigrationException` listing the accepted
values.

## `jetleaf.data.migration.*`

All keys live under `jetleaf.data.migration`. The `MigrationProperties` class holds them as public mutable fields.

| Property | Type | Default | Meaning |
| --- | --- | --- | --- |
| `enabled` | bool | `true` | Run the migration subsystem |
| `mode` | enum | `migrate` | `migrate`, `validate`, `info`, `baseline`, `repair`, `clean`, `undo`, `generate`, `none` |
| `locations` | list | `[db/migration]` | Directories or package asset paths scanned for SQL files |
| `table` | string | `jetleaf_schema_migrations` | History table/collection |
| `schema` | string? | `null` | Schema for the history and lock tables |
| `baseline-on-migrate` | bool | `false` | Baseline automatically when the history is empty and migrations exist |
| `baseline-version` | string | `1` | Version recorded by a baseline |
| `baseline-description` | string | `<< Jetleaf Baseline >>` | Description of the baseline row |
| `validate-on-migrate` | bool | `true` | Validate before migrating |
| `out-of-order` | bool | `false` | Allow migrations older than the newest applied one |
| `target` | string? | `null` | Stop after this version |
| `cherry-pick` | list | `[]` | Run only these versions |
| `ignore-missing-migrations` | bool | `false` | Do not fail when an applied migration is no longer supplied |
| `ignore-future-migrations` | bool | `true` | Do not fail when history is newer than the code |
| `ignore-migration-patterns` | list | `[]` | Patterns such as `*:future`, `versioned:missing`, `1.*:missing` |
| `clean-disabled` | bool | `true` | Refuse `clean` unless `false` |
| `clean-on-validation-error` | bool | `false` | Drop history when validation fails, then continue |
| `skip-executing-migrations` | bool | `false` | Resolve and validate without applying |
| `validate-migration-naming` | bool | `false` | Reject migration-like files that cannot be parsed |
| `init-sqls` | list | `[]` | Statements run once before migrations (not recorded) |
| `encoding` | string | `utf-8` | `utf-8`, `latin1` or `ascii` for SQL files |
| `placeholder-replacement` | bool | `true` | Resolve `${...}` in scripts |
| `placeholder-prefix` | string | `${` | Placeholder opener |
| `placeholder-suffix` | string | `}` | Placeholder closer |
| `placeholders` | map | `{}` | Values for placeholders |
| `sql-migration-prefix` | string | `V` | Versioned file prefix |
| `repeatable-sql-migration-prefix` | string | `R` | Repeatable file prefix |
| `undo-migration-prefix` | string | `U` | Undo file prefix |
| `separator` | string | `__` | Version/description separator |
| `suffixes` | list | `[.sql]` | Recognized file suffixes |
| `group` | bool | `false` | One transaction for the whole batch where supported |
| `mixed` | bool | `false` | Force transactions for non-transactional migrations |
| `lock-retry-count` | int | `50` | Lock acquisition attempts |
| `installed-by` | string? | OS user | Principal recorded in history |
| `connect-retries` | int | `0` | Retries when leasing a pooled connection |
| `fail-on-missing-locations` | bool | `false` | Fail if a configured location does not exist |
| `dry-run` | bool | `false` | Render without executing or recording |
| `dry-run-output` | string? | `null` | File receiving dry-run statements |
| `generate-location` | string | `db/migration` | Where generated scripts and the snapshot are written |
| `allow-destructive-changes` | bool | `false` | Allow generated drops and alters |
| `skip-default-callbacks` | bool | `false` | Skip callbacks whose `isDefault()` is true |

The exact property names are the kebab-case forms of the fields, so
`repeatableSqlMigrationPrefix` binds as `repeatable-sql-migration-prefix`.

## `jetleaf.data.sql.init.*`

| Property | Type | Default | Meaning |
| --- | --- | --- | --- |
| `enabled` | bool | `true` | Enable SQL initialization |
| `mode` | enum | `always` | `always`, `embedded` or `never` |
| `schema-locations` | list | `[schema.sql]` | Schema scripts |
| `data-locations` | list | `[data.sql]` | Data scripts |
| `separator` | string | `;` | Statement separator |
| `encoding` | string | `utf-8` | Script encoding |
| `continue-on-error` | bool | `false` | Continue after a failed statement |
| `platform` | string? | `null` | Prefer `<name>-<platform>.sql` when present |
| `embedded-databases` | list | `[sqlite, h2, hsqldb, derby]` | Dialect names treated as embedded for `mode: embedded` |

`mode: embedded` runs only when the active dialect name is in
`embedded-databases` (exact lowercase match). `enabled: false` vetoes every mode.

SQL initialization runs **after** migrations.

## What has no properties

- **Connection pooling**: configure `PoolConfiguration` in Dart when creating
  the pool (`maxConnections`, `minIdle`, `connectionTimeout`, `idleTimeout`,
  `maxLifetime`, `leakDetectionThreshold`, `validateOnCheckout`,
  `validationQuery`).
- **Transactions**: choose propagation, isolation, timeout and rollback rules
  per `@Transactional` annotation or per `DefaultTransactionDefinition`.
- **Caching**: construct `DefaultRepositoryCache` / `DefaultRepositoryCacheManager`
  with their bounds and eviction policy.
- **Tenancy**: supply a `TenantResolver` and, for SQL, a
  `SqlTenantPredicateRenderer`.
- **Dialects and converters**: register pods or use `DataConfigurer`.
- **MongoDB**: no property family; register the dialect and client as pods.

## Reading properties in an application

```dart title="lib/data_settings.dart"
import 'package:jetleaf/jetleaf.dart';

@Configuration()
class DataSettings {
  @Value('#{jetleaf.data.ddl-auto:update}')
  late String ddlAuto;
}
```

Application code normally does not read these values: the auto-configuration
already does. Read them only when you build a collaborator yourself, as in the
direct `AutoSchemaSynchronizer` example on [Schema management](./schema-management.md).

## A complete example

The short snippets above show one API at a time; this section wires them into a Jetleaf application.

```yaml title="resources/application.yaml"
jetleaf:
  data:
    ddl-auto: none
    migration:
      enabled: true
      mode: migrate
      locations:
        - db/migration
        - resources/db/migration
      baseline-on-migrate: true
      baseline-version: "1"
      validate-on-migrate: true
      placeholders:
        app_schema: billing
    sql:
      init:
        mode: embedded
        data-locations: [db/init/data.sql]
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/data_config.dart';

@JetleafApplicationStarter()
class ConfiguredApplication implements CommandLineRunner {
  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    // Migrations run before ddl-auto during context startup.
  }
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    ConfiguredApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

## Interactions

| Property | Interacts with |
| --- | --- |
| `ddl-auto` | Migrations (migrations run first), hot reload, document dialects |
| `migration.mode` | `ddl-auto: generate` can switch the initializer to generation |
| `migration.locations` | File-based migration discovery and the snapshot location |
| `sql.init.*` | Runs after migrations; independent of the history table |

## Caveats

- An unknown `ddl-auto` value is a startup error, not a fallback.
- A profile can override a value without the base file changing.
- The migration properties are mutable fields on `MigrationProperties`; a pod
  that configures them wins over the environment defaults.
- `ignore-future-migrations` defaults to `true`, so an older application against a newer database does not fail by default.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| A property has no effect | It is spelled for the wrong family, or a pod overrides it | Check the prefix and any registered pod |
| `Unsupported jetleaf.data.ddl-auto value` | A typo | Use an accepted value |
| Migrations do not run | `enabled: false`, `mode: none`, or no locations found | Check the three |
| SQL init does not run | `mode: embedded` with a non-embedded dialect, or `enabled: false` | Use `always` or add the dialect |
| Snake case key is ignored | Relaxed binding expects the kebab form of the field | Use `repeatable-sql-migration-prefix`, not an arbitrary alias |
