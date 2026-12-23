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

// test/mongo_exception_translator_test.dart

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo_driver/src/mongo_exception_translator.dart';
import 'package:mongo_dart/mongo_dart.dart';
import 'package:test/test.dart';

void main() {
  const translator = MongoExceptionTranslator();

  group('MongoExceptionTranslator', () {
    test('supports MongoDartError only', () {
      expect(translator.supports(MongoDartError('boom')), isTrue);
      expect(translator.supports(StateError('boom')), isFalse);
    });

    test('returns an existing DataAccessException unchanged', () {
      final original = DataAccessException('already translated');

      expect(translator.translate(original), same(original));
    });

    test('maps duplicate-key errors to DuplicateKeyException', () {
      final error = MongoDartError(
        'E11000 duplicate key error collection: shop.users',
        mongoCode: 11000,
      );

      expect(translator.translate(error), isA<DuplicateKeyException>());
    });

    test('maps timeout errors to QueryTimeoutException', () {
      final error = MongoDartError('operation timed out', mongoCode: 50);

      expect(translator.translate(error), isA<QueryTimeoutException>());
    });

    test('maps connection errors to DataAccessResourceFailureException', () {
      final error = MongoDartError('connection reset by peer');

      expect(
        translator.translate(error),
        isA<DataAccessResourceFailureException>(),
      );
    });

    test('maps unknown Mongo errors to DataAccessException', () {
      final error = MongoDartError('something else', mongoCode: 9999);

      final translated = translator.translate(error);

      expect(translated, isA<DataAccessException>());
      expect(translated, isNot(isA<DuplicateKeyException>()));
      expect(translated.cause, same(error));
    });

    test('delegates non-Mongo errors to the default translator', () {
      final translated = translator.translate(StateError('unexpected'));

      expect(translated, isA<DataAccessException>());
    });
  });
}
