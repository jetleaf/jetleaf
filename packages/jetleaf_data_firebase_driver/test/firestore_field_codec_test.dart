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

import 'dart:typed_data';

import 'package:googleapis/firestore/v1.dart' show LatLng, Value;
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data_firebase_driver/firestore.dart';
import 'package:test/test.dart';

void main() {
  const codec = FirestoreFieldCodec();

  group('FirestoreFieldCodec round trip', () {
    test('encodes and decodes every supported scalar', () {
      final timestamp = DateTime.utc(2026, 1, 2, 3, 4, 5, 6, 7);
      final fields = {
        'nothing': null,
        'flag': true,
        'count': 42,
        'negative': -7,
        'ratio': 1.5,
        'label': 'Ada',
        'at': timestamp,
        'bytes': Uint8List.fromList([1, 2, 3]),
      };

      final encoded = codec.encodeFields(fields);

      expect(encoded['nothing']!.nullValue, 'NULL_VALUE');
      expect(encoded['flag']!.booleanValue, isTrue);
      expect(encoded['count']!.integerValue, '42');
      expect(encoded['negative']!.integerValue, '-7');
      expect(encoded['ratio']!.doubleValue, 1.5);
      expect(encoded['label']!.stringValue, 'Ada');
      expect(encoded['at']!.timestampValue, timestamp.toIso8601String());
      expect(encoded['bytes']!.bytesValue, isNotEmpty);

      final decoded = codec.decodeFields(encoded);
      expect(decoded['nothing'], isNull);
      expect(decoded['flag'], isTrue);
      expect(decoded['count'], 42);
      expect(decoded['negative'], -7);
      expect(decoded['ratio'], 1.5);
      expect(decoded['label'], 'Ada');
      expect(decoded['at'], timestamp);
      expect(decoded['bytes'], Uint8List.fromList([1, 2, 3]));
    });

    test('round trips nested maps and lists', () {
      final value = {
        'user': {
          'name': 'Ada',
          'tags': ['math', 'engine'],
          'address': {'city': 'London', 'zip': 12345},
        },
        'matrix': [
          [1, 2],
          [3, 4],
        ],
        'empty': <Object?>[],
        'emptyMap': <String, Object?>{},
      };

      final decoded = codec.decodeFields(codec.encodeFields(value));

      expect(decoded, value);
    });

    test('uses arrayValue for lists and mapValue for maps', () {
      final encoded = codec.encodeValue({
        'list': [1, 'two'],
      });

      expect(encoded.mapValue, isNotNull);
      expect(
        encoded.mapValue!.fields!['list']!.arrayValue!.values,
        hasLength(2),
      );
    });

    test('normalizes timestamps to UTC on decode', () {
      final local = DateTime.parse('2026-05-06T12:00:00+02:00');
      final decoded = codec.decodeValue(codec.encodeValue(local));

      expect(decoded, isA<DateTime>());
      expect((decoded as DateTime).isUtc, isTrue);
      expect(decoded, local.toUtc());
    });
  });

  group('FirestoreFieldCodec errors', () {
    test('rejects unsupported Dart values', () {
      expect(
        () => codec.encodeValue(Duration(seconds: 1)),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => codec.encodeValue(Object()),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects non-string map keys', () {
      expect(
        () => codec.encodeValue({1: 'one'}),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects empty field names', () {
      expect(
        () => codec.encodeFields({'': 1}),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects an empty Firestore value', () {
      expect(
        () => codec.decodeValue(Value()),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects a value with two tagged fields', () {
      expect(
        () => codec.decodeValue(Value(stringValue: 'a', integerValue: '1')),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects an unparsable integer', () {
      expect(
        () => codec.decodeValue(Value(integerValue: 'not-a-number')),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects an unparsable timestamp', () {
      expect(
        () => codec.decodeValue(Value(timestampValue: 'yesterday')),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects unsupported Firestore representations', () {
      expect(
        () => codec.decodeValue(
          Value(geoPointValue: LatLng(latitude: 1, longitude: 2)),
        ),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });
}
