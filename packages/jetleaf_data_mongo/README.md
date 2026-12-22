# jetleaf_data_mongo

MongoDB and document-store support for **JetLeaf Data**.

This package is the MongoDB/document layer that used to live inside
`jetleaf_data`. It owns the document dialect abstractions and the MongoDB
dialect, criteria, update, aggregation, index and template APIs, while the
engine-agnostic contracts stay in `jetleaf_data`.

## Dependency direction

```
jetleaf_data_mongo  ->  jetleaf_data  ->  jetleaf_core
```

The reverse never happens: `jetleaf_data` does not import this package.

## Installation

Add it to your `pubspec.yaml` (it is part of the JetLeaf workspace when you
develop the framework itself):

```yaml
dependencies:
  jetleaf_data: ^2.3.0
  jetleaf_data_mongo: ^1.0.0
```

## Libraries

| Import | Contents |
| --- | --- |
| `package:jetleaf_data_mongo/jetleaf_data_mongo.dart` | Everything below |
| `package:jetleaf_data_mongo/mongo.dart` | MongoDB dialect, criteria, update, aggregation, index, template and type mapper |
| `package:jetleaf_data_mongo/document.dart` | Document contracts: core `DocumentDialect`/`DocumentTypeMapper` re-exports plus `AbstractDocumentDialect` |

Core contracts such as `DatabaseDialect`, `DocumentDialect`,
`DocumentTypeMapper`, entity metadata, repositories, paging, transactions and
migrations remain in `package:jetleaf_data/...`.

## Usage

```dart
import 'package:jetleaf_data_mongo/mongo.dart';

const dialect = MongoDialect();

final filter = MongoCriteria()
    .eq('status', 'active')
    .gte('age', 18)
    .build();

final update = MongoUpdate()
    .set('lastSeen', DateTime.now())
    .inc('logins', 1)
    .build();

final pipeline = MongoAggregation()
    .match(MongoCriteria().eq('status', 'paid'))
    .group('\$customerId', {'total': {'\$sum': '\$amount'}})
    .sort({'total': -1});
```

## Package layout

```
lib/
  jetleaf_data_mongo.dart              # main barrel
  document.dart                        # document contracts
  mongo.dart                           # MongoDB barrel
  src/dialect/document/
    abstract_document_dialect.dart     # shared document rendering helpers
  src/dialect/mongo/
    mongo_aggregation.dart
    mongo_aggregation_executor.dart
    mongo_auto_configuration.dart
    mongo_criteria.dart
    mongo_dialect.dart
    mongo_dialect_contributor.dart
    mongo_index_specification.dart
    mongo_template.dart
    mongo_type_mapper.dart
    mongo_update.dart
```

## Integration notes

- **Mongo auto-configuration lives here.** `MongoAutoConfiguration` declares
  the `MongoTemplate` pod (`jetleaf.data.mongoTemplate`) guarded by
  `MongoDialect` and a `DatabaseClient`. `DataAutoConfiguration` in
  `jetleaf_data` no longer declares it.
- **The Mongo dialect contributor lives here.** `MongoDialectContributor`
  registers `mongodb`/`mongo` and their URL pattern; it is no longer part of
  `jetleaf_data`'s `BUILT_IN_DIALECT_CONTRIBUTORS`. Add it to a
  `DefaultDialectRegistry` when the application targets a document store.
- **The package name is registered here.** `MongoAutoConfiguration` and
  `MongoDialectContributor` each register `data_mongo` with `DataPackageNames`;
  `jetleaf_data` no longer seeds it.
- **`PackageNames.DATA` is still used** by the `Class` handles in the moved
  code (`MongoDialect.CLASS`, `MongoTemplate.CLASS`, ...), matching the rest of
  the Data family. `DataPackageNames.DATA_MONGO` names the package itself for
  package-name bookkeeping.

## License

See [LICENSE](LICENSE). © 2025 Hapnium & JetLeaf Contributors.
