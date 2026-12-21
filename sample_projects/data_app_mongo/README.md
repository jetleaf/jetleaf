# data_app_mongo

Parity application for `jetleaf_data` on the **MongoDB document dialect**.
It exercises the same mapping, repository, query, paging, transaction and
support surface as the SQLite reference app (`sample_projects/data_app`) and
records what a document store can and cannot express. `PARITY.md` maps every
covered symbol and every missing one with a reason.

## The driver is a recorder, not a live MongoDB server

This app does **not** connect to MongoDB. `RecordingDocumentClient`
(`lib/support/recording_document_client.dart`) is a deterministic in-memory
document client that:

- stores documents in plain Dart collections, with MongoDB-like matching
  (equality, `$ne`, `$gt/$gte/$lt/$lte`, `$in/$nin`, `$exists`, `$regex` with
  `$options`, `$not`, `$all`, `$elemMatch`, `$size`, `$type`, `$and/$or/$nor`,
  dotted field paths, array equality and Mongo null semantics);
- applies sort documents (`{ field: 1 | -1 }`), skip and limit;
- applies update operator documents (`$set`, `$unset`, `$inc`, `$mul`,
  `$min`, `$max`, `$rename`, `$currentDate`, `$push`, `$addToSet`, `$pull`,
  `$pullAll`, `$pop`, ...);
- models transactions with collection snapshots, rollback and named
  savepoints, and records read-only hints;
- **records every rendered document** (filter, sort, update, aggregation
  pipeline, DDL command) in an `OperationRecorder`;
- **validates every rendered document**: unknown BSON operators, SQL-looking
  keys, invalid sort directions or negative limits are recorded as violations
  and rejected instead of being silently accepted.

`RecordingAggregationExecutor` is the matching in-memory `$match/$sort/$skip/
$limit/$group/$project/$unwind/$lookup/$count/$addFields` executor, so
`MongoTemplate.aggregate` also runs end-to-end.

Everything the app reports is therefore a statement about the *documents the
framework renders* and the *code paths it drives* - not about a live server's
behaviour. The app's final check asserts that no SQL statement was ever issued
through the document client.

## Run

From this directory:

```bash
dart run lib/main.dart
```

The generated runtime bootstrap (`jl build`) is picked up automatically by the
Dart run hook. To regenerate the AOT registry after editing sources:

```bash
jl build --root .
```

The app prints one line per parity check followed by a summary and
`PARITY RESULT: PASS` or `FAIL`. It exits with code `0` when every check passed
or was explicitly skipped with a documented reason, and `1` when a check
failed.

## Layout

| Path | Purpose |
| --- | --- |
| `lib/main.dart` | Entry point; runs the app and sets the exit code. |
| `lib/data_config.dart` | `@Configuration` with `MongoDialect`, the recording `ConnectionPool`, `AuditorAware` and the aggregation executor. |
| `lib/data_application.dart` | `@JetleafApplicationStarter` `CommandLineRunner` delegating to the parity suite. |
| `lib/domain/entities.dart` | Entities covering every annotation family, including MongoDB-specific annotations. |
| `lib/domain/repositories.dart` | Repository contracts: CRUD, derived queries, paging, declared queries, markers. |
| `lib/services/catalog_service.dart` | `@Transactional` service methods (commit, read-only, rollback). |
| `lib/support/recording_document_client.dart` | The deterministic recording document driver. |
| `lib/support/recording_aggregation_executor.dart` | In-memory aggregation executor. |
| `lib/support/parity_report.dart` | Check harness, expectations and summary printing. |
| `lib/parity/parity_suite.dart` | Every parity check, grouped by annotation family. |
| `PARITY.md` | Symbol-by-symbol coverage map and framework issues found. |
