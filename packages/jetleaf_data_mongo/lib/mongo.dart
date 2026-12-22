// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

/// 🍃 **JetLeaf MongoDB Data Support**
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
/// - Document annotations - [Document], [DBField], [Indexed],
///   [CompoundIndex], [TextIndexed] and [GeoSpatialIndexed] from
///   `package:jetleaf_data`, plus the MongoDB-only [DBRef] and [Tailable].
/// - The MongoDB dialect - [MongoDialect], [MongoDialectContributor],
///   [MongoTypeMapper] and [MongoIndexSpecification].
/// - Fluent builders and execution - [MongoCriteria], [MongoUpdate],
///   [MongoAggregation], [MongoAggregationExecutor] and [MongoTemplate].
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
export './src/dialect/mongo/mongo_aggregation.dart';
export './src/dialect/mongo/mongo_aggregation_executor.dart';
export './src/dialect/mongo/mongo_auto_configuration.dart';
export './src/dialect/mongo/mongo_criteria.dart';
export './src/dialect/mongo/mongo_dialect.dart';
export './src/dialect/mongo/mongo_dialect_contributor.dart';
export './src/dialect/mongo/mongo_index_specification.dart';
export './src/dialect/mongo/mongo_template.dart';
export './src/dialect/mongo/mongo_update.dart';
export './src/dialect/mongo/mongo_type_mapper.dart';
export './src/migration/mongo_migration_platform.dart';