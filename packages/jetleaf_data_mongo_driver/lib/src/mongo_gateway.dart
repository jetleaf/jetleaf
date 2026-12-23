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

import 'package:meta/meta.dart';
import 'package:mongo_dart/mongo_dart.dart';

/// {@template jetleaf_mongo_driver_collection_gateway}
/// Narrow seam over one `mongo_dart` collection.
///
/// `MongoDatabaseClient` depends on this interface instead of `DbCollection`
/// so the document-operation behaviour (filter, sort, limit and skip
/// forwarding, count mapping and write-result mapping) can be tested without a
/// MongoDB server. [MongoDartCollection] is the production implementation.
///
/// All values are already in the driver's Dart representation: filters and
/// updates are plain maps, and returned documents are materialized copies.
///
/// ### Contract and invariants
/// - Implementations forward the arguments unchanged; validation belongs to
///   the caller.
/// - Returned documents are owned by the caller and are not live cursor
///   handles.
/// - Errors are allowed to escape raw; `MongoDatabaseClient` translates them.
///
/// ### See Also
/// - [MongoDartCollection]
/// - [MongoConnectionGateway]
/// {@endtemplate}
@internal
abstract interface class MongoCollectionGateway {
  /// {@template jetleaf_mongo_driver_collection_gateway_insert_one}
  /// Inserts [document] and returns the persisted form, including any
  /// generated `_id`.
  /// {@endtemplate}
  Future<Map<String, Object?>> insertOne(Map<String, Object?> document);

  /// {@template jetleaf_mongo_driver_collection_gateway_update_many}
  /// Applies [update] to every document matching [filter] and returns the
  /// number of documents actually modified.
  /// {@endtemplate}
  Future<int> updateMany(Map<String, Object?> filter, Map<String, Object?> update);

  /// {@template jetleaf_mongo_driver_collection_gateway_delete_many}
  /// Deletes every document matching [filter] and returns the number removed.
  /// {@endtemplate}
  Future<int> deleteMany(Map<String, Object?> filter);

  /// {@template jetleaf_mongo_driver_collection_gateway_find}
  /// Returns documents matching [filter], optionally ordered by [sort],
  /// capped by [limit] and offset by [skip].
  ///
  /// ### Parameters
  /// - [filter]: the match document; an empty map matches everything.
  /// - [sort]: optional `{ field: 1 | -1 }` ordering.
  /// - [limit]: optional maximum number of documents.
  /// - [skip]: optional number of matches to discard first.
  ///
  /// ### Returns
  /// The matching documents in server order; empty when nothing matches.
  /// {@endtemplate}
  Future<List<Map<String, Object?>>> find(
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  });

  /// {@template jetleaf_mongo_driver_collection_gateway_count}
  /// Counts documents matching [filter] without materializing them.
  /// {@endtemplate}
  Future<int> count(Map<String, Object?> filter);
}

/// {@template jetleaf_mongo_driver_connection_gateway}
/// Narrow seam over an open `mongo_dart` database.
///
/// It exposes only the lifecycle and collection access that
/// `MongoDatabaseClient` needs, which lets tests substitute a fake for the
/// network connection. [MongoDartConnection] wraps a real `Db`.
///
/// ### Contract and invariants
/// - [open] and [close] are idempotent at the caller's level; the underlying
///   `Db` tolerates a repeated close.
/// - [collection] never opens a connection by itself; the database must be
///   open before an operation runs.
/// - [isConnected] is a synchronous snapshot of the driver state.
///
/// ### See Also
/// - [MongoDartConnection]
/// - [MongoCollectionGateway]
/// {@endtemplate}
@internal
abstract interface class MongoConnectionGateway {
  /// {@template jetleaf_mongo_driver_connection_gateway_open}
  /// Opens the physical connection.
  ///
  /// ### Throws
  /// The driver's error when the server cannot be reached or authentication
  /// fails; `MongoDatabaseClient` translates it at its boundary.
  /// {@endtemplate}
  Future<void> open();

  /// {@template jetleaf_mongo_driver_connection_gateway_close}
  /// Closes the physical connection and releases its sockets.
  /// {@endtemplate}
  Future<void> close();

  /// {@template jetleaf_mongo_driver_connection_gateway_is_connected}
  /// Reports whether the driver believes the connection is open.
  /// {@endtemplate}
  bool isConnected();

  /// {@template jetleaf_mongo_driver_connection_gateway_ping}
  /// Sends a cheap command to confirm the server answers.
  ///
  /// Used by `MongoDatabaseClient.isValid`.
  /// {@endtemplate}
  Future<void> ping();

  /// {@template jetleaf_mongo_driver_connection_gateway_collection}
  /// Returns the gateway for [name], creating a lightweight handle if needed.
  /// {@endtemplate}
  MongoCollectionGateway collection(String name);
}

/// {@template jetleaf_mongo_driver_mongo_dart_connection}
/// [MongoConnectionGateway] backed by a real `mongo_dart` `Db`.
///
/// It holds the `Db` supplied by the connection factory and forwards the
/// lifecycle calls directly. It adds no state of its own, so several instances
/// wrapping the same `Db` would share that connection; the factory opens one
/// database per client.
///
/// ### See Also
/// - [MongoConnectionGateway]
/// - [MongoDartCollection]
/// {@endtemplate}
@internal
final class MongoDartConnection implements MongoConnectionGateway {
  /// {@template jetleaf_mongo_driver_mongo_dart_connection_database}
  /// The wrapped `mongo_dart` database.
  ///
  /// It must already be open (or be opened through [open]) before document
  /// operations run. `MongoDatabaseClient` never reopens it.
  /// {@endtemplate}
  final Db _database;

  /// {@template jetleaf_mongo_driver_mongo_dart_connection_constructor}
  /// Wraps [database].
  ///
  /// ### Parameters
  /// - [database]: the `mongo_dart` handle to forward to.
  /// {@endtemplate}
  MongoDartConnection(this._database);

  @override
  Future<void> open() => _database.open();

  @override
  Future<void> close() => _database.close();

  @override
  bool isConnected() => _database.isConnected;

  @override
  Future<void> ping() async {
    await _database.isMaster();
  }

  @override
  MongoCollectionGateway collection(String name) => MongoDartCollection(_database.collection(name));
}

/// {@template jetleaf_mongo_driver_mongo_dart_collection}
/// [MongoCollectionGateway] backed by a real `mongo_dart` `DbCollection`.
///
/// It maps the driver's modern write and read operations onto the small
/// gateway contract: `insertOne` for inserts, `updateMany` with
/// `nModified`, `deleteMany` with `nRemoved`, `modernFind` with sort, limit and
/// skip, and `count`. Results from the driver are copied into plain Dart maps
/// so callers never hold a live cursor document.
///
/// ### Contract and invariants
/// - It requires a MongoDB server that supports `OP_MSG` (3.6 or newer),
///   because the write helpers and `modernFind` do.
/// - It does not validate filters or paging; `MongoDatabaseClient` does.
///
/// ### See Also
/// - [MongoCollectionGateway]
/// - [MongoDartConnection]
/// {@endtemplate}
@internal
final class MongoDartCollection implements MongoCollectionGateway {
  /// {@template jetleaf_mongo_driver_mongo_dart_collection_collection}
  /// The wrapped `mongo_dart` collection.
  ///
  /// It belongs to an open database and is only valid while that database is
  /// open.
  /// {@endtemplate}
  final DbCollection _collection;

  /// {@template jetleaf_mongo_driver_mongo_dart_collection_constructor}
  /// Wraps [collection].
  ///
  /// ### Parameters
  /// - [collection]: the `mongo_dart` collection handle to forward to.
  /// {@endtemplate}
  MongoDartCollection(this._collection);

  @override
  Future<Map<String, Object?>> insertOne(Map<String, Object?> document) async {
    final result = await _collection.insertOne(Map<String, dynamic>.from(document));
    final stored = result.document ?? document;
    return Map<String, Object?>.from(stored);
  }

  @override
  Future<int> updateMany(Map<String, Object?> filter, Map<String, Object?> update) async {
    final result = await _collection.updateMany(filter, update);
    return result.nModified;
  }

  @override
  Future<int> deleteMany(Map<String, Object?> filter) async {
    final result = await _collection.deleteMany(filter);
    return result.nRemoved;
  }

  @override
  Future<List<Map<String, Object?>>> find(
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) async {
    final stream = _collection.modernFind(
      filter: Map<String, dynamic>.from(filter),
      sort: sort == null ? null : Map<String, Object>.from(sort),
      limit: limit,
      skip: skip,
    );

    return stream
        .map((document) => Map<String, Object?>.from(document))
        .toList();
  }

  @override
  Future<int> count(Map<String, Object?> filter) => _collection.count(filter);
}
