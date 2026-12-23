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

import './postgrest_filter.dart';
import './postgrest_sort.dart';

/// {@template jetleaf_postgrest_filter_encoder}
/// Translates Jetleaf document filters and sorts into PostgREST clauses.
///
/// The document contract matches records with a plain map: a key is a field
/// and its value is the expected value. PostgREST instead uses
/// `column=operator.operand` parameters. This encoder bridges the two and is
/// the single place where the mapping is defined, so the database client, the
/// gateway and tests agree.
///
/// ### Supported filter shapes
/// | Input | PostgREST |
/// | --- | --- |
/// | `'name': 'Ada'` | `name=eq.Ada` |
/// | `'age': null` | `age=is.null` |
/// | `'tags': ['a', 'b']` | `tags=in.(a,b)` |
/// | `'age': {'$gte': 18}` | `age=gte.18` |
/// | `'age': {'$not': {'$eq': 5}}` | `age=not.eq.5` |
/// | `'name': {'$ilike': '%ada%'}` | `name=ilike.%ada%` |
///
/// A map value may hold several operators, producing one clause per operator.
/// Operator names are case-insensitive and may be written with or without the
/// leading `$`; the friendly aliases `$contains`, `$containedBy`, `$overlaps`,
/// `$regex`, `$iregex` and `$search` map to their PostgREST spelling.
///
/// ### Contract and invariants
/// - Encoding is pure: it performs no I/O and keeps the input map unchanged.
/// - Entry order follows the input map's iteration order.
/// - An empty field name, an empty operator map or an unknown operator throws
///   [IllegalArgumentException].
///
/// ### Example
/// ```dart
/// const encoder = PostgrestFilterEncoder();
/// final filters = encoder.encode({'age': {r'$gte': 18}});
/// print(filters.single.toQueryValue()); // gte.18
/// ```
///
/// ### See Also
/// - [PostgrestFilter]
/// - [PostgrestSort]
/// {@endtemplate}
final class PostgrestFilterEncoder {
  /// {@template jetleaf_postgrest_filter_encoder_constructor}
  /// Creates the encoder.
  ///
  /// It is stateless, so a single `const` instance can be shared.
  /// {@endtemplate}
  const PostgrestFilterEncoder();

  /// {@template jetleaf_postgrest_filter_encoder_operators}
  /// Friendly operator aliases to PostgREST operators.
  ///
  /// Keys are lower-case names without the leading `$`; values are the
  /// operators understood by PostgREST's filter syntax.
  /// {@endtemplate}
  static const Map<String, String> _operators = {
    'eq': 'eq',
    'neq': 'neq',
    'ne': 'neq',
    'gt': 'gt',
    'gte': 'gte',
    'lt': 'lt',
    'lte': 'lte',
    'like': 'like',
    'ilike': 'ilike',
    'in': 'in',
    'nin': 'not.in',
    'is': 'is',
    'contains': 'cs',
    'containedby': 'cd',
    'overlaps': 'ov',
    'regex': 'match',
    'iregex': 'imatch',
    'search': 'fts',
    'match': 'match',
    'imatch': 'imatch',
    'fts': 'fts',
  };

  /// {@template jetleaf_postgrest_filter_encoder_encode}
  /// Encodes a document [filter] into ordered PostgREST clauses.
  ///
  /// ### Parameters
  /// - [filter]: field-to-value criteria. An empty map produces no clauses,
  ///   which PostgREST treats as "all rows".
  ///
  /// ### Returns
  /// The clauses in input order; several clauses may target one column.
  ///
  /// ### Throws
  /// [IllegalArgumentException] for a blank field name, an empty operator
  /// document or an unknown operator.
  /// {@endtemplate}
  List<PostgrestFilter> encode(Map<String, Object?> filter) {
    final clauses = <PostgrestFilter>[];
    for (final entry in filter.entries) {
      final column = entry.key.trim();
      if (column.isEmpty) {
        throw IllegalArgumentException('A document filter field must not be empty');
      }
      _encodeValue(column, entry.value, clauses);
    }
    return clauses;
  }

  /// {@template jetleaf_postgrest_filter_encoder_encode_to_query_parameters}
  /// Encodes [filter] as `column=operator.operand` entries.
  ///
  /// A list is returned instead of a map because one column may carry several
  /// operators, which PostgREST expresses as repeated parameters.
  ///
  /// ### Parameters
  /// - [filter]: field-to-value criteria.
  ///
  /// ### Returns
  /// One entry per clause, in [encode] order.
  ///
  /// ### Throws
  /// [IllegalArgumentException] for the same inputs as [encode].
  /// {@endtemplate}
  List<MapEntry<String, String>> encodeToQueryParameters(
    Map<String, Object?> filter,
  ) => [for (final clause in encode(filter)) clause.toQueryParameter()];

  /// {@template jetleaf_postgrest_filter_encoder_encode_sort}
  /// Encodes a document [sort] map into PostgREST order clauses.
  ///
  /// ### Parameters
  /// - [sort]: field-to-direction markers. A value may be:
  ///   - a positive number or `true` for ascending, a negative number or
  ///     `false` for descending;
  ///   - `'asc'`/`'ascending'` or `'desc'`/`'descending'`;
  ///   - a map with `direction` (same forms) and an optional boolean
  ///     `nullsFirst`.
  ///
  /// ### Returns
  /// One [PostgrestSort] per entry, in input order.
  ///
  /// ### Throws
  /// [IllegalArgumentException] for a blank column, a zero number, a null
  /// marker or an unrecognized direction.
  /// {@endtemplate}
  List<PostgrestSort> encodeSort(Map<String, Object?> sort) {
    final clauses = <PostgrestSort>[];
    for (final entry in sort.entries) {
      final column = entry.key.trim();
      if (column.isEmpty) {
        throw IllegalArgumentException('A sort field must not be empty');
      }

      var marker = entry.value;
      var nullsFirst = false;
      if (marker is Map) {
        final document = marker;
        nullsFirst = document['nullsFirst'] == true || document[r'$nullsFirst'] == true;
        marker = document['direction'] ?? document[r'$direction'];
      }

      clauses.add(
        PostgrestSort(
          column,
          ascending: _isAscending(column, marker),
          nullsFirst: nullsFirst,
        ),
      );
    }
    return clauses;
  }

  /// Encodes one filter value, which may be scalar, list or operator document.
  void _encodeValue(
    String column,
    Object? value,
    List<PostgrestFilter> clauses,
  ) {
    if (value is Map) {
      if (value.isEmpty) {
        throw IllegalArgumentException('The filter for "$column" has an empty operator document');
      }
      for (final entry in value.entries) {
        final operator = _normalizeOperator(entry.key.toString());
        final operand = entry.value;
        if (operator == 'not') {
          if (operand is! Map || operand.isEmpty) {
            throw IllegalArgumentException('The not operator on "$column" needs a non-empty operator document');
          }
          for (final inner in operand.entries) {
            clauses.add(
              PostgrestFilter(
                column,
                'not.${_normalizeOperator(inner.key.toString())}',
                inner.value,
              ),
            );
          }
        } else {
          clauses.add(PostgrestFilter(column, operator, operand));
        }
      }
      return;
    }

    if (value is Iterable && value is! String) {
      clauses.add(PostgrestFilter(column, 'in', value.toList()));
      return;
    }

    if (value == null) {
      clauses.add(PostgrestFilter(column, 'is', null));
      return;
    }

    clauses.add(PostgrestFilter(column, 'eq', value));
  }

  /// Resolves an operator name or throws for an unknown one.
  String _normalizeOperator(String raw) {
    final key = raw.trim().replaceFirst(RegExp(r'^\$'), '').toLowerCase();
    if (key == 'not') return 'not';
    final operator = _operators[key];
    if (operator == null) {
      throw IllegalArgumentException('Unknown document filter operator "$raw". Supported: ${_operators.keys.join(', ')}, not');
    }
    return operator;
  }

  /// Interprets a sort marker as ascending or descending.
  bool _isAscending(String column, Object? marker) {
    if (marker is num) {
      if (marker > 0) return true;
      if (marker < 0) return false;
      throw IllegalArgumentException('A sort direction for "$column" must not be zero');
    }
    if (marker is bool) return marker;
    if (marker is String) {
      final normalized = marker.trim().toLowerCase();
      if (normalized == 'asc' || normalized == 'ascending') return true;
      if (normalized == 'desc' || normalized == 'descending') return false;
    }
    throw IllegalArgumentException('Unrecognized sort direction for "$column": $marker');
  }
}
