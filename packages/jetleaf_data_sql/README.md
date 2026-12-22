# 🗃 Jetleaf Data SQL — Dialects, DDL/DML Rendering & SQL Migrations

[![pub package](https://img.shields.io/badge/version-1.0.0-blue)](https://pub.dev/packages/jetleaf_data_sql)
[![License: Jetleaf](https://img.shields.io/badge/license-Jetleaf-green)](#license)
[![Dart SDK](https://img.shields.io/badge/sdk-%3E%3D3.9.0-blue)](https://dart.dev)

The relational SQL layer of Jetleaf Data: SQL dialect contracts, statement
rendering, DDL/DML generation, type mapping for PostgreSQL, MySQL/MariaDB and
SQLite, and the SQL half of the migration subsystem.

## 📋 Overview

`jetleaf_data_sql` builds on the engine-agnostic contracts in
[`jetleaf_data`](https://pub.dev/packages/jetleaf_data):

- **SQL dialect contracts** — `SqlDialect`, `SqlTypeMapper`, `SqlParameterStyle`
  (owned by `jetleaf_data`, re-exported here)
- **Statement rendering** — `SqlQueryRendering` for criteria, predicates,
  joins, ordering, paging and locking
- **DDL/DML support** — `CREATE TABLE`, indexes, drops, inserts, updates and deletes
- **Engine dialects** — PostgreSQL, MySQL/MariaDB and SQLite
- **SQL migrations** — schema snapshots, diffing, DDL script generation,
  schema synchronization, SQL script initialization and a SQL-backed
  migration history repository, wired into the core engine through
  `SqlMigrationPlatform`

Core contracts such as `DatabaseDialect`, `SqlDialect`, entity metadata,
repositories, paging, transactions and the migration engine interfaces stay in
`jetleaf_data`. This package depends on them, never the other way around. The dependency direction is
`jetleaf_data_sql → jetleaf_data → jetleaf_core`.

## 🚀 Quick Start

```yaml
dependencies:
  jetleaf_data: ^2.1.0
  jetleaf_data_sql: ^1.0.0
```

### Dialect-specific imports

```dart
import 'package:jetleaf_data_sql/postgres.dart'; // PostgreSQL / CockroachDB
import 'package:jetleaf_data_sql/mysql.dart';    // MySQL / MariaDB
import 'package:jetleaf_data_sql/sqlite.dart';   // SQLite
import 'package:jetleaf_data_sql/sql.dart';      // SQL contracts only
import 'package:jetleaf_data_sql/migration.dart';// SQL migration machinery
```

### Render a query

```dart
import 'package:jetleaf_data/query.dart';
import 'package:jetleaf_data_sql/postgres.dart';

const dialect = PostgreSqlDialect();

final rendered = dialect.renderQuery(
  QueryCriteria.select(
    metadata: userMetadata,
    predicate: PartCriterion(Part(property: 'email', operator_: PartOperator.equals)),
    values: ['ada@example.com'],
  ),
);

print(rendered.getSql());        // SELECT ... WHERE "email_address" = $1
print(rendered.getParameters()); // [ada@example.com]
```

### Generate DDL

```dart
final create = dialect.buildCreateTableQuery(userMetadata);
final index = dialect.buildCreateIndexQuery(
  userMetadata,
  const EntityIndex(name: 'idx_users_email', columnList: 'email_address'),
);
```

### SQL migrations

```dart
import 'package:jetleaf_data_sql/migration.dart';

final snapshot = SchemaSnapshot.fromEntities([userMetadata]);
final diff = const DefaultSchemaDiffer().diff(baseline, snapshot);
final script = const DefaultMigrationScriptWriter().write(dialect, diff);
```

## 🧱 Package layout

| Library | Contents |
| --- | --- |
| `sql.dart` | SQL dialect contracts and rendering support |
| `postgres.dart` | `PostgreSqlDialect`, `PostgresTypeMapper`, contributor |
| `mysql.dart` | `MySqlDialect`, `MySqlTypeMapper`, contributor |
| `sqlite.dart` | `SqliteDialect`, `SqliteTypeMapper`, contributor |
| `migration.dart` | SQL migration, schema and synchronization machinery |
| `jetleaf_data_sql.dart` | Everything above |

## 🧪 Tests

```bash
dart test
```

## 📄 License

Jetleaf License. See `LICENSE`.
