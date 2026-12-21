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

/// {@template jetleaf_mongo_update}
/// Fluent builder for MongoDB **update documents**.
///
/// An update document is a map of update operators to field/value maps, for
/// example `{ $set: { name: 'Ada' }, $inc: { logins: 1 } }`. This builder
/// accumulates those operators so callers do not have to hand-assemble the
/// nested maps, and [build] returns an independent copy.
///
/// ### Usage Example
/// ```dart
/// final update = MongoUpdate()
///   .set('name', 'Ada')
///   .inc('logins', 1)
///   .addToSet('tags', 'math')
///   .build();
/// // { $set: { name: 'Ada' }, $inc: { logins: 1 }, $addToSet: { tags: 'math' } }
/// ```
///
/// ### Contract and invariants
/// - Repeated calls with the same operator accumulate under that operator;
///   repeated calls for the same field replace the earlier value, because
///   MongoDB stores one value per field per operator.
/// - A field may appear under several operators; MongoDB applies them in its
///   own defined order.
/// - [build] never returns the internal map.
/// - The builder is mutable and not thread-safe.
///
/// ### See Also
/// - `MongoCriteria`
/// - `MongoTemplate`
/// {@endtemplate}
abstract interface class MongoUpdate {
  /// {@template jetleaf_mongo_update_class}
  /// Reflective [Class] handle for [MongoUpdate].
  ///
  /// It identifies the contract to the JetLeaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<MongoUpdate> CLASS = Class<MongoUpdate>(null, PackageNames.DATA);

  /// Creates an empty update backed by [DefaultMongoUpdate].
  ///
  /// {@macro jetleaf_default_mongo_update_constructor}
  factory MongoUpdate() = DefaultMongoUpdate;

  /// {@template jetleaf_mongo_update_set}
  /// Sets [field] to [value] with `$set`.
  ///
  /// Creates the field when it is missing and replaces its value otherwise.
  /// Calling it twice for the same field keeps the last value.
  ///
  /// ### Parameters
  /// - [field]: the field path to write.
  /// - [value]: the new value; maps and lists are copied one level deep.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [setOnInsert]
  /// - [unset]
  /// {@endtemplate}
  MongoUpdate set(String field, Object? value);

  /// {@template jetleaf_mongo_update_set_on_insert}
  /// Sets [field] to [value] with `$setOnInsert`, applied only by an upsert
  /// that inserts a new document.
  ///
  /// On a normal update the operator has no effect. It is typically combined
  /// with [set] so that inserted documents get defaults the updated ones keep.
  ///
  /// ### Parameters
  /// - [field]: the field path to write.
  /// - [value]: the value used when a document is inserted.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [set]
  /// {@endtemplate}
  MongoUpdate setOnInsert(String field, Object? value);

  /// {@template jetleaf_mongo_update_unset}
  /// Removes [field] with `$unset`.
  ///
  /// MongoDB stores an empty string as the removal value; this builder uses
  /// `''`.
  /// {@endtemplate}
  MongoUpdate unset(String field);

  /// {@template jetleaf_mongo_update_inc}
  /// Increments [field] by [amount] with `$inc`; a negative amount decrements.
  ///
  /// The field must hold a number, or be missing: MongoDB treats a missing
  /// field as `0` and creates it with [amount]. The builder only records the
  /// operator; type mismatches surface when the server applies it.
  ///
  /// ### Parameters
  /// - [field]: the numeric field path.
  /// - [amount]: the delta to add.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [mul]
  /// {@endtemplate}
  MongoUpdate inc(String field, num amount);

  /// {@template jetleaf_mongo_update_mul}
  /// Multiplies [field] by [factor] with `$mul`.
  ///
  /// The field must hold a number, or be missing: MongoDB treats a missing
  /// field as `0` and creates it. A factor of `0` therefore zeroes the value.
  ///
  /// ### Parameters
  /// - [field]: the numeric field path.
  /// - [factor]: the multiplier.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [inc]
  /// {@endtemplate}
  MongoUpdate mul(String field, num factor);

  /// {@template jetleaf_mongo_update_min}
  /// Sets [field] to [value] with `$min` only when [value] is lower than the
  /// current value.
  ///
  /// Comparison follows MongoDB's BSON ordering, not Dart's `<`. A missing
  /// field is set to [value].
  ///
  /// ### Parameters
  /// - [field]: the field path to update.
  /// - [value]: the candidate minimum.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [max]
  /// {@endtemplate}
  MongoUpdate min(String field, Object? value);

  /// {@template jetleaf_mongo_update_max}
  /// Sets [field] to [value] with `$max` only when [value] is higher than the
  /// current value.
  ///
  /// Comparison follows MongoDB's BSON ordering, not Dart's `>`. A missing
  /// field is set to [value].
  ///
  /// ### Parameters
  /// - [field]: the field path to update.
  /// - [value]: the candidate maximum.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [min]
  /// {@endtemplate}
  MongoUpdate max(String field, Object? value);

  /// {@template jetleaf_mongo_update_rename}
  /// Renames [field] to [newName] with `$rename`.
  ///
  /// Both arguments are field paths; the value is moved and the source field is
  /// removed. MongoDB ignores the operation when the source field is missing.
  ///
  /// ### Parameters
  /// - [field]: the existing field path.
  /// - [newName]: the destination field path.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  /// {@endtemplate}
  MongoUpdate rename(String field, String newName);

  /// {@template jetleaf_mongo_update_current_date}
  /// Sets [field] to the current date with `$currentDate`.
  ///
  /// When [timestamp] is `true` the value is a BSON timestamp, otherwise a
  /// BSON date.
  /// {@endtemplate}
  MongoUpdate currentDate(String field, {bool timestamp = false});

  /// {@template jetleaf_mongo_update_push}
  /// Appends [value] to the array in [field] with `$push`.
  ///
  /// A missing field is created as a one-element array; the builder does not
  /// check that the existing value is an array. To append several values in one
  /// operation use [pushEach].
  ///
  /// ### Parameters
  /// - [field]: the array field path.
  /// - [value]: the element to append.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [pushEach]
  /// - [addToSet]
  /// {@endtemplate}
  MongoUpdate push(String field, Object? value);

  /// {@template jetleaf_mongo_update_push_each}
  /// Appends every value in [values] to the array in [field] with a
  /// `$push: { field: { $each: [...] } }` clause.
  ///
  /// [values] is materialized into a fixed-length list immediately. An empty
  /// iterable still creates the `$each` clause with an empty list, which is a
  /// no-op on the server.
  ///
  /// ### Parameters
  /// - [field]: the array field path.
  /// - [values]: the elements to append, in iteration order.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [push]
  /// - [addToSetEach]
  /// {@endtemplate}
  MongoUpdate pushEach(String field, Iterable<Object?> values);

  /// {@template jetleaf_mongo_update_add_to_set}
  /// Adds [value] to the array in [field] only when absent, with `$addToSet`.
  ///
  /// MongoDB compares the whole value for equality, so a map only counts as
  /// present when an identical map is already in the array. A missing field is
  /// created as a one-element array.
  ///
  /// ### Parameters
  /// - [field]: the array field path.
  /// - [value]: the element to add.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [addToSetEach]
  /// - [push]
  /// {@endtemplate}
  MongoUpdate addToSet(String field, Object? value);

  /// {@template jetleaf_mongo_update_add_to_set_each}
  /// Adds every value in [values] that is absent with
  /// `$addToSet: { field: { $each: [...] } }`.
  ///
  /// [values] is materialized into a fixed-length list immediately. Each
  /// element is compared with the array contents by MongoDB's equality rules.
  ///
  /// ### Parameters
  /// - [field]: the array field path.
  /// - [values]: the candidate elements, in iteration order.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [addToSet]
  /// - [pushEach]
  /// {@endtemplate}
  MongoUpdate addToSetEach(String field, Iterable<Object?> values);

  /// {@template jetleaf_mongo_update_pull}
  /// Removes matching [value] from the array in [field] with `$pull`.
  ///
  /// When [value] is a query document, every element matching the query is
  /// removed, not only elements equal to the document. Use [pullAll] to remove
  /// a list of exact values.
  ///
  /// ### Parameters
  /// - [field]: the array field path.
  /// - [value]: the element or query to remove.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [pullAll]
  /// {@endtemplate}
  MongoUpdate pull(String field, Object? value);

  /// {@template jetleaf_mongo_update_pull_all}
  /// Removes every value in [values] from the array in [field] with `$pullAll`.
  ///
  /// Each element must match exactly; use [pull] for query-based removal.
  /// [values] is materialized into a fixed-length list immediately.
  ///
  /// ### Parameters
  /// - [field]: the array field path.
  /// - [values]: the exact values to remove.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [pull]
  /// {@endtemplate}
  MongoUpdate pullAll(String field, Iterable<Object?> values);

  /// {@template jetleaf_mongo_update_pop_first}
  /// Removes the first array element in [field] with `$pop: { field: -1 }`.
  ///
  /// ### Parameters
  /// - [field]: the array field path.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [popLast]
  /// {@endtemplate}
  MongoUpdate popFirst(String field);

  /// {@template jetleaf_mongo_update_pop_last}
  /// Removes the last array element in [field] with `$pop: { field: 1 }`.
  ///
  /// ### Parameters
  /// - [field]: the array field path.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### See Also
  /// - [popFirst]
  /// {@endtemplate}
  MongoUpdate popLast(String field);

  /// {@template jetleaf_mongo_update_raw}
  /// Merges a raw `{ operator: { field: value } }` document.
  ///
  /// It is the escape hatch for operators the fluent methods do not cover,
  /// such as `$bit` or `$pull` with a query document. No validation is
  /// performed.
  /// {@endtemplate}
  MongoUpdate raw(Map<String, Map<String, Object?>> update);

  /// {@template jetleaf_mongo_update_build}
  /// Returns an independent copy of the update document built so far.
  ///
  /// An empty builder yields `{}`, which is not a valid MongoDB update on its
  /// own; callers should guard with [isEmpty].
  /// {@endtemplate}
  Map<String, Object?> build();

  /// {@template jetleaf_mongo_update_is_empty}
  /// Returns `true` when no operator has been added.
  ///
  /// Equivalent to `build().isEmpty`. An empty update document is not valid on
  /// its own, so guard on this before sending it to MongoDB.
  ///
  /// ### Returns
  /// `true` if the accumulated update has no operators.
  /// {@endtemplate}
  bool isEmpty();
}

/// {@template jetleaf_abstract_mongo_update}
/// Shared implementation of [MongoUpdate].
///
/// It owns the mutable operator document and the accumulation rules; concrete
/// subclasses only supply identity.
/// {@endtemplate}
abstract class AbstractMongoUpdate with EqualsAndHashCode implements MongoUpdate {
  /// {@template jetleaf_abstract_mongo_update_class}
  /// Reflective [Class] handle for [AbstractMongoUpdate].
  ///
  /// It identifies the base implementation to the JetLeaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<AbstractMongoUpdate> CLASS = Class<AbstractMongoUpdate>(null, PackageNames.DATA);

  /// {@template jetleaf_abstract_mongo_update_document}
  /// The operator document accumulated by the fluent methods.
  ///
  /// Each key is a MongoDB update operator and each value maps a field to its
  /// argument. It is private so [build] can hand out copies only.
  /// {@endtemplate}
  final Map<String, Map<String, Object?>> _update = <String, Map<String, Object?>>{};

  /// {@template jetleaf_abstract_mongo_update_constructor}
  /// Creates an empty update document for a concrete subclass.
  ///
  /// Initializes the operator document to an empty, mutable map. The class
  /// keeps no other state, so every inherited update method is usable
  /// immediately after construction.
  ///
  /// ### See Also
  /// - [DefaultMongoUpdate]
  /// {@endtemplate}
  AbstractMongoUpdate();

  @override
  MongoUpdate set(String field, Object? value) => _put('\$set', field, value);

  @override
  MongoUpdate setOnInsert(String field, Object? value) => _put('\$setOnInsert', field, value);

  @override
  MongoUpdate unset(String field) => _put('\$unset', field, '');

  @override
  MongoUpdate inc(String field, num amount) => _put('\$inc', field, amount);

  @override
  MongoUpdate mul(String field, num factor) => _put('\$mul', field, factor);

  @override
  MongoUpdate min(String field, Object? value) => _put('\$min', field, value);

  @override
  MongoUpdate max(String field, Object? value) => _put('\$max', field, value);

  @override
  MongoUpdate rename(String field, String newName) => _put('\$rename', field, newName);

  @override
  MongoUpdate currentDate(String field, {bool timestamp = false}) =>
      _put('\$currentDate', field, {'\$type': timestamp ? 'timestamp' : 'date'});

  @override
  MongoUpdate push(String field, Object? value) => _put('\$push', field, value);

  @override
  MongoUpdate pushEach(String field, Iterable<Object?> values) =>
      _put('\$push', field, {'\$each': values.toList(growable: false)});

  @override
  MongoUpdate addToSet(String field, Object? value) => _put('\$addToSet', field, value);

  @override
  MongoUpdate addToSetEach(String field, Iterable<Object?> values) =>
      _put('\$addToSet', field, {'\$each': values.toList(growable: false)});

  @override
  MongoUpdate pull(String field, Object? value) => _put('\$pull', field, value);

  @override
  MongoUpdate pullAll(String field, Iterable<Object?> values) =>
      _put('\$pullAll', field, values.toList(growable: false));

  @override
  MongoUpdate popFirst(String field) => _put('\$pop', field, -1);

  @override
  MongoUpdate popLast(String field) => _put('\$pop', field, 1);

  @override
  MongoUpdate raw(Map<String, Map<String, Object?>> update) {
    for (final operator in update.entries) {
      final target = _update.putIfAbsent(operator.key, () => <String, Object?>{});
      for (final field in operator.value.entries) {
        target[field.key] = _copyValue(field.value);
      }
    }
    return this;
  }

  @override
  Map<String, Object?> build() {
    final copy = <String, Object?>{};
    for (final operator in _update.entries) {
      copy[operator.key] = Map<String, Object?>.from(operator.value);
    }
    return copy;
  }

  @override
  bool isEmpty() => _update.isEmpty;

  /// {@template jetleaf_abstract_mongo_update_put}
  /// Stores [value] under `operator.field`, creating the operator map on first
  /// use and replacing an earlier value for the same field.
  ///
  /// The value is copied one level deep by [_copyValue], so later changes to a
  /// caller's map or list are not observed by the update.
  ///
  /// ### Parameters
  /// - [operator]: the MongoDB operator, including the leading `$`.
  /// - [field]: the field path.
  /// - [value]: the operator argument.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  /// {@endtemplate}
  MongoUpdate _put(String operator, String field, Object? value) {
    _update.putIfAbsent(operator, () => <String, Object?>{})[field] = _copyValue(value);
    return this;
  }

  /// {@template jetleaf_abstract_mongo_update_copy_value}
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
  List<Object?> equalizedProperties() => [_update.toString()];
}

/// {@template jetleaf_default_mongo_update}
/// Default [MongoUpdate] implementation.
///
/// It adds no behavior over [AbstractMongoUpdate]; it exists so the interface
/// can be instantiated through its factory and so drivers can substitute their
/// own update type.
/// {@endtemplate}
final class DefaultMongoUpdate extends AbstractMongoUpdate {
  /// {@template jetleaf_default_mongo_update_class}
  /// Reflective [Class] handle for [DefaultMongoUpdate].
  ///
  /// It identifies the implementation to the JetLeaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<DefaultMongoUpdate> CLASS = Class<DefaultMongoUpdate>(null, PackageNames.DATA);

  /// {@template jetleaf_default_mongo_update_constructor}
  /// Creates an empty update document.
  ///
  /// The instance starts with no operators. Add them with the fluent methods
  /// inherited from [AbstractMongoUpdate] and read the result with [build]. It
  /// adds no behavior over the base class; it exists so [MongoUpdate] can be
  /// instantiated through its factory and so drivers can substitute their own
  /// update type.
  ///
  /// ### Example
  /// ```dart
  /// final update = DefaultMongoUpdate().set('name', 'Ada').build();
  /// ```
  ///
  /// ### See Also
  /// - [MongoUpdate]
  /// - [AbstractMongoUpdate]
  /// {@endtemplate}
  DefaultMongoUpdate();
}
