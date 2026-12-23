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

// test/postgrest/postgrest_filter_encoder_test.dart
//
// Offline tests for the Jetleaf document filter to PostgREST clause mapping.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data_supabase/postgrest.dart';
import 'package:test/test.dart';

void main() {
  const encoder = PostgrestFilterEncoder();

  group('PostgrestFilterEncoder.encode', () {
    test('maps a plain value to eq', () {
      final clause = encoder.encode({'name': 'Ada'}).single;

      expect(clause.column, 'name');
      expect(clause.operator, 'eq');
      expect(clause.toQueryValue(), 'eq.Ada');
    });

    test('maps null to is.null', () {
      expect(
        encoder.encode({'deleted_at': null}).single.toQueryValue(),
        'is.null',
      );
    });

    test('maps a list without an operator to in', () {
      expect(
        encoder
            .encode({
              'id': [1, 2, 3],
            })
            .single
            .toQueryValue(),
        'in.(1,2,3)',
      );
    });

    test('maps operator documents', () {
      expect(
        encoder
            .encode({
              'age': {r'$gte': 18},
            })
            .single
            .toQueryValue(),
        'gte.18',
      );
      expect(
        encoder
            .encode({
              'name': {r'$ilike': '%ada%'},
            })
            .single
            .toQueryValue(),
        'ilike.%ada%',
      );
      expect(
        encoder
            .encode({
              'tags': {
                r'$in': ['a', 'b'],
              },
            })
            .single
            .toQueryValue(),
        'in.(a,b)',
      );
      expect(
        encoder
            .encode({
              'tags': {
                r'$nin': ['a'],
              },
            })
            .single
            .toQueryValue(),
        'not.in.(a)',
      );
    });

    test('maps not documents', () {
      expect(
        encoder
            .encode({
              'age': {
                r'$not': {r'$eq': 5},
              },
            })
            .single
            .toQueryValue(),
        'not.eq.5',
      );
    });

    test('quotes list items that contain separators', () {
      expect(
        encoder
            .encode({
              'tags': {
                r'$in': ['a,b', 'c'],
              },
            })
            .single
            .toQueryValue(),
        'in.("a,b",c)',
      );
    });

    test('keeps several operators on one column in order', () {
      final clauses = encoder.encode({
        'age': {r'$gt': 1, r'$lt': 5},
      });

      expect(clauses.map((clause) => clause.toQueryValue()), ['gt.1', 'lt.5']);
    });

    test('exposes the same clauses as query parameter entries', () {
      final entries = encoder.encodeToQueryParameters({
        'done': false,
        'age': {r'$gte': 18},
      });

      expect(entries.map((entry) => entry.key), ['done', 'age']);
      expect(entries.map((entry) => entry.value), ['eq.false', 'gte.18']);
    });

    test('rejects an unknown operator', () {
      expect(
        () => encoder.encode({
          'age': {
            r'$between': [1, 5],
          },
        }),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects a blank field and an empty operator document', () {
      expect(
        () => encoder.encode({' ': 1}),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => encoder.encode({'age': <String, Object?>{}}),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });

  group('PostgrestFilterEncoder.encodeSort', () {
    test('maps numeric and boolean markers', () {
      final sorts = encoder.encodeSort({'age': -1, 'name': 1, 'active': true});

      expect(sorts.map((sort) => sort.toQueryValue()), [
        'age.desc.nullslast',
        'name.asc.nullslast',
        'active.asc.nullslast',
      ]);
    });

    test('accepts string directions and a null placement document', () {
      final sorts = encoder.encodeSort({
        'created_at': {'direction': 'desc', 'nullsFirst': true},
        'name': 'ascending',
      });

      expect(sorts.map((sort) => sort.toQueryValue()), [
        'created_at.desc.nullsfirst',
        'name.asc.nullslast',
      ]);
    });

    test('rejects zero and null directions', () {
      expect(
        () => encoder.encodeSort({'age': 0}),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => encoder.encodeSort({'age': null}),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => encoder.encodeSort({' ': 1}),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });
}
