# Changelog

All notable changes to `jetleaf_data_mongo_driver` are documented in this file.

## 1.0.0

### Added

- `MongoConnectionConfig`: URI, database name, auth source, pool size and
  connect timeout as a value object, with `resolveUri()` and `copyWith()`.
- `MongoDatabaseClient`: a `DatabaseClient` over `mongo_dart` implementing
  `DocumentCapableClient` (insert, update, delete, find with sort/limit/skip and
  count) and rejecting SQL.
- Internal gateway seam (`MongoConnectionGateway`, `MongoCollectionGateway`)
  with `mongo_dart` implementations, so document operations can be tested
  without a server.
- `MongoExceptionTranslator`: maps `MongoDartError` codes and messages to the
  JetLeaf Data exception hierarchy.
- `MongoConnectionFactory` and `MongoConnectionPoolFactory`.
- `MongoDriverDialectContributor`: registers `MongoDialect` as `mongodb` and
  `mongo`.
- `MongoDriverAutoConfiguration`: registers the `data_mongo_driver` package
  name with `DataPackageNames`.
- Barrels `jetleaf_data_mongo_driver.dart` and `mongo.dart`, an example CRUD
  round-trip and unit tests.

### Notes

- `mongo_dart` exposes no MongoDB client sessions, so transaction control is
  unsupported: `hasTransactionSupport()` is `false` and the transaction methods
  throw `UnsupportedOperationException` with the exact reason.
