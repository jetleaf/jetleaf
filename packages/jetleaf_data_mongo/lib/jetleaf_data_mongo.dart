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

/// 🍃 **JetLeaf Data MongoDB**
///
/// MongoDB and document-store support for JetLeaf Data: the document dialect
/// contracts, the MongoDB [MongoDialect], and the fluent [MongoCriteria],
/// [MongoUpdate] and [MongoAggregation] builders plus [MongoTemplate].
///
/// Import this library when you want the whole MongoDB surface, or the
/// narrower `package:jetleaf_data_mongo/mongo.dart` and
/// `package:jetleaf_data_mongo/document.dart` sub-libraries.
///
/// ### Exported groups
/// - `package:jetleaf_data_mongo/jetleaf_data.dart` - the engine-agnostic data
///   contracts: annotations, repositories, query derivation, paging, mapping,
///   transactions and migration.
/// - `mongo.dart` - the MongoDB surface: document contracts, document
///   annotations, [MongoDialect] and its helpers, the fluent [MongoCriteria],
///   [MongoUpdate] and [MongoAggregation] builders, [MongoTemplate], the
///   auto-configuration and [MongoMigrationPlatform].
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_mongo/jetleaf_data_mongo.dart';
///
/// const dialect = MongoDialect();
/// final filter = MongoCriteria().gte('age', 18).build();
/// ```
///
/// ### See Also
/// - `package:jetleaf_data_mongo/jetleaf_data.dart` for the engine-agnostic contracts
library;

export './jetleaf_data.dart';
export './mongo.dart';
