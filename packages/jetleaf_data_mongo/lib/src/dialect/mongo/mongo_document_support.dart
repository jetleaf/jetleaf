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
import 'package:meta/meta.dart';

/// Reads a dotted [path] from [document].
///
/// Each segment addresses either a map key or a list index, so `items.0.name`
/// walks into the first element of an `items` array. A missing segment, an
/// out-of-range index or a scalar in the middle of the path yields `null`; use
/// [hasDocumentPath] when a stored `null` must be distinguished from a missing
/// field.
///
/// ### Parameters
/// - [document]: the document to read from.
/// - [path]: the dotted field path.
///
/// ### Returns
/// The resolved value, or `null` when any segment is missing.
@internal
Object? readDocumentPath(Map<String, Object?> document, String path) {
  Object? current = document;
  for (final segment in path.split('.')) {
    if (current is Map) {
      current = current[segment];
    } else if (current is List) {
      final index = int.tryParse(segment);
      if (index == null || index < 0 || index >= current.length) return null;
      current = current[index];
    } else {
      return null;
    }
  }
  return current;
}

/// Reports whether every segment of [path] exists in [document].
///
/// Unlike [readDocumentPath], a field explicitly stored as `null` still counts
/// as present, which is what MongoDB's `$exists` operator needs.
///
/// ### Parameters
/// - [document]: the document to inspect.
/// - [path]: the dotted field path.
///
/// ### Returns
/// `true` when every segment resolves, even if the final value is `null`.
@internal
bool hasDocumentPath(Map<String, Object?> document, String path) {
  Object? current = document;
  for (final segment in path.split('.')) {
    if (current is Map) {
      if (!current.containsKey(segment)) return false;
      current = current[segment];
    } else if (current is List) {
      final index = int.tryParse(segment);
      if (index == null || index < 0 || index >= current.length) return false;
      current = current[index];
    } else {
      return false;
    }
  }
  return true;
}

/// Writes [value] at a dotted [path] in [document], creating intermediate maps.
///
/// Existing map segments are reused; a non-map segment is replaced by a new
/// map. List indexes are not supported for writes, matching the subset of the
/// MongoDB update language this package models.
///
/// ### Parameters
/// - [document]: the document to mutate.
/// - [path]: the dotted field path.
/// - [value]: the value to store.
@internal
void writeDocumentPath(Map<String, Object?> document, String path, Object? value) {
  final segments = path.split('.');
  var target = document;
  for (var index = 0; index < segments.length - 1; index++) {
    final next = target[segments[index]];
    if (next is Map<String, Object?>) {
      target = next;
    } else if (next is Map) {
      final copy = Map<String, Object?>.from(next);
      target[segments[index]] = copy;
      target = copy;
    } else {
      final created = <String, Object?>{};
      target[segments[index]] = created;
      target = created;
    }
  }
  target[segments.last] = value;
}

/// Removes the value at a dotted [path] from [document], if present.
///
/// Missing paths are ignored. Intermediate segments must already be maps; the
/// removal never creates or converts containers.
///
/// ### Parameters
/// - [document]: the document to mutate.
/// - [path]: the dotted field path.
@internal
void removeDocumentPath(Map<String, Object?> document, String path) {
  final segments = path.split('.');
  var current = document;
  for (var index = 0; index < segments.length - 1; index++) {
    final next = current[segments[index]];
    if (next is! Map<String, Object?>) return;
    current = next;
  }
  current.remove(segments.last);
}

/// Orders two document values for sorting and comparison operators.
///
/// `null` sorts first, numbers and [DateTime] compare naturally, booleans order
/// `false` before `true`, and every other pair falls back to comparing string
/// forms. This is deliberately not BSON's type ordering.
///
/// ### Parameters
/// - [left]: the first value.
/// - [right]: the second value.
///
/// ### Returns
/// A negative number when [left] sorts first, `0` when equal and a positive
/// number otherwise.
@internal
int compareDocumentValues(Object? left, Object? right) {
  if (left == right) return 0;
  if (left == null) return -1;
  if (right == null) return 1;
  if (left is num && right is num) return left.compareTo(right);
  if (left is DateTime && right is DateTime) return left.compareTo(right);
  if (left is bool && right is bool) return left == right ? 0 : (left ? 1 : -1);
  return left.toString().compareTo(right.toString());
}

/// Reports whether [document] satisfies every entry of [filter].
///
/// It implements the offline subset of the MongoDB query language:
///
/// - top-level `$and`, `$or`, `$nor` and dotted field paths;
/// - equality (including "array contains"), `$eq`, `$ne`, `$gt`, `$gte`,
///   `$lt`, `$lte`, `$in`, `$nin`, `$exists`, `$regex`/`$options`, `$not`,
///   `$all`, `$size` and `$elemMatch`.
///
/// Unknown operators throw [UnsupportedOperationException] instead of silently
/// matching.
///
/// ### Parameters
/// - [document]: the candidate document.
/// - [filter]: the query document; an empty map matches everything.
///
/// ### Returns
/// `true` when the document matches.
///
/// ### Throws
/// [IllegalArgumentException] when a logical operator is not given a list of
/// clause documents, or an operator operand has the wrong type.
/// [UnsupportedOperationException] for an unknown query operator.
@internal
bool documentMatchesFilter(Map<String, Object?> document, Map<String, Object?> filter) {
  for (final entry in filter.entries) {
    final condition = entry.value;
    switch (entry.key) {
      case r'$and':
        if (!_clauses(r'$and', condition).every((clause) => documentMatchesFilter(document, clause))) {
          return false;
        }
      case r'$or':
        if (!_clauses(r'$or', condition).any((clause) => documentMatchesFilter(document, clause))) {
          return false;
        }
      case r'$nor':
        if (_clauses(r'$nor', condition).any((clause) => documentMatchesFilter(document, clause))) {
          return false;
        }
      default:
        if (!_matchesField(document, entry.key, condition)) return false;
    }
  }
  return true;
}

/// Applies every operator of [update] to [document] in place.
///
/// Supported operators are `$set`, `$setOnInsert` (a no-op because this layer
/// never upserts), `$unset`, `$inc`, `$mul`, `$min`, `$max`, `$rename`,
/// `$currentDate`, `$push` (with `$each`), `$addToSet` (with `$each`), `$pull`,
/// `$pullAll` and `$pop`.
///
/// ### Parameters
/// - [document]: the document to mutate.
/// - [update]: the update document.
///
/// ### Throws
/// [IllegalArgumentException] when [update] is empty or an operator operand is
/// malformed.
/// [UnsupportedOperationException] for an unknown update operator.
@internal
void applyDocumentUpdate(Map<String, Object?> document, Map<String, Object?> update) {
  if (update.isEmpty) {
    throw IllegalArgumentException('update: must not be empty');
  }

  for (final entry in update.entries) {
    final operator = entry.key;
    final fields = _fields(entry.value, operator);

    switch (operator) {
      case r'$set':
        fields.forEach((field, value) => writeDocumentPath(document, field, value));
      case r'$setOnInsert':
        // This layer never upserts, so the operator has nothing to apply.
        break;
      case r'$unset':
        for (final field in fields.keys) {
          removeDocumentPath(document, field);
        }
      case r'$inc':
        fields.forEach((field, value) {
          final current = readDocumentPath(document, field);
          final base = current == null ? 0 : _number(current, '\$inc "$field"');
          writeDocumentPath(document, field, base + _number(value, '\$inc "$field"'));
        });
      case r'$mul':
        fields.forEach((field, value) {
          final current = readDocumentPath(document, field);
          final base = current == null ? 0 : _number(current, '\$mul "$field"');
          writeDocumentPath(document, field, base * _number(value, '\$mul "$field"'));
        });
      case r'$min':
        fields.forEach((field, value) {
          final current = readDocumentPath(document, field);
          if (current == null || compareDocumentValues(value, current) < 0) {
            writeDocumentPath(document, field, value);
          }
        });
      case r'$max':
        fields.forEach((field, value) {
          final current = readDocumentPath(document, field);
          if (current == null || compareDocumentValues(value, current) > 0) {
            writeDocumentPath(document, field, value);
          }
        });
      case r'$rename':
        fields.forEach((field, value) {
          if (value is! String) {
            throw IllegalArgumentException('\$rename: expected a field name (got $value)');
          }
          if (!hasDocumentPath(document, field)) return;
          final current = readDocumentPath(document, field);
          removeDocumentPath(document, field);
          writeDocumentPath(document, value, current);
        });
      case r'$currentDate':
        for (final field in fields.keys) {
          writeDocumentPath(document, field, DateTime.now().toUtc());
        }
      case r'$push':
        fields.forEach((field, value) {
          final current = readDocumentPath(document, field);
          final list = current is List ? List<Object?>.from(current) : <Object?>[];
          if (value is Map && value.containsKey(r'$each')) {
            list.addAll(_list(value[r'$each'], '\$push \$each'));
          } else {
            list.add(value);
          }
          writeDocumentPath(document, field, list);
        });
      case r'$addToSet':
        fields.forEach((field, value) {
          final current = readDocumentPath(document, field);
          final list = current is List ? List<Object?>.from(current) : <Object?>[];
          final candidates = value is Map && value.containsKey(r'$each')
              ? _list(value[r'$each'], '\$addToSet \$each')
              : <Object?>[value];
          for (final candidate in candidates) {
            if (!list.contains(candidate)) list.add(candidate);
          }
          writeDocumentPath(document, field, list);
        });
      case r'$pull':
        fields.forEach((field, value) {
          final current = readDocumentPath(document, field);
          if (current is! List) return;
          writeDocumentPath(document, field, [
            for (final item in current)
              if (!_pullMatches(item, value)) item,
          ]);
        });
      case r'$pullAll':
        fields.forEach((field, value) {
          final current = readDocumentPath(document, field);
          if (current is! List) return;
          final removed = _list(value, '\$pullAll').toSet();
          writeDocumentPath(document, field, [
            for (final item in current)
              if (!removed.contains(item)) item,
          ]);
        });
      case r'$pop':
        fields.forEach((field, value) {
          final current = readDocumentPath(document, field);
          if (current is! List || current.isEmpty) return;
          final list = List<Object?>.from(current);
          if (value == -1) {
            list.removeAt(0);
          } else {
            list.removeLast();
          }
          writeDocumentPath(document, field, list);
        });
      default:
        throw UnsupportedOperationException(
          'The document layer does not support the update operator "$operator".',
        );
    }
  }
}

/// Returns a sorted copy of [documents] ordered by [sort].
///
/// [sort] entries are applied in order, so the first key is the primary order
/// and later keys break ties. A direction of `-1` sorts descending; any other
/// value sorts ascending.
///
/// ### Parameters
/// - [documents]: the documents to order; they are not mutated.
/// - [sort]: the `{ field: 1 | -1 }` specification. An empty map keeps order.
///
/// ### Returns
/// A new list with the documents in sorted order.
@internal
List<Map<String, Object?>> sortDocuments(
  List<Map<String, Object?>> documents,
  Map<String, Object?> sort,
) {
  if (sort.isEmpty) return List<Map<String, Object?>>.of(documents);

  final sorted = List<Map<String, Object?>>.of(documents);
  sorted.sort((left, right) {
    for (final entry in sort.entries) {
      final direction = entry.value == -1 ? -1 : 1;
      final comparison = compareDocumentValues(
        readDocumentPath(left, entry.key),
        readDocumentPath(right, entry.key),
      );
      if (comparison != 0) return direction * comparison;
    }
    return 0;
  });
  return sorted;
}

/// Normalizes an `$and`/`$or`/`$nor` operand into a list of clause documents.
List<Map<String, Object?>> _clauses(String operator, Object? value) {
  if (value is! List) {
    throw IllegalArgumentException('$operator: expected a list of clauses (got $value)');
  }

  final clauses = <Map<String, Object?>>[];
  for (final clause in value) {
    if (clause is! Map) {
      throw IllegalArgumentException('$operator: every clause must be a document (got $clause)');
    }
    clauses.add(Map<String, Object?>.from(clause));
  }
  return clauses;
}

/// Matches one field condition against the value at [path].
bool _matchesField(Map<String, Object?> document, String path, Object? condition) =>
    _matchesCondition(readDocumentPath(document, path), hasDocumentPath(document, path), condition);

/// Matches [condition] against a resolved [actual] value.
bool _matchesCondition(Object? actual, bool present, Object? condition) {
  if (condition is Map) {
    final regex = condition[r'$regex'];
    if (regex != null) {
      if (actual is! String) return false;
      final options = condition[r'$options']?.toString() ?? '';
      final pattern = RegExp(
        regex.toString(),
        caseSensitive: !options.contains('i'),
        multiLine: options.contains('m'),
      );
      if (!pattern.hasMatch(actual)) return false;
    }

    for (final entry in condition.entries) {
      if (entry.key == r'$regex' || entry.key == r'$options') continue;
      if (!_matchesOperator(actual, present, entry.key, entry.value)) return false;
    }
    return true;
  }

  return _equals(actual, condition);
}

/// Applies one query operator to a resolved value.
bool _matchesOperator(Object? actual, bool present, String operator, Object? expected) {
  switch (operator) {
    case r'$eq':
      return _equals(actual, expected);
    case r'$ne':
      return !_equals(actual, expected);
    case r'$gt':
      return compareDocumentValues(actual, expected) > 0;
    case r'$gte':
      return compareDocumentValues(actual, expected) >= 0;
    case r'$lt':
      return compareDocumentValues(actual, expected) < 0;
    case r'$lte':
      return compareDocumentValues(actual, expected) <= 0;
    case r'$in':
      return _list(expected, operator).any((value) => _equals(actual, value));
    case r'$nin':
      return !_list(expected, operator).any((value) => _equals(actual, value));
    case r'$exists':
      if (expected is! bool) {
        throw IllegalArgumentException('\$exists: expected a bool (got $expected)');
      }
      return present == expected;
    case r'$not':
      return !_matchesCondition(actual, present, expected);
    case r'$all':
      if (actual is! List) return false;
      return _list(expected, operator).every(actual.contains);
    case r'$size':
      return actual is List && actual.length == expected;
    case r'$elemMatch':
      if (actual is! List || expected is! Map) return false;
      final filter = Map<String, Object?>.from(expected);
      return actual.any((item) => item is Map && documentMatchesFilter(Map<String, Object?>.from(item), filter));
    default:
      throw UnsupportedOperationException('The document layer does not support the query operator "$operator".');
  }
}

/// Equality with MongoDB's "array contains" rule for array fields.
bool _equals(Object? actual, Object? expected) {
  if (actual is List) return actual.contains(expected);
  return actual == expected;
}

/// Validates that [value] is a list operand.
List<Object?> _list(Object? value, String operator) {
  if (value is List) return value;
  throw IllegalArgumentException('$operator: expected a list (got $value)');
}

/// Normalizes an update operator operand into a field document.
Map<String, Object?> _fields(Object? value, String operator) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) return Map<String, Object?>.from(value);
  throw IllegalArgumentException('$operator: expected a field document (got $value)');
}

/// Reads [value] as a number or reports which operator failed.
num _number(Object? value, String context) {
  if (value is num) return value;
  throw IllegalArgumentException('$context: expected a number (got $value)');
}

/// Decides whether a `$pull` operand removes [item].
bool _pullMatches(Object? item, Object? value) {
  if (value is Map && item is Map) {
    return documentMatchesFilter(Map<String, Object?>.from(item), Map<String, Object?>.from(value));
  }
  return item == value;
}
