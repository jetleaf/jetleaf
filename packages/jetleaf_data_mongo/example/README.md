# jetleaf_data_mongo example

A runnable, fully offline tour of the MongoDB layer in `jetleaf_data_mongo`. It
needs no MongoDB server and no dependencies beyond the package's own.

## What it demonstrates

| Demo | Shows |
| --- | --- |
| `criteria` | `MongoCriteria`: equality, ranges, `$in`, `$exists`, regex helpers, `$or`, `and`/`raw` composition |
| `update` | `MongoUpdate`: `$set`, `$inc`, `$push`, `$addToSet`, `$unset`, `$setOnInsert`, array and numeric operators, `raw` |
| `aggregation` | `MongoAggregation`: typed stages (`$match`, `$group`, `$sort`, `$skip`, `$limit`, `$project`, `$unwind`, `$lookup`, `$out`) |
| `template` | `MongoTemplate` over an in-memory client: insert, find, findOne, count, update, distinct and delete, printed before and after each mutation |
| `index` | `MongoIndexSpecification`: single-field, compound, text and geospatial index documents and their rendered diagnostics |

The `template` demo runs against `InMemoryDocumentClient`, the reusable
`DatabaseClient` double exported from
`package:jetleaf_data_mongo/testing.dart`. It implements the document
capability with plain Dart collections, plus sorts, limits, cursors,
transactions/savepoints and operation recording. It is a teaching and testing
double, not a MongoDB emulator: it models the query and update subset shown here
and intentionally has no indexes.

## Running

From the package directory:

```bash
cd packages/jetleaf_data_mongo
dart run example/main.dart
```

Every demo prints a heading and its documents. The process exits with code `1`
if any demo throws, so it can also be used as a smoke check:

```bash
dart run example/main.dart && echo "example passed"
```

## Layout

```
example/
  main.dart                              # thin orchestrator: runs the demos, prints the summary
  demo/
    criteria_demo.dart                   # MongoCriteria
    update_demo.dart                     # MongoUpdate
    aggregation_demo.dart                # MongoAggregation
    template_demo.dart                   # MongoTemplate + in-memory client
    index_demo.dart                      # MongoIndexSpecification
  support/
    console.dart                         # shared printing helpers
```

## Notes

- Documents are printed with `AbstractDocumentDialect.formatDebugDocument`, the
  same shell-like diagnostic format the MongoDB dialect uses in its logs.
- Because `MongoTemplate` now defaults to `InMemoryMongoAggregationExecutor`,
  pipelines can run offline against the in-memory client; the aggregation demo
  still focuses on building and printing pipelines.
