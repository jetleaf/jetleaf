# Changelog

All notable changes to `jetleaf_data_mongo` are documented in this file.

## 1.0.0

### Added

- Initial extraction of the MongoDB/document layer from `jetleaf_data`.
- Document dialect contracts: `AbstractDocumentDialect` with
  `formatDebugDocument`/`debugDocument`.
- MongoDB dialect and type mapper: `MongoDialect`, `MongoTypeMapper`.
- Fluent builders: `MongoCriteria`, `MongoUpdate`, `MongoAggregation`.
- Supporting APIs: `MongoIndexSpecification`, `MongoTemplate`,
  `AbstractMongoTemplate`, `DefaultMongoTemplate`, `MongoAggregationExecutor`
  and `UnsupportedMongoAggregationExecutor`.
- Public barrels `jetleaf_data_mongo.dart`, `mongo.dart` and `document.dart`.

### Notes

- Engine-agnostic contracts (`DatabaseDialect`, `DocumentDialect`,
  `DocumentTypeMapper`, entity metadata, repositories, paging, transactions,
  migrations) remain in `jetleaf_data`.
- `MongoAutoConfiguration` and `MongoDialectContributor` now live in this
  package, and both register the package name with `DataPackageNames`;
  `jetleaf_data` no longer ships a MongoDB engine.
- The MongoDB annotations (`Document`, `DBField`, `DBRef`, `Indexed`,
  `CompoundIndex`, `TextIndexed`, `GeoSpatialIndexed`, `Tailable`) stay in
  `jetleaf_data` because the engine-agnostic mapping layer consumes them; this
  package re-exports the ones used in its public signatures.
