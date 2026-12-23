// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

/// 🍃 **Jetleaf MongoDB Data Support**
///
/// Import `package:jetleaf_data_mongo/mongo.dart` when configuring a MongoDB
/// document store so your application only imports [MongoDialect],
/// [MongoTypeMapper], and document dialect abstractions without SQL dialects in
/// scope.
///
/// ### Exported groups
/// - `document.dart` - the document-store contracts ([DatabaseDialect],
///   [RenderedQuery], [DocumentDialect], [DocumentTypeMapper]) and
///   [AbstractDocumentDialect].
/// - The driver surface [MongoTemplate] is built on - [DatabaseClient], its
///   SQL, document, transaction and closeable capability interfaces,
///   [PooledConnection], [QueryResult], [RowCursor] and [StatementOptions]
///   from `package:jetleaf_data/driver.dart`.
/// - Document annotations - [Document], [DBField], [Indexed],
///   [CompoundIndex], [TextIndexed] and [GeoSpatialIndexed] from
///   `package:jetleaf_data`, plus the MongoDB-only [DBRef] and [Tailable].
/// - The MongoDB dialect - [MongoDialect], [MongoDialectContributor],
///   [MongoTypeMapper] and [MongoIndexSpecification].
/// - Fluent builders and execution - [MongoCriteria], [MongoUpdate],
///   [MongoAggregation], [MongoAggregationExecutor],
///   [InMemoryMongoAggregationExecutor] and [MongoTemplate].
/// - Wiring and migration - [MongoAutoConfiguration] and
///   [MongoMigrationPlatform].
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_mongo/mongo.dart';
///
/// const dialect = MongoDialect();
/// final query = dialect.renderQuery(criteria);
/// print(query.getDocument());
/// ```
library;

export './document.dart';

// The driver surface a MongoTemplate is constructed from. A document-store
// application should not have to import the whole data package just to name
// the client it passes to the template.
export 'package:jetleaf_data/driver.dart'
    show
        CloseableClient,
        DatabaseClient,
        DocumentCapableClient,
        PooledConnection,
        QueryResult,
        RowCursor,
        SqlCapableClient,
        StatementOptions,
        TransactionCapableClient;

// Re-export the MongoDB annotations whose types appear in this package's
// public signatures (for example the `MongoIndexSpecification` factories).
export 'package:jetleaf_data/annotation.dart'
    show
        CompoundIndex,
        DBField,
        Document,
        GeoSpatialIndexed,
        Indexed,
        TextIndexed;
export './src/annotation/mongo.dart';
export './src/configuration/mongo_data_configurer.dart';
export './src/dialect/mongo/mongo_aggregation.dart';
export './src/dialect/mongo/mongo_aggregation_executor.dart';
export './src/dialect/mongo/in_memory_mongo_aggregation_executor.dart';
export './src/dialect/mongo/mongo_auto_configuration.dart';
export './src/dialect/mongo/mongo_criteria.dart';
export './src/dialect/mongo/mongo_dialect.dart';
export './src/dialect/mongo/mongo_dialect_contributor.dart';
export './src/dialect/mongo/mongo_index_specification.dart';
export './src/dialect/mongo/mongo_template.dart';
export './src/dialect/mongo/mongo_update.dart';
export './src/dialect/mongo/mongo_type_mapper.dart';
export './src/dialect/mongo/tailable_document_client.dart';
export './src/mapping/mongo_document_reference_converter.dart';
export './src/mapping/mongo_reference_resolver.dart';
export './src/migration/mongo_migration_platform.dart';