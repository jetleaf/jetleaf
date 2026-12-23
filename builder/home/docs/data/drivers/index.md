---
title: Drivers
description: Choose the data package, dialect and driver for your database, and see how configuration and pooling fit together.
---

# Drivers

Jetleaf Data reaches a database through three separate pieces: a data package that defines the programming model, a dialect that renders statements for one engine, and a driver that opens connections and executes them. This page explains how the pieces differ, which package you need for each backend, and where configuration and pooling belong.

## Data package, dialect, driver

A **data package** is a Dart package that carries a layer of the persistence model. `jetleaf_data` holds the engine-neutral contracts: entities, repositories, query derivation, paging, transactions, migrations, and the interfaces for dialects, clients and pools. `jetleaf_data_sql` and `jetleaf_data_mongo` add the relational and document layers on top of it.

A **dialect** is a class inside a data package that knows one engine's syntax. It renders a query model into SQL or a document filter, builds DDL, and maps Dart types to column or field types. `PostgreSqlDialect`, `MySqlDialect`, `SqliteDialect` and `MongoDialect` are the built-in dialects. You register the matching dialect as a pod; without one, repositories silently fall back to SQLite.

A **driver** is the adapter that talks to the database. It implements `DatabaseClient`, or supplies a connection pool, over a specific Dart client library. The driver decides transport and connection lifetime, while the dialect decides syntax.

The split is what lets the same repository code run on SQLite in a test and PostgreSQL in production: only the dialect and the driver change.

## Package matrix

| Package | Layer | What it provides |
| --- | --- | --- |
| `jetleaf_data` | Core | Engine-neutral contracts: entity mapping, repositories, query derivation, paging, transactions, migrations, and the `DatabaseDialect`, `DatabaseClient`, `ConnectionPool` and `DatabaseTemplate` interfaces. |
| `jetleaf_data_sql` | SQL data package | SQL dialect contracts and `AbstractSqlDialect`, the PostgreSQL, MySQL and SQLite dialects, SQL type mapping, and SQL migrations. |
| `jetleaf_data_mongo` | Document data package | `MongoDialect`, Mongo criteria, updates, aggregation, index specifications, the document template, and document migrations. |
| `jetleaf_data_postgres_driver` | Driver | `DatabaseClient` and connection pooling over the `postgres` package. |
| `jetleaf_data_mysql_driver` | Driver | `DatabaseClient` and connection pooling over the `mysql1` package. |
| `jetleaf_data_sqlite_driver` | Driver | `DatabaseClient` and connection pooling over the `sqlite3` package. |
| `jetleaf_data_mongo_driver` | Driver | `DatabaseClient` and connection pooling over the `mongo_dart` package. |
| `jetleaf_data_firebase` | Firebase support | Firestore document adapter and Realtime Database client. |
| `jetleaf_data_firebase_driver` | Driver | Firestore Admin SDK and REST transport for Firebase. |
| `jetleaf_data_supabase` | Supabase support | Direct Postgres access and a PostgREST HTTP adapter. |

## Choosing a driver

Start from the database you deploy, then add the data package and driver that serve it.

| Backend | Data package | Driver |
| --- | --- | --- |
| PostgreSQL | `jetleaf_data_sql` | `jetleaf_data_postgres_driver` |
| MySQL or MariaDB | `jetleaf_data_sql` | `jetleaf_data_mysql_driver` |
| SQLite | `jetleaf_data_sql` | `jetleaf_data_sqlite_driver` |
| MongoDB | `jetleaf_data_mongo` | `jetleaf_data_mongo_driver` |
| Firebase | `jetleaf_data_firebase` | `jetleaf_data_firebase_driver` |
| Supabase | `jetleaf_data_supabase` | The Postgres or PostgREST adapter in the same package |

Use `jetleaf_data_sql` for any relational engine, even one without a dedicated driver, because it also carries the dialect contracts you extend for a custom engine. Use `jetleaf_data_mongo` for document stores that speak the Mongo model. Firebase and Supabase are their own integration packages because they add transport and authentication shapes beyond a raw database client.

## Configuration and pooling

Environment properties cover only the framework-facing settings: `jetleaf.data.ddl-auto`, `jetleaf.data.migration.*` and `jetleaf.data.sql.init.*`. They are listed in [Data configuration](../configuration.md).

Everything else is wired by registering pods:

- the `DatabaseDialect` that matches your driver;
- the `DatabaseClient` or `ConnectionPool` from the driver package;
- a `PlatformTransactionManager` when you use `@Transactional`;
- any `TypeConverter` for your own value types.

Registering the dialect is not optional. When no `DatabaseDialect` pod exists, the repository factory falls back to `SqliteDialect` and schema synchronization is skipped, so a PostgreSQL application can quietly behave like SQLite.

Pooling is configured in Dart through `PoolConfiguration`, not through properties. Set `maxConnections`, `minIdle`, `connectionTimeout`, `idleTimeout`, `maxLifetime`, `leakDetectionThreshold`, `validateOnCheckout` and `validationQuery` when you create the pool. Size the pool against the database's connection limit, and remember that `requiresNew` and `nested` transactions need a second connection. The full contract is in [Dialects, clients, and pooling](../dialects.md).

## Driver pages

- [SQL data package](./jetleaf_data_sql.md): the relational layer and its dialects.
- [Mongo data package](./jetleaf_data_mongo.md): the document layer.
- [Firebase](./firebase.md): Firestore and Realtime Database support.
- [Firebase driver](./firebase_driver.md): the Firebase transport.
- [MongoDB driver](./mongo_driver.md): the `mongo_dart` adapter.
- [MySQL driver](./mysql_driver.md): the `mysql1` adapter.
- [PostgreSQL driver](./postgres_driver.md): the `postgres` adapter.
- [SQLite driver](./sqlite_driver.md): the `sqlite3` adapter.
- [Supabase](./supabase.md): direct Postgres and PostgREST access.

For the surrounding model, read [Data overview](../overview.md), [Dialects](../dialects.md) and [MongoDB](../mongodb.md).
