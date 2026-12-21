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

import 'package:jetleaf_core/lang.dart';

import '../../driver/client/database_client.dart';

/// {@template jetleaf_mongo_aggregation_executor}
/// Strategy for executing a MongoDB **aggregation pipeline**.
///
/// [DatabaseClient] exposes document CRUD but has no aggregation entry point,
/// because the pipeline language is driver-specific. A MongoDB driver adapter
/// implements this interface on top of its native `aggregate` command and
/// injects it into `MongoTemplate`; the template then renders a
/// `MongoAggregation` into `List<Map<String, Object?>>` and delegates here.
///
/// ### Contract and invariants
/// - [execute] receives the already-built pipeline, in stage order, and must
///   not mutate it.
/// - The returned documents are materialized values owned by the caller.
/// - Implementations should throw the driver's exception on failure; the
///   template does not translate it.
///
/// ### See Also
/// - `MongoTemplate`
/// - `MongoAggregation`
/// - [DatabaseClient]
/// {@endtemplate}
abstract interface class MongoAggregationExecutor {
  /// {@template jetleaf_mongo_aggregation_executor_class}
  /// Reflective [Class] handle for [MongoAggregationExecutor].
  ///
  /// It identifies the contract to the JetLeaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<MongoAggregationExecutor> CLASS = Class<MongoAggregationExecutor>(null, PackageNames.DATA);

  /// {@template jetleaf_mongo_aggregation_executor_execute}
  /// Runs [pipeline] against [collection] using [client] for connection
  /// access and returns the resulting documents.
  ///
  /// ### Parameters
  /// - [collection]: the target collection.
  /// - [pipeline]: the ordered stage documents from `MongoAggregation.build`.
  /// - [client]: the client whose connection or session the driver should
  ///   use; it is passed through, not inspected.
  ///
  /// ### Returns
  /// The aggregation output documents, in server order. An empty pipeline may
  /// return every document, depending on the driver.
  /// {@endtemplate}
  Future<List<Map<String, Object?>>> execute(
    String collection,
    List<Map<String, Object?>> pipeline,
    DatabaseClient client,
  );
}

/// {@template jetleaf_unsupported_mongo_aggregation_executor}
/// Default [MongoAggregationExecutor] that rejects every request.
///
/// It is used when no driver-specific executor was injected: aggregation is
/// an optional capability, so `MongoTemplate` fails loudly with
/// [UnsupportedOperationException] instead of silently returning nothing.
///
/// ### See Also
/// - [MongoAggregationExecutor]
/// {@endtemplate}
final class UnsupportedMongoAggregationExecutor implements MongoAggregationExecutor {
  /// {@template jetleaf_unsupported_mongo_aggregation_executor_class}
  /// Reflective [Class] handle for [UnsupportedMongoAggregationExecutor].
  ///
  /// It identifies the implementation to the JetLeaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<UnsupportedMongoAggregationExecutor> CLASS = Class<UnsupportedMongoAggregationExecutor>(null, PackageNames.DATA);

  /// {@template jetleaf_unsupported_mongo_aggregation_executor_constructor}
  /// Creates the stateless rejecting executor.
  ///
  /// The constructor is `const` and keeps no state, so a single instance can be
  /// shared. Every call to `execute` throws [UnsupportedOperationException].
  ///
  /// ### See Also
  /// - [UnsupportedMongoAggregationExecutor]
  /// {@endtemplate}
  const UnsupportedMongoAggregationExecutor();

  @override
  Future<List<Map<String, Object?>>> execute(
    String collection,
    List<Map<String, Object?>> pipeline,
    DatabaseClient client,
  ) => throw UnsupportedOperationException('Aggregation is not supported by this MongoTemplate: inject a MongoAggregationExecutor');
}
