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

// test/mongo_connection_config_test.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data_mongo_driver/mongo.dart';
import 'package:test/test.dart';

void main() {
  group('MongoConnectionConfig', () {
    test('exposes the provided settings', () {
      final config = MongoConnectionConfig(
        uri: '  mongodb://localhost:27017  ',
        databaseName: ' shop ',
        poolSize: 4,
        connectTimeout: const Duration(seconds: 5),
        authSource: ' admin ',
      );

      expect(config.getUri(), 'mongodb://localhost:27017');
      expect(config.getDatabaseName(), 'shop');
      expect(config.getPoolSize(), 4);
      expect(config.getConnectTimeout(), const Duration(seconds: 5));
      expect(config.getAuthSource(), 'admin');
    });

    test('normalizes blank optional values to null', () {
      final config = MongoConnectionConfig(
        uri: 'mongodb://localhost:27017',
        databaseName: '   ',
        authSource: '',
      );

      expect(config.getDatabaseName(), isNull);
      expect(config.getAuthSource(), isNull);
    });

    test('equal settings produce equal values with equal hash codes', () {
      final left = MongoConnectionConfig(
        uri: 'mongodb://localhost:27017',
        databaseName: 'shop',
        poolSize: 3,
      );
      final right = MongoConnectionConfig(
        uri: 'mongodb://localhost:27017',
        databaseName: 'shop',
        poolSize: 3,
      );

      expect(left, equals(right));
      expect(left.hashCode, right.hashCode);
    });

    test('a changed setting breaks equality', () {
      final base = MongoConnectionConfig(uri: 'mongodb://localhost:27017');
      final changed = base.copyWith(poolSize: 9);

      expect(changed, isNot(equals(base)));
      expect(base.getPoolSize(), 10, reason: 'the receiver is unchanged');
      expect(changed.getPoolSize(), 9);
    });

    test('rejects an empty URI', () {
      expect(
        () => MongoConnectionConfig(uri: '   '),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects a non-MongoDB scheme', () {
      expect(
        () => MongoConnectionConfig(uri: 'http://localhost:27017'),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects a non-positive pool size and timeout', () {
      expect(
        () => MongoConnectionConfig(uri: 'mongodb://localhost', poolSize: 0),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => MongoConnectionConfig(
          uri: 'mongodb://localhost',
          connectTimeout: Duration.zero,
        ),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects a database name containing a slash', () {
      expect(
        () => MongoConnectionConfig(
          uri: 'mongodb://localhost',
          databaseName: 'a/b',
        ),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });

  group('MongoConnectionConfig.resolveUri', () {
    test('returns the original URI when there is nothing to override', () {
      final config = MongoConnectionConfig(
        uri: 'mongodb://h1:27017,h2:27017/db?retryWrites=true',
      );

      expect(
        config.resolveUri(),
        'mongodb://h1:27017,h2:27017/db?retryWrites=true',
      );
    });

    test('adds a database to a URI without a path', () {
      final config = MongoConnectionConfig(
        uri: 'mongodb://localhost:27017',
        databaseName: 'shop',
      );

      expect(config.resolveUri(), 'mongodb://localhost:27017/shop');
    });

    test('replaces an existing database path', () {
      final config = MongoConnectionConfig(
        uri: 'mongodb://localhost:27017/old',
        databaseName: 'shop',
      );

      expect(config.resolveUri(), 'mongodb://localhost:27017/shop');
    });

    test('keeps a multi-host authority intact', () {
      final config = MongoConnectionConfig(
        uri: 'mongodb://user:pass@h1:27017,h2:27017/db',
        databaseName: 'shop',
      );

      expect(
        config.resolveUri(),
        'mongodb://user:pass@h1:27017,h2:27017/shop',
      );
    });

    test('appends authSource while preserving other options', () {
      final config = MongoConnectionConfig(
        uri: 'mongodb://localhost:27017/db?retryWrites=true',
        authSource: 'admin',
      );

      expect(
        config.resolveUri(),
        'mongodb://localhost:27017/db?retryWrites=true&authSource=admin',
      );
    });

    test('replaces an existing authSource', () {
      final config = MongoConnectionConfig(
        uri: 'mongodb://localhost:27017/db?authSource=old&w=majority',
        authSource: 'new',
      );

      expect(
        config.resolveUri(),
        'mongodb://localhost:27017/db?authSource=new&w=majority',
      );
    });

    test('supports mongodb+srv URIs', () {
      final config = MongoConnectionConfig(
        uri: 'mongodb+srv://cluster.example.com?retryWrites=true',
        databaseName: 'shop',
        authSource: 'admin',
      );

      expect(
        config.resolveUri(),
        'mongodb+srv://cluster.example.com/shop?retryWrites=true&authSource=admin',
      );
    });

    test('encodes the authSource value', () {
      final config = MongoConnectionConfig(
        uri: 'mongodb://localhost:27017',
        authSource: 'admin db',
      );

      expect(config.resolveUri(), 'mongodb://localhost:27017?authSource=admin+db');
    });
  });
}
