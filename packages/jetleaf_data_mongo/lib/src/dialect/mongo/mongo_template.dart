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

import 'package:jetleaf_core/lang.dart';

import 'package:jetleaf_data/driver.dart';
import './in_memory_mongo_aggregation_executor.dart';
import './mongo_aggregation.dart';
import './mongo_aggregation_executor.dart';
import './mongo_criteria.dart';
import './mongo_update.dart';
import './tailable_document_client.dart';

/// {@template jetleaf_mongo_template}
/// High-level MongoDB operations over a [DatabaseClient].
///
/// It is the document-store counterpart of `DatabaseTemplate`: instead of SQL
/// strings it accepts the fluent [MongoCriteria], [MongoUpdate] and
/// [MongoAggregation] builders and forwards them to the client's document
/// methods ([DocumentCapableClient.insertDocument], `findDocuments`,
/// `updateDocuments`, `deleteDocuments`, `countDocuments`).
///
/// ### Usage Example
/// ```dart
/// final template = DefaultMongoTemplate(client);
/// await template.insert('users', {'name': 'Ada', 'age': 36});
/// final adults = await template.find(
///   'users',
///   MongoCriteria().gte('age', 18),
///   sort: {'age': -1},
///   limit: 10,
/// );
/// ```
///
/// ### Contract and invariants
/// - Reads and writes go through the client's document capability; a client
///   whose `supportsDocuments` is `false` will throw from those methods.
/// - Criteria are built before the call, so the template never mutates them.
/// - [aggregate] runs through a [MongoAggregationExecutor]; when none is
///   injected it uses [InMemoryMongoAggregationExecutor], which executes the
///   pipeline in Dart over the client's documents.
///
/// ### See Also
/// - [MongoCriteria]
/// - [MongoUpdate]
/// - [MongoAggregation]
/// - [MongoAggregationExecutor]
/// - [DatabaseClient]
/// {@endtemplate}
abstract interface class MongoTemplate {
  /// {@template jetleaf_mongo_template_class}
  /// Reflective [Class] handle for [MongoTemplate].
  ///
  /// It identifies the contract to the Jetleaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<MongoTemplate> CLASS = Class<MongoTemplate>(null, PackageNames.DATA);

  /// Creates a template over [client], optionally with an aggregation
  /// [executor].
  ///
  /// {@macro jetleaf_default_mongo_template_constructor}
  factory MongoTemplate(DatabaseClient client, {MongoAggregationExecutor? executor}) = DefaultMongoTemplate;

  /// {@template jetleaf_mongo_template_get_client}
  /// Returns the client this template delegates to.
  ///
  /// ### Returns
  /// The [DatabaseClient] supplied at construction; never `null`.
  ///
  /// ### See Also
  /// - [getAggregationExecutor]
  /// {@endtemplate}
  DatabaseClient getClient();

  /// {@template jetleaf_mongo_template_get_aggregation_executor}
  /// Returns the aggregation executor in use.
  ///
  /// When none was injected it is an [InMemoryMongoAggregationExecutor], so
  /// aggregation works offline by default. A driver that cannot aggregate can
  /// inject [UnsupportedMongoAggregationExecutor] explicitly, and callers can
  /// probe the returned type before calling [aggregate].
  /// {@endtemplate}
  MongoAggregationExecutor getAggregationExecutor();

  /// {@template jetleaf_mongo_template_insert}
  /// Inserts [document] into [collection] and returns the stored document.
  ///
  /// The client may add generated fields such as `_id`, so the returned map is
  /// the authoritative persisted form.
  /// {@endtemplate}
  Future<Map<String, Object?>> insert(String collection, Map<String, Object?> document);

  /// {@template jetleaf_mongo_template_find}
  /// Finds documents in [collection] matching [criteria].
  ///
  /// ### Parameters
  /// - [collection]: the target collection.
  /// - [criteria]: the filter, or `null`/an empty criteria to match all.
  /// - [sort]: optional `{ field: 1 | -1 }` ordering.
  /// - [limit]: optional maximum number of documents.
  /// - [skip]: optional number of matches to discard first.
  ///
  /// ### Returns
  /// The matching documents in server order; empty when nothing matches.
  /// {@endtemplate}
  Future<List<Map<String, Object?>>> find(
    String collection, {
    MongoCriteria? criteria,
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  });

  /// {@template jetleaf_mongo_template_find_one}
  /// Finds at most one document matching [criteria].
  ///
  /// ### Returns
  /// The first match, or `null` when nothing matches.
  /// {@endtemplate}
  Future<Map<String, Object?>?> findOne(
    String collection,
    MongoCriteria criteria, {
    Map<String, Object?>? sort,
  });

  /// {@template jetleaf_mongo_template_update}
  /// Applies [update] to every document in [collection] matching [criteria].
  ///
  /// ### Returns
  /// The number of documents modified.
  ///
  /// ### Notes
  /// [DocumentCapableClient.updateDocuments] has no single-document variant,
  /// so this always behaves like MongoDB's `updateMany`. To update one
  /// document, make the criteria select it by id.
  /// {@endtemplate}
  Future<int> update(String collection, MongoCriteria criteria, MongoUpdate update);

  /// {@template jetleaf_mongo_template_delete}
  /// Deletes every document in [collection] matching [criteria].
  ///
  /// ### Returns
  /// The number of documents deleted.
  ///
  /// ### Notes
  /// [DocumentCapableClient.deleteDocuments] has no single-document variant,
  /// so this always behaves like MongoDB's `deleteMany`. An empty criteria
  /// deletes every document in the collection.
  /// {@endtemplate}
  Future<int> delete(String collection, MongoCriteria criteria);

  /// {@template jetleaf_mongo_template_count}
  /// Counts documents in [collection] matching [criteria].
  ///
  /// [criteria] may be omitted to count the whole collection.
  /// {@endtemplate}
  Future<int> count(String collection, [MongoCriteria? criteria]);

  /// {@template jetleaf_mongo_template_distinct}
  /// Returns the distinct values of [field] among documents matching
  /// [criteria].
  ///
  /// ### Implementation and limitations
  /// [DatabaseClient] exposes no `distinct` command, so this method fetches
  /// every matching document with `findDocuments` and de-duplicates the field
  /// values in memory. That has consequences:
  /// - it transfers whole documents, not just the field, so it is expensive on
  ///   large collections;
  /// - only values with Dart value equality are de-duplicated (numbers,
  ///   strings, booleans, dates); two structurally equal maps or lists are
  ///   distinct because `Map` and `List` use identity equality;
  /// - MongoDB's own BSON equality rules are not reproduced exactly (for
  // example numeric type widening is Dart's `==`, not BSON's);
  /// - dotted [field] paths are read literally as a flat key, not traversed.
  ///
  /// Use a driver-specific aggregation executor for server-side `distinct`
  /// when those limitations matter.
  ///
  /// ### Returns
  /// The distinct values in first-seen order, including `null` when a matched
  /// document has no value for [field].
  /// {@endtemplate}
  Future<List<Object?>> distinct(String collection, String field, [MongoCriteria? criteria]);

  /// {@template jetleaf_mongo_template_aggregate}
  /// Runs [pipeline] against [collection] through the configured
  /// [MongoAggregationExecutor].
  ///
  /// The default executor is [InMemoryMongoAggregationExecutor], so the call
  /// works offline over the client's documents. Inject a driver-backed executor
  /// for server-side aggregation, or [UnsupportedMongoAggregationExecutor] to
  /// fail fast.
  ///
  /// ### Returns
  /// The aggregation output documents.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when the configured executor does not
  /// support a stage or the executor is
  /// [UnsupportedMongoAggregationExecutor].
  /// {@endtemplate}
  Future<List<Map<String, Object?>>> aggregate(String collection, MongoAggregation pipeline);

  /// {@template jetleaf_mongo_template_tail}
  /// Streams documents of [collection] through a tailable cursor.
  ///
  /// Tailable cursors stay open after the result set is exhausted and yield
  /// documents appended later. They only work on capped collections (or, with
  /// [awaitData], oplog-style streams), and only when the underlying client
  /// implements [TailableDocumentClient].
  ///
  /// ### Parameters
  /// - [collection]: the capped collection to tail.
  /// - [criteria]: optional filter, built before the call.
  /// - [awaitData]: whether the cursor blocks briefly for new data.
  /// - [maxAwaitTimeMS]: per-poll await cap in milliseconds.
  ///
  /// ### Returns
  /// A stream that stays open until the subscription is cancelled.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when the client does not implement
  /// [TailableDocumentClient]; the message names the client type and points at
  /// the [Tailable] annotation.
  ///
  /// ### See Also
  /// - [Tailable]
  /// - [TailableDocumentClient]
  /// {@endtemplate}
  Stream<Map<String, Object?>> tail(
    String collection, {
    MongoCriteria? criteria,
    bool awaitData = false,
    int? maxAwaitTimeMS,
  });
}

/// {@template jetleaf_abstract_mongo_template}
/// Shared implementation of [MongoTemplate].
///
/// It holds the [DatabaseClient] and the [MongoAggregationExecutor] and
/// implements every operation in terms of the client's document capability.
/// Concrete subclasses only supply identity.
/// {@endtemplate}
abstract class AbstractMongoTemplate with EqualsAndHashCode implements MongoTemplate {
  /// {@template jetleaf_abstract_mongo_template_class}
  /// Reflective [Class] handle for [AbstractMongoTemplate].
  ///
  /// It identifies the base implementation to the Jetleaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<AbstractMongoTemplate> CLASS = Class<AbstractMongoTemplate>(null, PackageNames.DATA);

  /// {@template jetleaf_abstract_mongo_template_client}
  /// The low-level client every operation is delegated to.
  ///
  /// It is supplied to the constructor and never replaced, so a template is
  /// bound to one client for its lifetime. It is exposed by [getClient].
  /// {@endtemplate}
  final DatabaseClient _client;

  /// {@template jetleaf_abstract_mongo_template_executor}
  /// The executor used by [aggregate].
  ///
  /// Defaults to [InMemoryMongoAggregationExecutor] when none is injected.
  /// {@endtemplate}
  final MongoAggregationExecutor _executor;

  /// {@template jetleaf_abstract_mongo_template_constructor}
  /// Creates a template over [client].
  ///
  /// ### Parameters
  /// - [client]: the document-capable client.
  /// - [executor]: optional aggregation strategy. When omitted,
  ///   [InMemoryMongoAggregationExecutor] runs pipelines in Dart; inject
  ///   [UnsupportedMongoAggregationExecutor] to reject aggregation instead.
  /// {@endtemplate}
  AbstractMongoTemplate(
    DatabaseClient client, {
    MongoAggregationExecutor? executor,
  })  : _client = client,
        _executor = executor ?? const InMemoryMongoAggregationExecutor();

  @override
  DatabaseClient getClient() => _client;

  @override
  MongoAggregationExecutor getAggregationExecutor() => _executor;

  @override
  Future<Map<String, Object?>> insert(String collection, Map<String, Object?> document) =>
      _client.insertDocument(collection, document);

  @override
  Future<List<Map<String, Object?>>> find(
    String collection, {
    MongoCriteria? criteria,
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) => _client.findDocuments(
    collection,
    criteria?.build() ?? const <String, Object?>{},
    sort: sort,
    limit: limit,
    skip: skip,
  );

  @override
  Future<Map<String, Object?>?> findOne(
    String collection,
    MongoCriteria criteria, {
    Map<String, Object?>? sort,
  }) async {
    final documents = await find(collection, criteria: criteria, sort: sort, limit: 1);
    return documents.isEmpty ? null : documents.first;
  }

  @override
  Future<int> update(String collection, MongoCriteria criteria, MongoUpdate update) =>
      _client.updateDocuments(collection, criteria.build(), update.build());

  @override
  Future<int> delete(String collection, MongoCriteria criteria) =>
      _client.deleteDocuments(collection, criteria.build());

  @override
  Future<int> count(String collection, [MongoCriteria? criteria]) =>
      _client.countDocuments(collection, criteria?.build() ?? const <String, Object?>{});

  @override
  Future<List<Object?>> distinct(String collection, String field, [MongoCriteria? criteria]) async {
    final documents = await find(collection, criteria: criteria);
    final seen = <Object?>{};
    final values = <Object?>[];
    for (final document in documents) {
      final value = document[field];
      if (seen.add(value)) {
        values.add(value);
      }
    }
    return values;
  }

  @override
  Future<List<Map<String, Object?>>> aggregate(String collection, MongoAggregation pipeline) =>
      _executor.execute(collection, pipeline.build(), _client);

  @override
  Stream<Map<String, Object?>> tail(
    String collection, {
    MongoCriteria? criteria,
    bool awaitData = false,
    int? maxAwaitTimeMS,
  }) {
    final client = _client;
    if (client is TailableDocumentClient) {
      return (client as TailableDocumentClient).tailDocuments(
        collection,
        criteria?.build() ?? const <String, Object?>{},
        awaitData: awaitData,
        maxAwaitTimeMS: maxAwaitTimeMS,
      );
    }

    throw UnsupportedOperationException(
      'Tailable queries are not supported by ${client.runtimeType}: it does not '
      'implement TailableDocumentClient. @Tailable requires a driver with '
      'tailable-cursor support on a capped collection.',
    );
  }

  @override
  List<Object?> equalizedProperties() => [_client, _executor];
}

/// {@template jetleaf_default_mongo_template}
/// Default [MongoTemplate] implementation.
///
/// It adds no behavior over [AbstractMongoTemplate]; it exists so the
/// interface can be instantiated through its factory and so applications can
/// construct it directly.
/// {@endtemplate}
final class DefaultMongoTemplate extends AbstractMongoTemplate {
  /// {@template jetleaf_default_mongo_template_class}
  /// Reflective [Class] handle for [DefaultMongoTemplate].
  ///
  /// It identifies the implementation to the Jetleaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<DefaultMongoTemplate> CLASS = Class<DefaultMongoTemplate>(null, PackageNames.DATA);

  /// {@template jetleaf_default_mongo_template_constructor}
  /// Creates a template over [client], optionally with an aggregation
  /// [executor].
  ///
  /// ### Parameters
  /// - [client]: the document-capable client every operation delegates to.
  /// - [executor]: the strategy used by [aggregate]. When omitted,
  ///   [InMemoryMongoAggregationExecutor] is installed and pipelines run in
  ///   Dart; pass [UnsupportedMongoAggregationExecutor] to make [aggregate]
  ///   throw.
  ///
  /// ### Example
  /// ```dart
  /// final template = DefaultMongoTemplate(client);
  /// ```
  ///
  /// ### See Also
  /// - [MongoTemplate]
  /// - [AbstractMongoTemplate]
  /// {@endtemplate}
  DefaultMongoTemplate(super.client, {super.executor});
}