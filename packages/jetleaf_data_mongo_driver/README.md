# jetleaf_data_mongo_driver

MongoDB driver for Jetleaf Data: a `DatabaseClient` and connection lifecycle over `mongo_dart`, with the MongoDB dialect from `jetleaf_data_mongo`.

[![pub package](https://img.shields.io/badge/version-1.0.0-blue)](https://pub.dev/packages/jetleaf_data_mongo_driver)
[![license](https://img.shields.io/badge/license-BSD%202--Clause-blue)](#license)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue)](https://dart.dev)

---

## Overview

A driver package owns `DatabaseClient` implementations and connection lifecycle. The MongoDB dialect, criteria, update and template APIs stay in `jetleaf_data_mongo`; this package executes document operations against them:

```
jetleaf_data_mongo_driver -> jetleaf_data_mongo -> jetleaf_data -> jetleaf_core
```

## Features

- `MongoConnectionConfig`: URI, optional database and auth-source overrides, pool size and connect timeout, with `resolveUri()` and `copyWith()`.
- `MongoDatabaseClient`: a `DatabaseClient` implementing `DocumentCapableClient` (insert, update, delete, find with sort/limit/skip, count) and rejecting SQL.
- `MongoConnectionFactory`: a `ConnectionFactory` that opens a `Db` per lease.
- `MongoConnectionPoolFactory`: a `ConnectionPoolFactory` that seeds a `DefaultConnectionPool` from the configuration.
- `MongoDriverDialectContributor`: registers `MongoDialect` under `mongodb` and `mongo`, plus a URL pattern for MongoDB connection strings.
- `MongoDriverAutoConfiguration`: registers `jetleaf_data_mongo_driver` under `data_mongo_driver` with `DataPackageNames`.
- `MongoExceptionTranslator`: maps `mongo_dart` errors to the Jetleaf Data exception hierarchy.

## Installation

```yaml
dependencies:
  jetleaf_data: ^2.3.0
  jetleaf_data_mongo: ^1.0.0
  jetleaf_data_mongo_driver: ^1.0.0
```

```sh
dart pub get
```

## Quick start

```dart
import 'package:jetleaf_data_mongo_driver/mongo.dart';

Future<void> demo() async {
  final factory = MongoConnectionFactory(
    MongoConnectionConfig(
      uri: 'mongodb://localhost:27017',
      databaseName: 'shop',
    ),
  );

  final connection = await factory.getConnection();
  try {
    final saved = await connection.insertDocument('users', {'name': 'Ada'});
    final matches = await connection.findDocuments(
      'users',
      {'name': 'Ada'},
      sort: {'name': 1},
      limit: 10,
    );
    print([saved, matches]);
  } finally {
    await connection.close();
    await factory.close();
  }
}
```

## Core concepts

### Connection configuration

`MongoConnectionConfig` holds the base URI, an optional database override, an optional authentication source, `poolSize` (default `10`) and `connectTimeout` (default 30 seconds). The constructor rejects an empty URI, a URI without the `mongodb://` or `mongodb+srv://` scheme, a database name containing `/`, a non-positive pool size and a non-positive timeout.

`resolveUri()` edits the connection string as text instead of parsing it with `Uri.parse`, because MongoDB replica-set URIs list several comma-separated hosts that Dart's URI parser rejects. When `databaseName` is set it replaces the URI path; when `authSource` is set it replaces or adds the `authSource` query parameter and preserves every other parameter.

The configuration binds to the `jetleaf.data.mongo` prefix, so fields are `jetleaf.data.mongo.uri`, `jetleaf.data.mongo.database-name`, `jetleaf.data.mongo.pool-size`, `jetleaf.data.mongo.connect-timeout` and `jetleaf.data.mongo.auth-source`.

### Connection factory and pooling

`MongoConnectionFactory.getConnection()` creates a fresh `Db` from `resolveUri()`, opens it and wraps it in a `MongoDatabaseClient`. The returned `PooledConnection` closes that database when its lease closes, so a bare factory never leaks sockets. `getMaxConnections()` reports the configured pool size, but the bare factory does not queue callers.

`MongoConnectionPoolFactory.create(clientFactory: ...)` builds a `DefaultConnectionPool`. Without an explicit `PoolConfiguration`, it uses the configuration's pool size as `maxConnections` and its connect timeout as `connectionTimeout`. The pool, not the factory, owns reuse.

### Dialect pairing

`MongoDriverDialectContributor` registers `MongoDialect` under `mongodb` and the `mongo` alias, and matches any URL containing `mongo`. The dialect itself lives in `jetleaf_data_mongo`.

### Transactions

`mongo_dart` exposes no MongoDB client sessions, and MongoDB transactions are scoped to a session. `MongoDatabaseClient` reports `hasTransactionSupport()` as `false`, and `beginTransaction`, `commitTransaction`, `rollbackTransaction` and `setReadOnly` throw `UnsupportedOperationException` with that reason. Isolation levels and savepoints are unsupported too. Nothing is silently no-op'd.

## Examples

### Direct client over an open database

```dart
import 'package:jetleaf_data_mongo_driver/mongo.dart';
import 'package:mongo_dart/mongo_dart.dart';

Future<void> direct(MongoConnectionConfig config) async {
  final database = await Db.create(config.resolveUri());
  await database.open();
  final client = MongoDatabaseClient(database);

  try {
    final saved = await client.insertDocument('users', {'name': 'Ada'});
    final id = saved['_id'];
    await client.updateDocuments('users', {'_id': id}, {r'$set': {'role': 'engineer'}});
    final count = await client.countDocuments('users', {'_id': id});
    await client.deleteDocuments('users', {'_id': id});
    print(count);
  } finally {
    await client.close();
  }
}
```

Filters, update documents, sort order, limit and skip are passed through unchanged, so the full MongoDB query language is available.

### Pooled access

```dart
import 'package:jetleaf_data_mongo_driver/mongo.dart';
import 'package:mongo_dart/mongo_dart.dart';

Future<void> pooled(MongoConnectionConfig config) async {
  final pool = MongoConnectionPoolFactory(config: config).create(
    clientFactory: () async {
      final database = await Db.create(config.resolveUri());
      await database.open();
      return MongoDatabaseClient(database);
    },
  );

  final connection = await pool.getConnection();
  try {
    await connection.insertDocument('users', {'name': 'Ada'});
  } finally {
    await connection.close();
    await pool.close();
  }
}
```

### Configuration overrides

```dart
final config = MongoConnectionConfig(
  uri: 'mongodb://h1:27017,h2:27017/db?retryWrites=true',
  databaseName: 'shop',
  authSource: 'admin',
  poolSize: 20,
  connectTimeout: const Duration(seconds: 10),
);

print(config.resolveUri());
// mongodb://h1:27017,h2:27017/shop?retryWrites=true&authSource=admin
```

## Caveats and limitations

- **No transactions.** `mongo_dart` does not expose client sessions, so transaction control throws. Do atomic multi-document work at the application level or use a driver that exposes sessions.
- **No SQL.** `query` and `execute` throw `UnsupportedOperationException`; the client is document-only.
- **The timeout does not bound socket opening.** `connectTimeout` is forwarded to the pool as its checkout timeout; the driver does not enforce it while opening a connection.
- **`copyWith` cannot clear optional fields.** A `null` argument means "keep the current value", so `databaseName` and `authSource` can only be removed by constructing a new configuration.
- **The bare factory does not track leases.** Closing `MongoConnectionFactory` marks it closed but does not close connections it already handed out; each lease must be closed by its caller.
- **The client owns its `Db`.** `MongoDatabaseClient.close()` closes the database handle, so do not reuse it afterwards.
- **Credentials live in the URI.** MongoDB user and password are part of the connection string; keep it out of logs and source control.

## Testing

The unit tests need no MongoDB server: they cover configuration, dialect contribution, package registration and document-operation forwarding over a fake collection.

```sh
dart test
```

## Resources

| Resource | Link |
| --- | --- |
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| Data docs | [jetleaf.hapnium.com/docs/data](https://jetleaf.hapnium.com/docs/data) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |
| Project builder | [create.jetleaf.hapnium.com](https://create.jetleaf.hapnium.com) |

## License

BSD 2-Clause License. See [LICENSE](LICENSE).
