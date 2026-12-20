---
title: Data configuration reference
description: Every environment property the data layer reads (ddl-auto, migrations, SQL initialization) and how pods override them.
---

# Data configuration reference

The data layer reads three property families from the environment. Everything else (connection pools, transaction managers, dialects, converters) is configured by registering pods in Dart.

| Prefix | Owner |
| --- | --- |
| `jetleaf.data.ddl-auto` | Automatic schema synchronization |
| `jetleaf.data.migration.*` | Migration engine |
| `jetleaf.data.sql.init.*` | Non-versioned SQL initialization |

Binding is relaxed: `baseline-on-migrate`, `baselineOnMigrate`, and `baseline_on_migrate` all work.

## Precedence

1. A pod you register yourself (for example your own `MigrationResolver` or `PlatformTransactionManager`) wins over the default.
2. Properties tune the defaults the auto-configuration registers.
3. Hard-coded defaults apply last.

## `jetleaf.data.ddl-auto`

| Value | Behavior |
| --- | --- |
| `none` | No schema synchronization. |
| `validate` | Verifies tables, columns, and indexes; throws `MigrationException` on mismatch. |
| `update` | Creates missing tables and indexes, adds new columns. Default when a client and dialect exist. |
| `create` | Drops and recreates entity tables. Destructive. |
| `create-drop` | Like `create`, then drops tables on shutdown. Destructive. |
| `generate` | Writes a versioned migration from the entity diff and applies it through the migration engine. |

`create` and `create-drop` are downgraded to `update` during hot reload.

## `jetleaf.data.migration.*`

| Property | Type | Default | Meaning |
| --- | --- | --- | --- |
| `enabled` | bool | `true` | Run the migration subsystem. |
| `mode` | enum | `migrate` | `migrate`, `validate`, `info`, `baseline`, `repair`, `clean`, `undo`, `generate`, `none`. |
| `locations` | list | `[db/migration]` | Directories or package asset paths scanned for SQL files. |
| `table` | string | `jetleaf_schema_migrations` | History table/collection. |
| `schema` | string? | `null` | Schema for the history and lock tables. |
| `baseline-on-migrate` | bool | `false` | Baseline automatically when the history is empty and migrations exist. |
| `baseline-version` | string | `1` | Version recorded by a baseline. |
| `baseline-description` | string | `<< JetLeaf Baseline >>` | Description of the baseline row. |
| `validate-on-migrate` | bool | `true` | Validate before migrating. |
| `out-of-order` | bool | `false` | Allow migrations older than the newest applied one. |
| `target` | string? | `null` | Stop after this version. |
| `cherry-pick` | list | `[]` | Run only these versions. |
| `ignore-missing-migrations` | bool | `false` | Do not fail when an applied migration is no longer supplied. |
| `ignore-future-migrations` | bool | `true` | Do not fail when history is newer than the code. |
| `ignore-migration-patterns` | list | `[]` | Patterns such as `*:future`, `versioned:missing`, `1.*:missing`. |
| `clean-disabled` | bool | `true` | Refuse `clean` unless `false`. |
| `clean-on-validation-error` | bool | `false` | Drop history when validation fails, then continue. |
| `skip-executing-migrations` | bool | `false` | Resolve and validate without applying. |
| `validate-migration-naming` | bool | `false` | Reject migration-like files that cannot be parsed. |
| `init-sqls` | list | `[]` | Statements run once before migrations (not recorded). |
| `encoding` | string | `utf-8` | `utf-8`, `latin1`, or `ascii`. |
| `placeholder-replacement` | bool | `true` | Resolve `${...}` in scripts. |
| `placeholder-prefix` | string | `${` | Placeholder opener. |
| `placeholder-suffix` | string | `}` | Placeholder closer. |
| `placeholders` | map | `{}` | Values for placeholders. |
| `sql-migration-prefix` | string | `V` | Versioned file prefix. |
| `repeatable-migration-prefix` | string | `R` | Repeatable file prefix. |
| `undo-migration-prefix` | string | `U` | Undo file prefix. |
| `separator` | string | `__` | Version/description separator. |
| `suffixes` | list | `[.sql]` | Recognized file suffixes. |
| `group` | bool | `false` | One transaction for the whole batch where supported. |
| `mixed` | bool | `false` | Force transactions for non-transactional migrations. |
| `lock-retry-count` | int | `50` | Lock acquisition attempts. |
| `installed-by` | string? | OS user | Principal recorded in history. |
| `connect-retries` | int | `0` | Retries when leasing a pooled connection. |
| `fail-on-missing-locations` | bool | `false` | Fail if a configured location does not exist. |
| `dry-run` | bool | `false` | Render without executing or recording. |
| `dry-run-output` | string? | `null` | File receiving dry-run statements. |
| `generate-location` | string | `db/migration` | Where generated scripts and the snapshot are written. |
| `allow-destructive-changes` | bool | `false` | Allow generated drops/alters. |
| `skip-default-callbacks` | bool | `false` | Skip callbacks whose `isDefault()` is true. |

## `jetleaf.data.sql.init.*`

| Property | Type | Default | Meaning |
| --- | --- | --- | --- |
| `enabled` | bool | `true` | Enable SQL initialization. |
| `mode` | enum | `always` | `always`, `embedded`, `never`. |
| `schema-locations` | list | `[schema.sql]` | Schema scripts. |
| `data-locations` | list | `[data.sql]` | Data scripts. |
| `separator` | string | `;` | Statement separator. |
| `encoding` | string | `utf-8` | Script encoding. |
| `continue-on-error` | bool | `false` | Continue after a failed statement. |
| `platform` | string? | `null` | Prefer `<name>-<platform>.sql` when present. |
| `embedded-databases` | list | `[sqlite, h2, hsqldb, derby]` | Dialect names considered embedded for `mode: embedded`. |

SQL initialization runs **after** migrations.

## What has no properties

- **Connection pooling**: configure `PoolConfiguration` in Dart when creating the pool (`maxConnections`, `minIdle`, `connectionTimeout`, `idleTimeout`, `maxLifetime`, `leakDetectionThreshold`, `validateOnCheckout`, `validationQuery`).
- **Transactions**: choose propagation, isolation, timeout, and rollback rules per `@Transactional` annotation or per `DefaultTransactionDefinition`.
- **Dialects and converters**: register pods or use `DataConfigurer`.

## Example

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
