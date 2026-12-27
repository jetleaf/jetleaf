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

// test/support/fake_mongo_gateway.dart
//
// Recording fakes for the driver seam. They capture every forwarded argument
// and serve canned results, so document-operation tests need no MongoDB server.

import 'package:jetleaf_data_mongo_driver/src/mongo_gateway.dart';
import 'package:mongo_dart/mongo_dart.dart';

/// One method invocation recorded by a fake.
final class RecordedCall {
  /// The gateway method name.
  final String method;

  /// The named arguments the client forwarded.
  final Map<String, Object?> arguments;

  const RecordedCall(this.method, this.arguments);

  @override
  String toString() => 'RecordedCall($method, $arguments)';
}

/// A [MongoCollectionGateway] that records calls and returns canned results.
final class FakeMongoCollection implements MongoCollectionGateway {
  final List<RecordedCall> calls = [];
  final List<Map<String, Object?>> inserted = [];

  Map<String, Object?>? nextInsertResult;
  int updateCount = 0;
  int deleteCount = 0;
  int countResult = 0;
  List<Map<String, Object?>> findResult = const [];

  @override
  Future<Map<String, Object?>> insertOne(Map<String, Object?> document) async {
    calls.add(RecordedCall('insertOne', {'document': document}));
    final stored = nextInsertResult ?? {...document, '_id': 'fake-id'};
    inserted.add(stored);
    return stored;
  }

  @override
  Future<int> updateMany(
    Map<String, Object?> filter,
    Map<String, Object?> update,
  ) async {
    calls.add(RecordedCall('updateMany', {'filter': filter, 'update': update}));
    return updateCount;
  }

  @override
  Future<int> deleteMany(Map<String, Object?> filter) async {
    calls.add(RecordedCall('deleteMany', {'filter': filter}));
    return deleteCount;
  }

  @override
  Future<List<Map<String, Object?>>> find(
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) async {
    calls.add(
      RecordedCall('find', {
        'filter': filter,
        'sort': sort,
        'limit': limit,
        'skip': skip,
      }),
    );
    return findResult;
  }

  @override
  Future<int> count(Map<String, Object?> filter) async {
    calls.add(RecordedCall('count', {'filter': filter}));
    return countResult;
  }
}

/// A [MongoConnectionGateway] backed by [FakeMongoCollection]s.
final class FakeMongoConnection implements MongoConnectionGateway {
  final Map<String, FakeMongoCollection> collections = {};

  bool opened = false;
  bool closed = false;
  bool connected = true;
  bool pingFails = false;
  int pingCount = 0;

  /// Returns (and creates on first use) the fake collection named [name].
  FakeMongoCollection collectionFor(String name) =>
      collections.putIfAbsent(name, FakeMongoCollection.new);

  @override
  MongoCollectionGateway collection(String name) => collectionFor(name);

  @override
  Future<void> open() async => opened = true;

  @override
  Future<void> close() async => closed = true;

  @override
  bool isConnected() => connected;

  @override
  Future<void> ping() async {
    pingCount++;
    if (pingFails) {
      throw MongoDartError('connection refused', mongoCode: 6);
    }
  }
}
