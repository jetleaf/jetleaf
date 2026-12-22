// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_mongo_criteria}
/// Fluent builder for MongoDB **filter documents**.
///
/// It produces the same BSON shape as `MongoDialect.buildFilterDocument`:
/// equality is a bare `{ field: value }`, operator tests nest under the field
/// (`{ age: { $gte: 18 } }`), conjunctions stay flat (sibling keys are an
/// implicit `AND`), and disjunctions are wrapped in `{ $or: [ ... ] }`.
///
/// The builder is mutable: every method adds a condition and returns `this`,
/// so calls chain. Call [build] to obtain an independent copy of the filter.
///
/// ### Usage Example
/// ```dart
/// final filter = MongoCriteria()
///   .eq('status', 'active')
///   .gte('age', 18)
///   .inList('role', ['admin', 'editor'])
///   .build();
/// // { status: 'active', age: { $gte: 18 }, role: { $in: ['admin', 'editor'] } }
/// ```
///
/// ### Contract and invariants
/// - Conditions on the same field merge into one operator document; a second
///   scalar equality on the same field replaces the first, matching the
///   dialect's "later value wins" rule.
/// - [build] never returns the internal map, so callers cannot mutate the
///   builder through the result.
/// - The builder is not thread-safe; confine one instance to one operation.
///
/// ### See Also
/// - `MongoDialect`
/// - `MongoUpdate`
/// - `MongoAggregation`
/// {@endtemplate}
abstract interface class MongoCriteria {
  /// {@template jetleaf_mongo_criteria_class}
  /// Reflective [Class] handle for [MongoCriteria].
  ///
  /// It identifies the contract to the JetLeaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<MongoCriteria> CLASS = Class<MongoCriteria>(null, PackageNames.DATA);

  /// Creates an empty criteria backed by [DefaultMongoCriteria].
  ///
  /// {@macro jetleaf_default_mongo_criteria_constructor}
  factory MongoCriteria() = DefaultMongoCriteria;

  /// {@template jetleaf_mongo_criteria_eq}
  /// Adds an equality test: `{ field: value }`.
  ///
  /// A `null` value renders `{ field: null }`, which in MongoDB also matches
  /// documents where the field is missing. Use [isNotNull] for an explicit
  /// non-null test.
  /// {@endtemplate}
  MongoCriteria eq(String field, Object? value);

  /// {@template jetleaf_mongo_criteria_ne}
  /// Adds an inequality test: `{ field: { $ne: value } }`.
  ///
  /// Matches documents where [field] is not equal to [value]. A missing field
  /// also matches, because MongoDB treats it as not equal; combine with
  /// [exists] when the field must be present.
  ///
  /// ### Parameters
  /// - [field]: the field path to test.
  /// - [value]: the value to exclude.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [eq]
  /// - [isNotNull]
  /// {@endtemplate}
  MongoCriteria ne(String field, Object? value);

  /// {@template jetleaf_mongo_criteria_gt}
  /// Adds a greater-than test: `{ field: { $gt: value } }`.
  ///
  /// MongoDB compares by BSON type order, so values of different types rarely
  /// match; compare numbers with numbers and strings with strings.
  ///
  /// ### Parameters
  /// - [field]: the field path to test.
  /// - [value]: the exclusive lower bound.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [gte]
  /// - [between]
  /// {@endtemplate}
  MongoCriteria gt(String field, Object? value);

  /// {@template jetleaf_mongo_criteria_gte}
  /// Adds a greater-than-or-equal test: `{ field: { $gte: value } }`.
  ///
  /// The bound is inclusive, so a document whose field equals [value] matches.
  ///
  /// ### Parameters
  /// - [field]: the field path to test.
  /// - [value]: the inclusive lower bound.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [gt]
  /// - [between]
  /// {@endtemplate}
  MongoCriteria gte(String field, Object? value);

  /// {@template jetleaf_mongo_criteria_lt}
  /// Adds a less-than test: `{ field: { $lt: value } }`.
  ///
  /// MongoDB compares by BSON type order, so values of different types rarely
  /// match; compare numbers with numbers and strings with strings.
  ///
  /// ### Parameters
  /// - [field]: the field path to test.
  /// - [value]: the exclusive upper bound.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [lte]
  /// - [between]
  /// {@endtemplate}
  MongoCriteria lt(String field, Object? value);

  /// {@template jetleaf_mongo_criteria_lte}
  /// Adds a less-than-or-equal test: `{ field: { $lte: value } }`.
  ///
  /// The bound is inclusive, so a document whose field equals [value] matches.
  ///
  /// ### Parameters
  /// - [field]: the field path to test.
  /// - [value]: the inclusive upper bound.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [lt]
  /// - [between]
  /// {@endtemplate}
  MongoCriteria lte(String field, Object? value);

  /// {@template jetleaf_mongo_criteria_between}
  /// Adds an inclusive range: `{ field: { $gte: lower, $lte: upper } }`.
  ///
  /// Both bounds are included. The two comparisons are stored under the same
  /// field, so a later call on that field merges with them instead of replacing
  /// them. If [lower] is greater than [upper] the range matches nothing.
  ///
  /// ### Parameters
  /// - [field]: the field path to test.
  /// - [lower]: inclusive lower bound.
  /// - [upper]: inclusive upper bound.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### Example
  /// ```dart
  /// MongoCriteria().between('age', 18, 65).build();
  /// // { age: { $gte: 18, $lte: 65 } }
  /// ```
  ///
  /// ### See Also
  /// - [gte]
  /// - [lte]
  /// {@endtemplate}
  MongoCriteria between(String field, Object? lower, Object? upper);

  /// {@template jetleaf_mongo_criteria_in_list}
  /// Adds a membership test: `{ field: { $in: values } }`.
  ///
  /// [values] is materialized into a fixed-length list immediately, so later
  /// changes to the iterable are not observed. For an array field, MongoDB
  /// matches when any element equals any of [values].
  ///
  /// ### Parameters
  /// - [field]: the field path to test.
  /// - [values]: the accepted values.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [notIn]
  /// {@endtemplate}
  MongoCriteria inList(String field, Iterable<Object?> values);

  /// {@template jetleaf_mongo_criteria_not_in}
  /// Adds a non-membership test: `{ field: { $nin: values } }`.
  ///
  /// [values] is materialized into a fixed-length list immediately. Matches
  /// documents whose field is absent or equals none of [values].
  ///
  /// ### Parameters
  /// - [field]: the field path to test.
  /// - [values]: the rejected values.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [inList]
  /// {@endtemplate}
  MongoCriteria notIn(String field, Iterable<Object?> values);

  /// {@template jetleaf_mongo_criteria_exists}
  /// Tests field presence: `{ field: { $exists: true } }`, or `false` to
  /// require the field to be absent.
  ///
  /// ### Parameters
  /// - [field]: the field path to test.
  /// - [exists]: `true` (the default) requires the field to be present,
  ///   `false` requires it to be missing.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [isNull]
  /// {@endtemplate}
  MongoCriteria exists(String field, [bool exists = true]);

  /// {@template jetleaf_mongo_criteria_regex}
  /// Adds a regular-expression test.
  ///
  /// [options] is the MongoDB regex option string (`i`, `m`, `s`, `x`), or
  /// `null` for the default options.
  /// {@endtemplate}
  MongoCriteria regex(String field, String pattern, {String? options});

  /// {@template jetleaf_mongo_criteria_contains}
  /// Adds an unanchored, escaped substring test.
  ///
  /// The [value] is matched literally: regex metacharacters are escaped and
  /// no `%`/`_` wildcard expansion is performed.
  /// {@endtemplate}
  MongoCriteria contains(String field, String value, {bool ignoreCase = false});

  /// {@template jetleaf_mongo_criteria_starts_with}
  /// Adds a prefix test anchored at the start of the field value.
  ///
  /// The [value] is matched literally and the pattern is escaped.
  /// {@endtemplate}
  MongoCriteria startsWith(String field, String value, {bool ignoreCase = false});

  /// {@template jetleaf_mongo_criteria_ends_with}
  /// Adds a suffix test anchored at the end of the field value.
  ///
  /// The [value] is matched literally and the pattern is escaped.
  /// {@endtemplate}
  MongoCriteria endsWith(String field, String value, {bool ignoreCase = false});

  /// {@template jetleaf_mongo_criteria_is_null}
  /// Tests for a null value: `{ field: null }`.
  ///
  /// In MongoDB this also matches documents where [field] is missing. Unlike
  /// [eq], it replaces any condition already stored for [field] with a plain
  /// `null`.
  ///
  /// ### Parameters
  /// - [field]: the field path to test.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [isNotNull]
  /// - [exists]
  /// {@endtemplate}
  MongoCriteria isNull(String field);

  /// {@template jetleaf_mongo_criteria_is_not_null}
  /// Tests for a non-null value: `{ field: { $ne: null } }`.
  ///
  /// Documents where [field] is missing are excluded as well, because MongoDB
  /// treats a missing field as null for this operator.
  ///
  /// ### Parameters
  /// - [field]: the field path to test.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [isNull]
  /// - [ne]
  /// {@endtemplate}
  MongoCriteria isNotNull(String field);

  /// {@template jetleaf_mongo_criteria_and}
  /// Conjoins this criteria with [other].
  ///
  /// The two filter documents are merged into one, keeping the document flat
  /// where possible. When the same field appears in both, operator maps are
  /// unioned; otherwise the later value wins, mirroring `MongoDialect`.
  /// {@endtemplate}
  MongoCriteria and(MongoCriteria other);

  /// {@template jetleaf_mongo_criteria_or}
  /// Disjoins this criteria with [other], producing `{ $or: [ ... ] }`.
  ///
  /// Repeated calls append to the existing `$or` clause list rather than
  /// nesting a new one.
  /// {@endtemplate}
  MongoCriteria or(MongoCriteria other);

  /// {@template jetleaf_mongo_criteria_raw}
  /// Merges an already-shaped filter document into this criteria.
  ///
  /// It is the escape hatch for operators the fluent methods do not cover
  /// (`$elemMatch`, `$all`, `$type`, ...). No validation is performed.
  /// {@endtemplate}
  MongoCriteria raw(Map<String, Object?> filter);

  /// {@template jetleaf_mongo_criteria_build}
  /// Returns an independent copy of the filter document built so far.
  ///
  /// An empty builder yields `{}`, which matches every document.
  /// {@endtemplate}
  Map<String, Object?> build();

  /// {@template jetleaf_mongo_criteria_is_empty}
  /// Returns `true` when no condition has been added.
  ///
  /// Equivalent to `build().isEmpty`. An empty filter document matches every
  /// document.
  ///
  /// ### Returns
  /// `true` if the accumulated filter has no entries.
  /// {@endtemplate}
  bool isEmpty();
}

/// {@template jetleaf_abstract_mongo_criteria}
/// Shared implementation of [MongoCriteria].
///
/// It owns the mutable filter document and the merging rules; concrete
/// subclasses only supply identity. The merge logic is deliberately a copy of
/// the rules used by `MongoDialect`, so a fluent filter and a dialect-rendered
/// filter describe the same query.
/// {@endtemplate}
abstract class AbstractMongoCriteria with EqualsAndHashCode implements MongoCriteria {
  /// {@template jetleaf_abstract_mongo_criteria_class}
  /// Reflective [Class] handle for [AbstractMongoCriteria].
  ///
  /// It identifies the base implementation to the JetLeaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<AbstractMongoCriteria> CLASS = Class<AbstractMongoCriteria>(null, PackageNames.DATA);

  /// {@template jetleaf_abstract_mongo_criteria_filter}
  /// The filter document accumulated by the fluent methods.
  ///
  /// It is private so the only way to observe it is [build], which copies it.
  /// Values are stored as given and merged in place.
  /// {@endtemplate}
  final Map<String, Object?> _filter = <String, Object?>{};

  /// {@template jetleaf_abstract_mongo_criteria_constructor}
  /// Creates an empty criteria for a concrete subclass.
  ///
  /// Initializes the filter document to an empty, mutable map. The class keeps
  /// no other state, so every inherited condition method is usable immediately
  /// after construction.
  ///
  /// ### See Also
  /// - [DefaultMongoCriteria]
  /// {@endtemplate}
  AbstractMongoCriteria();

  @override
  MongoCriteria eq(String field, Object? value) {
    final existing = _filter[field];
    if (_filter.containsKey(field) && existing is Map<String, Object?>) {
      existing['\$eq'] = value;
    } else {
      _filter[field] = value;
    }
    return this;
  }

  @override
  MongoCriteria ne(String field, Object? value) => _operator(field, '\$ne', value);

  @override
  MongoCriteria gt(String field, Object? value) => _operator(field, '\$gt', value);

  @override
  MongoCriteria gte(String field, Object? value) => _operator(field, '\$gte', value);

  @override
  MongoCriteria lt(String field, Object? value) => _operator(field, '\$lt', value);

  @override
  MongoCriteria lte(String field, Object? value) => _operator(field, '\$lte', value);

  @override
  MongoCriteria between(String field, Object? lower, Object? upper) {
    _operator(field, '\$gte', lower);
    return _operator(field, '\$lte', upper);
  }

  @override
  MongoCriteria inList(String field, Iterable<Object?> values) =>
      _operator(field, '\$in', values.toList(growable: false));

  @override
  MongoCriteria notIn(String field, Iterable<Object?> values) =>
      _operator(field, '\$nin', values.toList(growable: false));

  @override
  MongoCriteria exists(String field, [bool exists = true]) => _operator(field, '\$exists', exists);

  @override
  MongoCriteria regex(String field, String pattern, {String? options}) {
    final condition = <String, Object?>{'\$regex': pattern};
    if (options != null) {
      condition['\$options'] = options;
    }
    return _setCondition(field, condition);
  }

  @override
  MongoCriteria contains(String field, String value, {bool ignoreCase = false}) =>
      regex(field, RegExp.escape(value), options: ignoreCase ? 'i' : null);

  @override
  MongoCriteria startsWith(String field, String value, {bool ignoreCase = false}) =>
      regex(field, '^${RegExp.escape(value)}', options: ignoreCase ? 'i' : null);

  @override
  MongoCriteria endsWith(String field, String value, {bool ignoreCase = false}) =>
      regex(field, '${RegExp.escape(value)}\$', options: ignoreCase ? 'i' : null);

  @override
  MongoCriteria isNull(String field) {
    _filter[field] = null;
    return this;
  }

  @override
  MongoCriteria isNotNull(String field) => _operator(field, '\$ne', null);

  @override
  MongoCriteria and(MongoCriteria other) {
    final merged = _mergeAnd([_filter, other.build()]);
    _filter
      ..clear()
      ..addAll(merged);
    return this;
  }

  @override
  MongoCriteria or(MongoCriteria other) {
    final clauses = <Map<String, Object?>>[];
    final existingOr = _filter.remove('\$or');
    if (existingOr is List) {
      for (final clause in existingOr) {
        if (clause is Map<String, Object?>) {
          clauses.add(clause);
        } else if (clause is Map) {
          clauses.add(Map<String, Object?>.from(clause));
        }
      }
    }

    final remaining = Map<String, Object?>.from(_filter);
    _filter.clear();
    if (remaining.isNotEmpty) {
      clauses.add(remaining);
    }

    clauses.add(other.build());
    _filter['\$or'] = clauses;
    return this;
  }

  @override
  MongoCriteria raw(Map<String, Object?> filter) {
    final merged = _mergeAnd([_filter, filter]);
    _filter
      ..clear()
      ..addAll(merged);
    return this;
  }

  @override
  Map<String, Object?> build() => _copyMap(_filter);

  @override
  bool isEmpty() => _filter.isEmpty;

  /// {@template jetleaf_abstract_mongo_criteria_operator}
  /// Adds [operator] for [field] with [value], creating the operator document
  /// on first use.
  ///
  /// When the field already holds a scalar, that scalar is preserved as an
  /// explicit `$eq` alongside the new operator. When it already holds an
  /// operator document, the new operator is merged into it, replacing an
  /// earlier value for the same operator.
  ///
  /// ### Parameters
  /// - [field]: the field path.
  /// - [operator]: the MongoDB operator, including the leading `$`.
  /// - [value]: the operator argument.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  /// {@endtemplate}
  MongoCriteria _operator(String field, String operator, Object? value) {
    final existing = _filter[field];
    if (!_filter.containsKey(field) || existing is! Map<String, Object?>) {
      final condition = <String, Object?>{};
      if (_filter.containsKey(field)) {
        condition['\$eq'] = existing;
      }
      condition[operator] = value;
      _filter[field] = condition;
      return this;
    }

    existing[operator] = value;
    return this;
  }

  /// {@template jetleaf_abstract_mongo_criteria_set_condition}
  /// Sets a whole condition document for [field], merging with an existing
  /// operator document when there is one.
  ///
  /// If the field already holds an operator map, [condition] entries are added
  /// to it (same keys replaced); otherwise the condition is copied in as the
  /// field value, replacing any scalar.
  ///
  /// ### Parameters
  /// - [field]: the field path.
  /// - [condition]: the operator document to store.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  /// {@endtemplate}
  MongoCriteria _setCondition(String field, Map<String, Object?> condition) {
    final existing = _filter[field];
    if (_filter.containsKey(field) && existing is Map<String, Object?>) {
      existing.addAll(condition);
    } else {
      _filter[field] = Map<String, Object?>.from(condition);
    }
    return this;
  }

  /// {@template jetleaf_abstract_mongo_criteria_merge_and}
  /// Merges several filter documents into one, mirroring `MongoDialect`.
  ///
  /// Sibling keys combine with an implicit `AND`. Repeated keys are merged by
  /// [_mergeValues]: operator maps are unioned, anything else keeps the later
  /// value.
  /// {@endtemplate}
  Map<String, Object?> _mergeAnd(List<Map<String, Object?>> filters) {
    final merged = <String, Object?>{};
    for (final filter in filters) {
      for (final entry in filter.entries) {
        if (!merged.containsKey(entry.key)) {
          merged[entry.key] = _copyValue(entry.value);
          continue;
        }

        final existing = merged[entry.key];
        final incoming = entry.value;

        if (existing is Map && incoming is Map) {
          merged[entry.key] = _mergeValues(existing, incoming);
          continue;
        }

        if (existing == incoming) {
          continue;
        }

        // Two incompatible conditions on the same key cannot be flattened:
        // `{a: null}` AND `{a: 5}` must match nothing, not `{a: 5}`.
        merged.remove(entry.key);
        final clauses = <Map<String, Object?>>[];
        final previousAnd = merged.remove('\$and');
        if (previousAnd is List) {
          for (final clause in previousAnd) {
            if (clause is Map<String, Object?>) {
              clauses.add(clause);
            } else if (clause is Map) {
              clauses.add(Map<String, Object?>.from(clause));
            }
          }
        }
        clauses
          ..add({entry.key: existing})
          ..add({entry.key: incoming});
        merged['\$and'] = clauses;
      }
    }
    return merged;
  }

  /// {@template jetleaf_abstract_mongo_criteria_merge_values}
  /// Combines two values stored under the same filter key.
  ///
  /// Two maps are merged recursively; any other pair keeps [right].
  /// {@endtemplate}
  Object? _mergeValues(Object? left, Object? right) {
    if (left is Map<String, Object?> && right is Map<String, Object?>) {
      final out = Map<String, Object?>.from(left);
      for (final entry in right.entries) {
        out[entry.key] = out.containsKey(entry.key)
          ? _mergeValues(out[entry.key], entry.value)
          : _copyValue(entry.value);
      }
      return out;
    }
    return _copyValue(right);
  }

  /// {@template jetleaf_abstract_mongo_criteria_copy_map}
  /// Returns a shallow copy of [source] with map and list values copied one
  /// level deep.
  ///
  /// Keys are preserved and each value passes through [_copyValue], so the
  /// result shares no mutable container with [source] at the first level.
  ///
  /// ### Parameters
  /// - [source]: the filter document to copy.
  ///
  /// ### Returns
  /// A new mutable map.
  /// {@endtemplate}
  Map<String, Object?> _copyMap(Map<String, Object?> source) {
    final copy = <String, Object?>{};
    for (final entry in source.entries) {
      copy[entry.key] = _copyValue(entry.value);
    }
    return copy;
  }

  /// {@template jetleaf_abstract_mongo_criteria_copy_value}
  /// Copies a map or list value one level deep; other values are returned as
  /// is.
  ///
  /// Maps become new `Map<String, Object?>` instances and lists become new
  /// lists. Nested containers below the first level are still shared with the
  /// source.
  ///
  /// ### Parameters
  /// - [value]: the value to copy; may be `null`.
  ///
  /// ### Returns
  /// A copy for maps and lists, [value] itself otherwise.
  /// {@endtemplate}
  Object? _copyValue(Object? value) {
    if (value is Map<String, Object?>) {
      return Map<String, Object?>.from(value);
    }
    if (value is Map) {
      return Map<String, Object?>.from(value);
    }
    if (value is List) {
      return List<Object?>.from(value);
    }
    return value;
  }

  @override
  List<Object?> equalizedProperties() => [_filter.toString()];
}

/// {@template jetleaf_default_mongo_criteria}
/// Default [MongoCriteria] implementation.
///
/// It adds no behavior over [AbstractMongoCriteria]; it exists so the
/// interface can be instantiated through its factory and so drivers can
/// substitute their own criteria type.
/// {@endtemplate}
final class DefaultMongoCriteria extends AbstractMongoCriteria {
  /// {@template jetleaf_default_mongo_criteria_class}
  /// Reflective [Class] handle for [DefaultMongoCriteria].
  ///
  /// It identifies the implementation to the JetLeaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<DefaultMongoCriteria> CLASS = Class<DefaultMongoCriteria>(null, PackageNames.DATA);

  /// {@template jetleaf_default_mongo_criteria_constructor}
  /// Creates an empty filter document.
  ///
  /// The instance starts with no conditions. Add them with the fluent methods
  /// inherited from [AbstractMongoCriteria] and read the result with [build].
  /// It adds no behavior over the base class; it exists so [MongoCriteria] can
  /// be instantiated through its factory and so drivers can substitute their
  /// own criteria type.
  ///
  /// ### Example
  /// ```dart
  /// final filter = DefaultMongoCriteria().eq('status', 'active').build();
  /// ```
  ///
  /// ### See Also
  /// - [MongoCriteria]
  /// - [AbstractMongoCriteria]
  /// {@endtemplate}
  DefaultMongoCriteria();
}