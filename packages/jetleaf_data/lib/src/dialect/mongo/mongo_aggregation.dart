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

import './mongo_criteria.dart';

/// {@template jetleaf_mongo_aggregation}
/// Fluent builder for a MongoDB **aggregation pipeline**.
///
/// A pipeline is an ordered list of stage documents, each a single-entry map
/// such as `{ $match: { ... } }` or `{ $group: { _id: '$status', total: { $sum: 1 } } }`.
/// This builder appends typed stages in call order; [build] returns
/// `List<Map<String, Object?>>` ready to hand to a MongoDB aggregation
/// executor.
///
/// ### Usage Example
/// ```dart
/// final pipeline = MongoAggregation()
///   .match(MongoCriteria().eq('status', 'paid'))
///   .group('\$customerId', {'total': {'\$sum': '\$amount'}})
///   .sort({'total': -1})
///   .limit(10)
///   .build();
/// ```
///
/// ### Contract and invariants
/// - Stages are kept in insertion order; MongoDB assigns meaning to that
///   order, so the builder never reorders or coalesces them.
/// - [match] accepts a [MongoCriteria] or an already-shaped filter map.
/// - [build] returns an independent list of independent maps.
/// - The builder is mutable and not thread-safe.
///
/// ### See Also
/// - [MongoCriteria]
/// - `MongoTemplate`
/// - `MongoAggregationExecutor`
/// {@endtemplate}
abstract interface class MongoAggregation {
  /// {@template jetleaf_mongo_aggregation_class}
  /// Reflective [Class] handle for [MongoAggregation].
  ///
  /// It identifies the contract to the JetLeaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<MongoAggregation> CLASS = Class<MongoAggregation>(null, PackageNames.DATA);

  /// Creates an empty pipeline backed by [DefaultMongoAggregation].
  ///
  /// {@macro jetleaf_default_mongo_aggregation_constructor}
  factory MongoAggregation() = DefaultMongoAggregation;

  /// {@template jetleaf_mongo_aggregation_match}
  /// Appends a `$match` stage.
  ///
  /// [filter] may be a [MongoCriteria], whose [MongoCriteria.build] result is
  /// used, or a `Map<String, Object?>` filter document.
  /// {@endtemplate}
  MongoAggregation match(Object filter);

  /// {@template jetleaf_mongo_aggregation_group}
  /// Appends a `$group` stage with [id] as `_id` and the given accumulator
  /// expressions.
  ///
  /// ```dart
  /// pipeline.group('\$status', {'count': {'\$sum': 1}});
  /// ```
  /// {@endtemplate}
  MongoAggregation group(Object? id, [Map<String, Object?> accumulators = const {}]);

  /// {@template jetleaf_mongo_aggregation_sort}
  /// Appends a `$sort` stage from a `{ field: 1 | -1 }` specification.
  ///
  /// MongoDB applies the keys in the order they appear in [specification]: the
  /// first key is the primary sort and later keys break ties. A value of `1`
  /// sorts ascending and `-1` descending; a `$meta` expression such as
  /// `{'score': {'$meta': 'textScore'}}` is also accepted.
  ///
  /// ### Parameters
  /// - [specification]: sort keys mapped to a direction or `$meta` expression.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### Example
  /// ```dart
  /// final pipeline =
  ///     MongoAggregation().sort({'createdAt': -1, 'name': 1});
  /// ```
  ///
  /// ### See Also
  /// - [limit]
  /// - [skip]
  /// {@endtemplate}
  MongoAggregation sort(Map<String, Object?> specification);

  /// {@template jetleaf_mongo_aggregation_limit}
  /// Appends a `$limit` stage keeping at most [count] documents.
  ///
  /// The stage stops the pipeline after [count] documents have passed through,
  /// so it is usually placed after [sort] when you want the first N items of an
  /// ordered result.
  ///
  /// ### Parameters
  /// - [count]: maximum number of documents to keep; must not be negative.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [count] is negative, as raised by the
  /// default implementation.
  ///
  /// ### Example
  /// ```dart
  /// final page = MongoAggregation().sort({'id': 1}).skip(20).limit(10);
  /// ```
  ///
  /// ### See Also
  /// - [skip]
  /// - [sort]
  /// {@endtemplate}
  MongoAggregation limit(int count);

  /// {@template jetleaf_mongo_aggregation_skip}
  /// Appends a `$skip` stage discarding the first [count] documents.
  ///
  /// Pair it with [limit] to paginate: skip `page * size` documents and keep
  /// `size`. Skipping more documents than the pipeline produces yields an empty
  /// result rather than an error.
  ///
  /// ### Parameters
  /// - [count]: number of documents to discard from the front; must not be
  ///   negative.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [count] is negative, as raised by the
  /// default implementation.
  ///
  /// ### Example
  /// ```dart
  /// final secondPage = MongoAggregation().skip(20).limit(10);
  /// ```
  ///
  /// ### See Also
  /// - [limit]
  /// {@endtemplate}
  MongoAggregation skip(int count);

  /// {@template jetleaf_mongo_aggregation_project}
  /// Appends a `$project` stage with the given inclusion, exclusion or
  /// computed fields.
  ///
  /// A value of `1` includes a field, `0` excludes it, and any other value is
  /// treated as an expression that computes the output field. Mixing inclusion
  /// and exclusion (other than `_id`) is rejected by MongoDB, not by this
  /// builder. The projection map is copied before it is stored.
  ///
  /// ### Parameters
  /// - [projection]: output field names mapped to `1`, `0` or an expression.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### Example
  /// ```dart
  /// MongoAggregation().project({'name': 1, 'total': {'\$sum': '\$amount'}});
  /// ```
  /// {@endtemplate}
  MongoAggregation project(Map<String, Object?> projection);

  /// {@template jetleaf_mongo_aggregation_unwind}
  /// Appends an `$unwind` stage expanding the array at [path].
  ///
  /// [path] is a field path such as `'\$tags'` or `'items'`; a leading `$` is
  /// accepted and preserved. When [includeArrayIndex] is given, the element
  /// index is written to that field. When [preserveNullAndEmptyArrays] is
  /// `true`, documents with a missing, null or empty array are kept.
  /// {@endtemplate}
  MongoAggregation unwind(
    String path, {
    String? includeArrayIndex,
    bool preserveNullAndEmptyArrays = false,
  });

  /// {@template jetleaf_mongo_aggregation_lookup}
  /// Appends a `$lookup` stage joining another collection.
  ///
  /// Use [localField]/[foreignField] for an equality join, or [pipeline] for a
  /// sub-pipeline. [as] names the array field that receives the joined
  /// documents.
  ///
  /// ### Parameters
  /// - [from]: the joined collection.
  /// - [localField]: field on the input documents (equality join).
  /// - [foreignField]: field on the joined documents (equality join).
  /// - [as]: output array field.
  /// - [pipeline]: optional sub-pipeline executed against the joined
  ///   collection. When present, the equality-join fields are omitted.
  /// {@endtemplate}
  MongoAggregation lookup({
    required String from,
    required String as,
    String? localField,
    String? foreignField,
    List<Map<String, Object?>>? pipeline,
  });

  /// {@template jetleaf_mongo_aggregation_add_stage}
  /// Appends a raw stage document under [stage].
  ///
  /// It is the escape hatch for stages the typed methods do not cover
  /// (`$facet`, `$bucket`, `$out`, `$merge`, ...). [stage] may be given with or
  /// without the leading `$`.
  /// {@endtemplate}
  MongoAggregation addStage(String stage, Object? specification);

  /// {@template jetleaf_mongo_aggregation_build}
  /// Returns an independent copy of the pipeline.
  ///
  /// Each stage is a new map with a new inner map, so mutating the result
  /// cannot affect the builder.
  /// {@endtemplate}
  List<Map<String, Object?>> build();

  /// {@template jetleaf_mongo_aggregation_is_empty}
  /// Returns `true` when no stage has been added.
  ///
  /// Equivalent to `size() == 0`. An empty pipeline is still valid: executed on
  /// its own it returns every document in the collection unchanged.
  ///
  /// ### Returns
  /// `true` if [build] would return an empty list.
  /// {@endtemplate}
  bool isEmpty();

  /// {@template jetleaf_mongo_aggregation_size}
  /// Returns the number of stages in the pipeline.
  ///
  /// Every stage method, including [addStage], contributes exactly one entry,
  /// so the count matches the length of [build].
  ///
  /// ### Returns
  /// The stage count; `0` for a new pipeline.
  /// {@endtemplate}
  int size();
}

/// {@template jetleaf_abstract_mongo_aggregation}
/// Shared implementation of [MongoAggregation].
///
/// It owns the mutable stage list and the document-copying rules; concrete
/// subclasses only supply identity.
/// {@endtemplate}
abstract class AbstractMongoAggregation with EqualsAndHashCode implements MongoAggregation {
  /// {@template jetleaf_abstract_mongo_aggregation_class}
  /// Reflective [Class] handle for [AbstractMongoAggregation].
  ///
  /// It identifies the base implementation to the JetLeaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<AbstractMongoAggregation> CLASS = Class<AbstractMongoAggregation>(null, PackageNames.DATA);

  /// {@template jetleaf_abstract_mongo_aggregation_stages}
  /// The stages appended so far, in pipeline order.
  ///
  /// Each entry is a single-entry map from stage name to its specification.
  /// {@endtemplate}
  final List<Map<String, Object?>> _stages = <Map<String, Object?>>[];

  /// {@template jetleaf_abstract_mongo_aggregation_constructor}
  /// Creates an empty pipeline for a concrete subclass.
  ///
  /// Initializes the stage list to an empty, mutable list. The class keeps no
  /// other state, so every inherited stage method is usable immediately after
  /// construction.
  ///
  /// ### See Also
  /// - [DefaultMongoAggregation]
  /// {@endtemplate}
  AbstractMongoAggregation();

  @override
  MongoAggregation match(Object filter) => addStage('\$match', _asFilter(filter));

  @override
  MongoAggregation group(Object? id, [Map<String, Object?> accumulators = const {}]) {
    final specification = <String, Object?>{'_id': id};
    for (final entry in accumulators.entries) {
      specification[entry.key] = _copyValue(entry.value);
    }
    return addStage('\$group', specification);
  }

  @override
  MongoAggregation sort(Map<String, Object?> specification) =>
      addStage('\$sort', Map<String, Object?>.from(specification));

  @override
  MongoAggregation limit(int count) {
    if (count < 0) {
      throw IllegalArgumentException('count: must not be negative (got count)');
    }
    return addStage('\$limit', count);
  }

  @override
  MongoAggregation skip(int count) {
    if (count < 0) {
      throw IllegalArgumentException('count: must not be negative (got count)');
    }
    return addStage('\$skip', count);
  }

  @override
  MongoAggregation project(Map<String, Object?> projection) =>
      addStage('\$project', Map<String, Object?>.from(projection));

  @override
  MongoAggregation unwind(
    String path, {
    String? includeArrayIndex,
    bool preserveNullAndEmptyArrays = false,
  }) {
    if (includeArrayIndex == null && !preserveNullAndEmptyArrays) {
      return addStage('\$unwind', path.startsWith('\$') ? path : '\$$path');
    }

    final specification = <String, Object?>{
      'path': path.startsWith('\$') ? path : '\$$path',
    };
    if (includeArrayIndex != null) {
      specification['includeArrayIndex'] = includeArrayIndex;
    }
    if (preserveNullAndEmptyArrays) {
      specification['preserveNullAndEmptyArrays'] = true;
    }
    return addStage('\$unwind', specification);
  }

  @override
  MongoAggregation lookup({
    required String from,
    required String as,
    String? localField,
    String? foreignField,
    List<Map<String, Object?>>? pipeline,
  }) {
    final hasJoinFields = localField != null || foreignField != null;
    if (pipeline != null && hasJoinFields) {
      throw IllegalArgumentException('lookup accepts either localField/foreignField or pipeline, not both');
    }
    if (pipeline == null && (localField == null || foreignField == null)) {
      throw IllegalArgumentException('lookup requires both localField and foreignField, or a pipeline');
    }

    final specification = <String, Object?>{'from': from, 'as': as};
    if (localField != null) {
      specification['localField'] = localField;
    }
    if (foreignField != null) {
      specification['foreignField'] = foreignField;
    }
    if (pipeline != null) {
      specification['pipeline'] = [
        for (final stage in pipeline) ...[
          _copyMap(stage)
        ],
      ];
    }
    return addStage('\$lookup', specification);
  }

  @override
  MongoAggregation addStage(String stage, Object? specification) {
    final name = stage.startsWith('\$') ? stage : '\$$stage';
    _stages.add(<String, Object?>{name: _copyValue(specification)});
    return this;
  }

  @override
  List<Map<String, Object?>> build() {
    return [
      for (final stage in _stages) ...[
        _copyMap(stage)
      ],
    ];
  }

  @override
  bool isEmpty() => _stages.isEmpty;

  @override
  int size() => _stages.length;

  /// {@template jetleaf_abstract_mongo_aggregation_as_filter}
  /// Normalizes a `$match` argument into a filter document.
  ///
  /// A [MongoCriteria] is built; a `Map<String, Object?>` (or a plain map with
  /// string keys) is copied. Anything else is rejected with an
  /// [IllegalArgumentException].
  /// {@endtemplate}
  Map<String, Object?> _asFilter(Object filter) {
    if (filter is MongoCriteria) {
      return filter.build();
    }
    if (filter is Map<String, Object?>) {
      return Map<String, Object?>.from(filter);
    }
    if (filter is Map) {
      return Map<String, Object?>.from(filter);
    }
    throw IllegalArgumentException('filter: must be a MongoCriteria or a filter document (got filter)');
  }

  /// {@template jetleaf_abstract_mongo_aggregation_copy_map}
  /// Returns a copy of [source] with each value copied one level deep.
  ///
  /// Keys are preserved and nested maps or lists are cloned by [_copyValue], so
  /// the result shares no mutable container with [source]. Values that are
  /// neither maps nor lists are copied by reference.
  ///
  /// ### Parameters
  /// - [source]: the stage document to copy.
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

  /// {@template jetleaf_abstract_mongo_aggregation_copy_value}
  /// Copies a map or list value one level deep; other values are returned as
  /// is.
  ///
  /// Maps become new `Map<String, Object?>` instances and lists become new
  /// lists whose map elements are copied again. Nested containers below that
  /// level are still shared with the source, which is enough to keep stage
  /// documents independent at the level MongoDB reads them.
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
      return [
        for (final item in value) ...[
          if (item is Map) ...[
            Map<String, Object?>.from(item)
          ] else ...[
            item
          ]
        ],
      ];
    }
    return value;
  }

  @override
  List<Object?> equalizedProperties() => [_stages.toString()];
}

/// {@template jetleaf_default_mongo_aggregation}
/// Default [MongoAggregation] implementation.
///
/// It adds no behavior over [AbstractMongoAggregation]; it exists so the
/// interface can be instantiated through its factory and so drivers can
/// substitute their own pipeline type.
/// {@endtemplate}
final class DefaultMongoAggregation extends AbstractMongoAggregation {
  /// {@template jetleaf_default_mongo_aggregation_class}
  /// Reflective [Class] handle for [DefaultMongoAggregation].
  ///
  /// It identifies the implementation to the JetLeaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<DefaultMongoAggregation> CLASS = Class<DefaultMongoAggregation>(null, PackageNames.DATA);

  /// {@template jetleaf_default_mongo_aggregation_constructor}
  /// Creates an empty aggregation pipeline.
  ///
  /// The instance starts with no stages. Append them with the fluent methods
  /// inherited from [AbstractMongoAggregation] and read the result with
  /// [build]. It adds no behavior over the base class; it exists so
  /// [MongoAggregation] can be instantiated through its factory and so drivers
  /// can substitute their own pipeline type.
  ///
  /// ### Example
  /// ```dart
  /// final pipeline = DefaultMongoAggregation().limit(10).build();
  /// ```
  ///
  /// ### See Also
  /// - [MongoAggregation]
  /// - [AbstractMongoAggregation]
  /// {@endtemplate}
  DefaultMongoAggregation();
}
