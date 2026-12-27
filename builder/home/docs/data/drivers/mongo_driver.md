---
title: MongoDB driver
description: "Connect Jetleaf Data to MongoDB: driver configuration, pooling, repository wiring, errors and transaction limits."
---

# MongoDB driver

`jetleaf_data_mongo_driver` is the live MongoDB driver for Jetleaf Data. It
implements `DatabaseClient`, connection factories and a connection pool on top
of `mongo_dart`, and pairs with the MongoDB dialect from `jetleaf_data_mongo`.

Use this page when you want to talk to a real MongoDB server from a Jetleaf
application. It covers the driver's configuration, lifecycle, capabilities and
the limits you must design around. The first example is a complete application;
the later examples are fragments that you add to it.

## What the driver is

A *driver* package owns `DatabaseClient` implementations and connection
lifecycle. A *dialect* package owns the query language. This driver executes
document operations; `jetleaf_data_mongo` renders them.

```text
jetleaf_data_mongo_driver -> jetleaf_data_mongo -> jetleaf_data -> jetleaf_core
```

The driver depends on `mongo_dart` for the wire protocol and on
`jetleaf_data_mongo` for the MongoDB dialect. It exposes:

| Type | Role |
| --- | --- |
| `MongoConnectionConfig` | Immutable connection settings and URI resolution. |
| `MongoDatabaseClient` | A document-capable `DatabaseClient` over one open `Db`. |
| `MongoConnectionFactory` | A `ConnectionFactory` that opens a `Db` per lease. |
| `MongoConnectionPoolFactory` | A `ConnectionPoolFactory` that seeds a pool from the configuration. |
| `MongoDriverDialectContributor` | Registers `MongoDialect` as `mongodb` and `mongo`. |
| `MongoDriverAutoConfiguration` | Registers the package name with `DataPackageNames`. |

## When to use it

Use the driver when all of these hold:

- Your data lives in MongoDB, not a relational database.
- You need a real network connection, not an in-memory double.
- Your server is MongoDB 3.6 or newer. The driver uses `OP_MSG`-based write
  helpers and `modernFind`, which require it.
- You do not need multi-document transactions (see
  [Transactions and driver limits](#transactions-and-driver-limits)).

Do not use it when you need SQL, when you need transactional writes across
documents, or when you only want to unit-test repository code. For tests, use
`InMemoryDocumentClient` from `jetleaf_data_mongo` instead; it needs no server
and models transactions.

## Package pairing

| Package | Supplies | Pull it in for |
| --- | --- | --- |
| `jetleaf` | Application bootstrap, `JetleafApplication`, runners. | Starting the container. |
| `jetleaf_core` | Runtime, DI, annotations. | Every application. |
| `jetleaf_data` | Engine-neutral contracts, repositories, transactions. | Every data application. |
| `jetleaf_data_mongo` | `MongoDialect`, `MongoCriteria`, `MongoUpdate`, `MongoTemplate`. | MongoDB querying and mapping. |
| `jetleaf_data_mongo_driver` | `DatabaseClient`, connection and pool. | A live MongoDB connection. |
| `mongo_dart` | The wire-level MongoDB client. | Only when you use its types directly, such as `Db`. |

The dialect and the driver are separate on purpose. You can render MongoDB
queries without a server, or connect while another dialect handles the query
model.

## Installation

```yaml title="pubspec.yaml"
dependencies:
  jetleaf: ^2.1.5
  jetleaf_data: ^2.4.0
  jetleaf_data_mongo: ^1.0.0
  jetleaf_data_mongo_driver: ^1.0.0
  mongo_dart: ^0.10.10
```

```sh
dart pub get
```

The driver declares `mongo_dart`, `jetleaf_data` and `jetleaf_data_mongo` as
dependencies. You list `mongo_dart` yourself because the examples import `Db`
to open the connection that the client wraps.

## Configuration

`MongoConnectionConfig` is a value object annotated with
`@ConfigurationProperty(prefix: 'jetleaf.data.mongo')`, so it can bind directly
from the environment when it is registered as a pod. Its fields map to these
keys.

| Property | Field | Type | Default |
| --- | --- | --- | --- |
| `jetleaf.data.mongo.uri` | `uri` | `String` | Required; no default. |
| `jetleaf.data.mongo.database-name` | `databaseName` | `String?` | `null`: use the URI path. |
| `jetleaf.data.mongo.auth-source` | `authSource` | `String?` | `null`: server default. |
| `jetleaf.data.mongo.pool-size` | `poolSize` | `int` | `10`. |
| `jetleaf.data.mongo.connect-timeout` | `connectTimeout` | `Duration` | `30s`. |

The constructor validates the values and throws `IllegalArgumentException`
when:

- the URI is empty or does not start with `mongodb://` or `mongodb+srv://`,
- the database name contains `/`,
- the pool size is not positive,
- the connect timeout is not positive.

Surrounding whitespace is trimmed. A blank `databaseName` or `authSource`
becomes `null`, so an empty environment variable behaves like an absent one,
including for equality.

### Connection string options

The `uri` carries everything MongoDB expects:

- **Scheme**: `mongodb://` for a direct or replica-set connection,
  `mongodb+srv://` for DNS seed discovery.
- **Credentials**: `mongodb://user:password@host:27017`.
- **Hosts**: one host, or several comma-separated hosts for a replica set,
  such as `mongodb://h1:27017,h2:27017`.
- **Database path**: `mongodb://host:27017/shop`.
- **Query options**: `retryWrites`, `w`, `authSource`, `replicaSet` and any
  other driver option. They are passed through unchanged.

`resolveUri()` applies the overrides as text, not by parsing with
`Uri.parse`, because Dart's URI parser rejects replica-set URIs with
comma-separated hosts. When `databaseName` is set it replaces the path after the
authority. When `authSource` is set it replaces an existing `authSource`
parameter or appends one, preserving every other parameter.

This is a standalone building block, not a full application:

```dart title="lib/resolve_uri.dart"
import 'package:jetleaf_data_mongo_driver/mongo.dart';

void main() {
  final config = MongoConnectionConfig(
    uri: 'mongodb://h1:27017,h2:27017/db?retryWrites=true',
    databaseName: 'shop',
    authSource: 'admin',
  );

  print(config.resolveUri());
  // mongodb://h1:27017,h2:27017/shop?retryWrites=true&authSource=admin
}
```

`getUri()` returns the original string unchanged; `resolveUri()` is the one
passed to `Db.create`. `copyWith()` returns a new value, but a `null` argument
means "keep the current value", so it cannot clear `databaseName` or
`authSource`. Construct a new configuration to remove them.

## Opening a connection

This is the complete application. It registers a configuration pod, a service
that uses the client, and a runner. The starter is empty, so `main` passes an
instance.

```dart title="lib/mongo_app.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:jetleaf_data_mongo_driver/mongo.dart';
import 'package:mongo_dart/mongo_dart.dart';

@Configuration()
class MongoConfig {
  @Pod()
  MongoConnectionConfig mongoConnectionConfig() => MongoConnectionConfig(
        uri: 'mongodb://localhost:27017',
        databaseName: 'shop',
      );

  @Pod()
  DatabaseDialect mongoDialect() => const MongoDialect();

  @Pod()
  Future<DatabaseClient> databaseClient(MongoConnectionConfig config) async {
    final database = await Db.create(config.resolveUri());
    await database.open();
    return MongoDatabaseClient(database);
  }
}

@Service()
class UserDirectory {
  UserDirectory(this._client);

  final DatabaseClient _client;

  Future<Map<String, Object?>> add(String name) =>
      _client.insertDocument('users', {'name': name});
}

@Service()
class UserDirectoryRunner implements CommandLineRunner {
  UserDirectoryRunner(this._users);

  final UserDirectory _users;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    final saved = await _users.add('Ada');
    print('Inserted: $saved');
  }
}

@JetleafApplicationStarter()
class MongoApplication {}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:my_app/mongo_app.dart';

Future<void> main(List<String> args) async {
  await JetleafApplication.run(MongoApplication(), args);
}
```

The container scans the package, finds `MongoConfig`, `UserDirectory` and
`UserDirectoryRunner`, and injects each constructor dependency by type. The
`@Pod()` method opens one `Db` and wraps it in `MongoDatabaseClient`. The runner
receives the service, and the service receives the client.

`MongoConnectionFactory.getConnection()` follows the same lifecycle for
short-lived work: it creates a fresh `Db` from `resolveUri()`, opens it, and
wraps it in a `MongoDatabaseClient`. The returned `PooledConnection` is a
`DatabaseClient` lease. Closing it closes the physical database.

## Full configuration

Bind every setting from the environment with `@Value` fields on the
configuration class, then build the value object in a `@Pod()` method. String
values are converted to `int` and `Duration` by the container; `10s` is the
suffixed duration form. Add these classes to the application above; the starter
and `main` do not change.

```dart title="lib/mongo_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:jetleaf_data_mongo_driver/mongo.dart';

@Configuration()
class MongoConfig {
  @Value('#{jetleaf.data.mongo.uri}')
  late String uri;

  @Value('#{jetleaf.data.mongo.database-name:shop}')
  late String databaseName;

  @Value('#{jetleaf.data.mongo.auth-source:admin}')
  late String authSource;

  @Value('#{jetleaf.data.mongo.pool-size:20}')
  late int poolSize;

  @Value('#{jetleaf.data.mongo.connect-timeout:10s}')
  late Duration connectTimeout;

  @Pod()
  MongoConnectionConfig mongoConnectionConfig() => MongoConnectionConfig(
        uri: uri,
        databaseName: databaseName,
        authSource: authSource,
        poolSize: poolSize,
        connectTimeout: connectTimeout,
      );

  @Pod()
  DatabaseDialect mongoDialect() => const MongoDialect();

  @Pod()
  ConnectionPoolFactory mongoConnectionPoolFactory(
    MongoConnectionConfig config,
  ) =>
      MongoConnectionPoolFactory(config: config);
}

@Service()
class ConnectionSettings {
  ConnectionSettings(this._config);

  final MongoConnectionConfig _config;

  String describe() =>
      'poolSize=${_config.getPoolSize()}, '
      'timeout=${_config.getConnectTimeout()}';
}
```

Set the matching file values, for example:

```yaml title="resources/application.yaml"
jetleaf:
  data:
    mongo:
      uri: mongodb://localhost:27017
      database-name: shop
      pool-size: 20
      connect-timeout: 10s
```

Keep the URI, including credentials, out of logs and source control. Prefer an
environment variable or a secret store for `jetleaf.data.mongo.uri`.

## Connection and pool lifecycle

There are two layers, and they have different owners.

**The bare factory** opens one `Db` per call and tracks nothing.
`getMaxConnections()` reports the configured pool size, but the factory does
not queue callers. After `close()`, the next `getConnection()` throws
`CannotGetDatabaseConnectionException`. Closing the factory does not close
leases it already handed out; each caller must close its own lease.

**The pool** owns reuse. `MongoConnectionPoolFactory.create(clientFactory:)`
builds a `DefaultConnectionPool`. Without an explicit `PoolConfiguration`, it
derives one from the configuration: `maxConnections` is `poolSize` and
`connectionTimeout` is `connectTimeout`. An explicit `PoolConfiguration` wins.

```dart title="lib/pool_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:jetleaf_data_mongo_driver/mongo.dart';
import 'package:mongo_dart/mongo_dart.dart' hide ConnectionPool;

@Configuration()
class MongoConfig {
  @Pod()
  MongoConnectionConfig mongoConnectionConfig() => MongoConnectionConfig(
        uri: 'mongodb://localhost:27017',
        databaseName: 'shop',
        poolSize: 8,
      );

  @Pod()
  DatabaseDialect mongoDialect() => const MongoDialect();

  @Pod()
  ConnectionPoolFactory mongoConnectionPoolFactory(
    MongoConnectionConfig config,
  ) =>
      MongoConnectionPoolFactory(config: config);

  @Pod()
  ConnectionPool mongoConnectionPool(
    ConnectionPoolFactory factory,
    MongoConnectionConfig config,
  ) =>
      factory.create(
        clientFactory: () async {
          final database = await Db.create(config.resolveUri());
          await database.open();
          return MongoDatabaseClient(database);
        },
      );
}

@Service()
class UserDirectory {
  UserDirectory(this._pool);

  final ConnectionPool _pool;

  Future<void> add(String name) async {
    final connection = await _pool.getConnection();
    try {
      await connection.insertDocument('users', {'name': name});
    } finally {
      await connection.close();
    }
  }
}
```

The import hides `ConnectionPool` because `mongo_dart` exports a class with the
same name. The pool implements `DisposablePod`, so the application context
closes it on shutdown.

:::caution
`connectTimeout` bounds a pool checkout, not socket opening. The driver does
not enforce it while `Db.open()` runs. A hung server can therefore block longer
than the configured duration on the first connect.
:::

Size the pool per process. Total connections are `maxConnections` times the
number of pools and application instances. Keep that below the MongoDB
connection limit and leave headroom for migrations and admin sessions.

## Repository setup

Repositories need two pods: a `DatabaseDialect` and a `DatabaseClient`. If no
dialect pod exists, the repository factory silently falls back to SQLite. The
driver's auto-configuration only registers the package name with
`DataPackageNames`; it declares no client or dialect pod. You provide both, and
the open database behind the client.

```dart title="lib/user_app.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:jetleaf_data_mongo_driver/mongo.dart';
import 'package:mongo_dart/mongo_dart.dart';

@Entity()
@Document('users')
class User {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @DBField('name')
  String name = '';

  User();
}

@Repository()
abstract class UserRepository extends JetleafRepository<User, String> {
  Future<List<User>> findByNameContaining(String name);
}

@Configuration()
class MongoConfig {
  @Pod()
  MongoConnectionConfig mongoConnectionConfig() => MongoConnectionConfig(
        uri: 'mongodb://localhost:27017',
        databaseName: 'shop',
      );

  @Pod()
  DatabaseDialect mongoDialect() => const MongoDialect();

  @Pod()
  Future<DatabaseClient> databaseClient(MongoConnectionConfig config) async {
    final database = await Db.create(config.resolveUri());
    await database.open();
    return MongoDatabaseClient(database);
  }
}

@Service()
class UserService {
  UserService(this._users);

  final UserRepository _users;

  Future<void> register(String name) async {
    await _users.save(User()..name = name);
  }

  Future<List<User>> search(String text) => _users.findByNameContaining(text);
}
```

Run `jl build` before starting or compiling the application: the repository
implementation is generated from the contract, and the entity metadata is read
through the generated registries. A repository over MongoDB uses the same
`@Entity`, `@Repository` and query grammar as a relational one, and
`MongoDialect` renders the predicate as a document filter. See
[Repositories](../repositories.md).

## Transactions and driver limits

MongoDB transactions are scoped to a *client session*. `mongo_dart` does not
expose sessions, so the driver cannot start one. `MongoDatabaseClient` reports
`hasTransactionSupport()` as `false`, and these methods throw
`UnsupportedOperationException` with the reason:

- `beginTransaction()`
- `commitTransaction()`
- `rollbackTransaction()`
- `setReadOnly(bool)`

Isolation levels and savepoints are also unsupported: `supportsIsolationLevels()`
and `supportsSavepoints()` return `false`, and the savepoint methods
(`createSavepoint`, `rollbackToSavepoint`, `releaseSavepoint`) throw.

```dart title="lib/account_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:jetleaf_data_mongo_driver/mongo.dart';
import 'package:mongo_dart/mongo_dart.dart';

@Configuration()
class MongoConfig {
  @Pod()
  MongoConnectionConfig mongoConnectionConfig() => MongoConnectionConfig(
        uri: 'mongodb://localhost:27017',
        databaseName: 'bank',
      );

  @Pod()
  DatabaseDialect mongoDialect() => const MongoDialect();

  @Pod()
  Future<MongoDatabaseClient> mongoDatabaseClient(
    MongoConnectionConfig config,
  ) async {
    final database = await Db.create(config.resolveUri());
    await database.open();
    return MongoDatabaseClient(database);
  }
}

@Service()
class AccountService {
  AccountService(this._client);

  final MongoDatabaseClient _client;

  Future<void> transfer(String from, String to, int cents) async {
    try {
      await _client.beginTransaction();
      await _client.updateDocuments(
        'accounts',
        {'id': from},
        {r'$inc': {'balance': -cents}},
      );
      await _client.updateDocuments(
        'accounts',
        {'id': to},
        {r'$inc': {'balance': cents}},
      );
      await _client.commitTransaction();
    } on UnsupportedOperationException catch (error) {
      // Always reached: mongo_dart has no client sessions.
      print('No transaction: ${error.message}');
      await _client.updateDocuments(
        'accounts',
        {'id': from},
        {r'$inc': {'balance': -cents}},
      );
      await _client.updateDocuments(
        'accounts',
        {'id': to},
        {r'$inc': {'balance': cents}},
      );
    }
  }
}
```

The two updates inside the `try` never run because `beginTransaction()` throws
first. The fallback writes outside a transaction, so a failure between them can
leave the accounts inconsistent. Nothing is silently no-op'd, which is
deliberate: a caller cannot mistake a failed transaction for a committed one.

:::warning
Do not put `@Transactional` on work that runs through this client. The
transaction manager will try to begin a transaction, and the client will throw.
Plan for atomicity instead: a single-document operation is atomic in MongoDB;
for multi-document work use a design that tolerates retries (idempotent writes,
a status field, or compensating updates), or use a driver that exposes
sessions.
:::

## Error translation

Raw `mongo_dart` errors never cross the driver API. `MongoExceptionTranslator`
classifies them into the Jetleaf Data exception hierarchy, preserving the
original error as the cause and the original stack trace.

| Driver error | Jetleaf exception |
| --- | --- |
| `MongoDartError` code `11000`, `11001`, `12582`, or message containing `duplicate key` / `e11000` | `DuplicateKeyException` |
| `MongoDartError` code `50`, `89`, or message containing `timeout` / `timed out` | `QueryTimeoutException` |
| Message containing `connection`, `socket`, `network`, `broken pipe`, `connection reset` or `eof` | `DataAccessResourceFailureException` |
| Any other `MongoDartError` | `DataAccessException` |
| A non-`MongoDartError` | Delegated to `DefaultDatabaseExceptionTranslator` |
| An existing `DataAccessException` | Returned unchanged, never wrapped twice |

Codes are checked before message text because codes are stable across server
versions while messages are not. Catch the most specific type first; the full
hierarchy is in [Data exceptions](../errors.md).

## Cursors and streaming limits

`MongoDatabaseClient` returns lists, not live cursors.

- `findDocuments` runs `modernFind` and materializes every matching document
  into a `List<Map<String, Object?>>`. It does not expose a cursor.
- `supportsDocumentStreaming()` is not overridden, so it returns `false`.
  `openDocumentCursor` therefore materializes the whole result before wrapping
  it. `supportsStreaming()` is also `false` for SQL cursors.
- `MongoDatabaseClient` does not implement `TailableDocumentClient`, so
  `MongoTemplate.tail` throws `UnsupportedOperationException` for this client.
  Tailable cursors need a driver that implements that interface on a capped
  collection.
- Aggregation is not a client operation. `MongoTemplate.aggregate` runs through
  an executor; the default `InMemoryMongoAggregationExecutor` executes in Dart
  over fetched documents, so it is not server-side aggregation.

Always pass `limit` and `skip` to `findDocuments` when the collection can be
large. A find without a limit reads the whole match set into memory.

## Capabilities and limitations

| Capability | Status |
| --- | --- |
| Document operations (insert, update, delete, find, count) | Supported. |
| SQL (`query`, `execute`) | Unsupported; throws `UnsupportedOperationException`. |
| Transactions | Unsupported; see above. |
| Isolation levels | Unsupported. |
| Savepoints | Unsupported. |
| Live cursor / streaming | Unsupported; results are materialized. |
| Tailable cursors | Unsupported by this client. |
| Single-document update or delete | Not exposed; `updateDocuments` and `deleteDocuments` are `updateMany` / `deleteMany`. |
| Server-side aggregation | Only through an injected `MongoAggregationExecutor`. |
| MongoDB server version | 3.6 or newer (`OP_MSG`). |

Other honest caveats:

- `findDocuments` validates its paging: a negative `limit` or `skip`, or a
  `null` sort direction, throws `IllegalArgumentException`.
- Filters, update documents, sort order, limit and skip are passed through
  unchanged, so the full MongoDB query language is available, including its
  own syntax errors.
- Returned documents are copies owned by the caller, not live store handles.
- `insertDocument` returns the stored form, including a generated `_id`.
- The driver does not validate your filter or update shape; MongoDB does.
- Credentials are part of the URI. Treat the connection string as a secret.

## Testing

The driver's own tests need no MongoDB server. They drive the client through the
internal gateway seam with a fake collection, and cover configuration, dialect
contribution, package registration and forwarding.

```sh
dart test
```

`MongoDatabaseClient.fromGateway` is marked `@visibleForTesting`; it is an
internal seam, not a production entry point.

For application tests, prefer the in-memory client from `jetleaf_data_mongo`:

```dart title="test/user_template_test.dart"
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:jetleaf_data_mongo/testing.dart';
import 'package:test/test.dart';

void main() {
  test('inserts and finds a document', () async {
    final client = InMemoryDocumentClient();
    final template = MongoTemplate(client);

    await template.insert('users', {'name': 'Ada', 'age': 36});
    final found = await template.find(
      'users',
      criteria: MongoCriteria().gte('age', 18),
    );

    expect(found, hasLength(1));
    expect(found.single['name'], 'Ada');
  });
}
```

`InMemoryDocumentClient` supports cursors, tailable streams, transactions and
savepoints, so it can exercise code that the real driver cannot transact. A test
that passes there does not prove the driver supports the same feature.

The package example is a standalone script, not a Jetleaf application. It
connects to a real server and runs a CRUD round trip:

```sh
MONGO_URI=mongodb://localhost:27017 MONGO_DB=jetleaf_example \
  dart run example/main.dart
```

Without `MONGO_URI` it prints the usage and exits without connecting.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `IllegalArgumentException` about the URI scheme | URI does not start with `mongodb://` or `mongodb+srv://`. | Use a MongoDB connection string. |
| `IllegalArgumentException` about the database name | `databaseName` contains `/`. | Pass the bare database name. |
| `CannotGetDatabaseConnectionException` | Factory was closed, or the pool is exhausted and the checkout timed out. | Create a new factory; shorten leases; raise `poolSize`. |
| `UnsupportedOperationException` mentioning SQL | `query` or `execute` was called. | Use the document methods. |
| `UnsupportedOperationException` mentioning client sessions | A transaction method was called. | Remove the transaction, or use a session-capable driver. |
| `@Transactional` fails on this client | The manager tried to begin a transaction. | Do not use `@Transactional` here. |
| Tailable query is unsupported | The client is not a `TailableDocumentClient`. | Use a driver with tailable support. |
| Repositories behave like SQLite | No `DatabaseDialect` pod is registered. | Register `MongoDialect` as a pod. |
| `DuplicateKeyException` | A unique index rejected the write. | Treat it as a conflict; do not retry the same key. |
| `DataAccessResourceFailureException` | The connection or socket broke. | Discard the connection and retry the unit of work. |
| High memory on a read | `findDocuments` materialized a large match set. | Always pass `limit` and `skip`. |
| Startup fails resolving `jetleaf.data.mongo.uri` | The required property is missing. | Set it in the environment or give the `@Value` a default. |

## Related pages

- [MongoDB](../mongodb.md): the document path and its boundaries.
- [Dialects, clients, and pooling](../dialects.md): the contracts this driver
  implements.
- [Transactions](../transactions.md): how `@Transactional` works, and why it
  needs a transactional client.
- [Data configuration reference](../configuration.md): property families.
- [Data exceptions](../errors.md): the full exception hierarchy.
- [Repositories](../repositories.md): declaring and using repositories.
- [Configuration properties](../../reference/configuration-properties.md): the
  framework-wide property reference.
