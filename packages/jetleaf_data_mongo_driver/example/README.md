# jetleaf_data_mongo_driver example

A runnable CRUD round-trip against a real MongoDB server.

## Run

```bash
MONGO_URI=mongodb://localhost:27017 MONGO_DB=jetleaf_example \
  dart run example/main.dart
```

`MONGO_URI` is required. `MONGO_DB` is optional: when it is set it replaces the
database in the URI, otherwise the URI's own database (or MongoDB's default
`test`) is used.

When `MONGO_URI` is absent the example prints guidance and exits successfully,
so it is safe to run in environments without a database.

## What it does

1. Opens a `mongo_dart` connection with `MongoConnectionConfig.resolveUri`.
2. Inserts one document into `jetleaf_driver_example`.
3. Finds it back with a filter, a sort and a limit.
4. Updates it, counts it and deletes it.
5. Closes the connection, and exits non-zero if any step fails.

The example uses `MongoDatabaseClient` directly. It does not start a
transaction, because `mongo_dart` does not expose MongoDB client sessions.
