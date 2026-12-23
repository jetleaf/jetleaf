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

// example/main.dart
//
// Run with:
//   MONGO_URI=mongodb://localhost:27017 MONGO_DB=jetleaf_example \
//     dart run example/main.dart

import 'dart:io';

import 'package:jetleaf_data_mongo_driver/mongo.dart';
import 'package:mongo_dart/mongo_dart.dart';

Future<void> main() async {
  final uri = Platform.environment['MONGO_URI'];
  final databaseName = Platform.environment['MONGO_DB'];

  if (uri == null || uri.trim().isEmpty) {
    stdout.writeln('No MongoDB connection configured.');
    stdout.writeln('Set MONGO_URI (and optionally MONGO_DB) and run again:');
    stdout.writeln(
      '  MONGO_URI=mongodb://localhost:27017 MONGO_DB=jetleaf_example \\',
    );
    stdout.writeln('    dart run example/main.dart');
    return;
  }

  const collection = 'jetleaf_driver_example';
  final config = MongoConnectionConfig(
    uri: uri,
    databaseName: databaseName,
  );

  stdout.writeln('Connecting to ${config.resolveUri()}');
  final database = await Db.create(config.resolveUri());
  await database.open();
  final client = MongoDatabaseClient(database);

  try {
    final inserted = await client.insertDocument(collection, {
      'name': 'Ada Lovelace',
      'role': 'engineer',
      'createdAt': DateTime.now().toUtc(),
    });
    final id = inserted['_id'];
    stdout.writeln('Inserted: $inserted');

    final found = await client.findDocuments(
      collection,
      {'_id': id},
      sort: {'createdAt': -1},
      limit: 1,
    );
    stdout.writeln('Found ${found.length}: $found');

    final updated = await client.updateDocuments(
      collection,
      {'_id': id},
      {
        r'$set': {'role': 'mathematician'},
      },
    );
    stdout.writeln('Updated $updated document(s)');

    final count = await client.countDocuments(collection, {'_id': id});
    stdout.writeln('Count for id: $count');

    final deleted = await client.deleteDocuments(collection, {'_id': id});
    stdout.writeln('Deleted $deleted document(s)');
  } on Object catch (error, stackTrace) {
    stderr.writeln('MongoDB round-trip failed: $error');
    stderr.writeln(stackTrace);
    exitCode = 1;
  } finally {
    await client.close();
  }
}
