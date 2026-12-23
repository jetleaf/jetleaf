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
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:meta/meta_meta.dart';

/// {@template jetleaf_mongo_db_ref_annotation}
/// Marks a property as a **database reference** to another document.
///
/// A reference stores the target document's identity (and collection) rather
/// than embedding the whole document. The mapping layer stores the target
/// identifier in a reference column and rebuilds an identifier-only stub on
/// read. An eager reference (`lazy: false`) is then resolved by the repository
/// through `DocumentReferenceResolver`; a lazy one is loaded by the generated
/// accessor through `MongoReferenceResolver` and `LazyReference`. Without a
/// resolver or repository the stub remains the offline fallback.
///
/// ### Usage Example
/// ```dart
/// @Document('orders')
/// class Order {
///   @DBRef()
///   User? owner;
/// }
/// ```
///
/// ### Notes
/// References require the target type to be a persistent entity so its
/// collection and identifier column are known. Prefer embedding when the
/// target is always read together with the owner; prefer a reference when the
/// target is large, shared or updated independently.
///
/// ### See Also
/// - [Document]
/// - [DBField]
/// {@endtemplate}
@Target({TargetKind.field})
final class DBRef extends ReflectableAnnotation with EqualsAndHashCode implements DocumentReference {
  /// {@template jetleaf_mongo_db_ref_annotation_class}
  /// Reflective [Class] handle for [DBRef].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the annotation in the materialized runtime registry under
  /// [DataPackageNames.DATA_MONGO], so `Class<DBRef>()` comparisons and
  /// annotation lookups work without mirrors.
  /// {@endtemplate}
  static final Class<DBRef> CLASS = Class<DBRef>(null, DataPackageNames.DATA_MONGO);

  /// {@template jetleaf_mongo_db_ref_annotation_field}
  /// Explicit document field storing the reference, or `null` to use
  /// `<snake_case property>_id`.
  /// {@endtemplate}
  final String? field;

  /// {@template jetleaf_mongo_db_ref_annotation_lazy}
  /// Whether the target is resolved lazily on first access.
  ///
  /// Defaults to `true`: a read installs an identifier-only stub that the
  /// persistence layer resolves on demand.
  /// {@endtemplate}
  final bool lazy;

  /// {@template jetleaf_mongo_db_ref_annotation_collection}
  /// Target collection, or `null` to use the target entity's collection.
  /// {@endtemplate}
  final String? collection;

  /// {@macro jetleaf_mongo_db_ref_annotation}
  const DBRef({this.field, this.lazy = true, this.collection});

  /// {@template jetleaf_mongo_db_ref_annotation_get_field_name}
  /// Returns the explicit stored field, or `null` to derive one.
  /// {@endtemplate}
  @override
  String? getFieldName() => field;

  /// {@template jetleaf_mongo_db_ref_annotation_is_lazy}
  /// Returns whether the target is resolved lazily.
  /// {@endtemplate}
  @override
  bool isLazy() => lazy;

  /// {@template jetleaf_mongo_db_ref_annotation_get_collection}
  /// Returns the explicit target collection, or `null`.
  /// {@endtemplate}
  @override
  String? getCollection() => collection;

  @override
  Type get annotationType => DBRef;

  @override
  List<Object?> equalizedProperties() => [field, lazy, collection];
}


/// {@template jetleaf_mongo_tailable_annotation}
/// Marks a query method as returning a **tailable cursor**.
///
/// A tailable cursor stays open after it reaches the end of its result set and
/// yields documents that are appended later. It is only meaningful on capped
/// collections (or, with `awaitData`, on oplog-style streams).
///
/// ### Usage Example
/// ```dart
/// @Tailable()
/// Stream<LogEntry> tailLogs();
/// ```
///
/// ### Notes
/// It carries `awaitData` and `maxAwaitTimeMS` for callers that open the cursor.
/// `MongoTemplate.tail` consumes those options and routes to a
/// `TailableDocumentClient`. The repository proxy recognises it through the
/// engine-neutral `TailableQuery` contract and routes a `Stream` method to a
/// `TailableQueryClient`, throwing an `UnsupportedOperationException` when the
/// active client cannot tail or the dialect is relational.
///
/// ### See Also
/// - [Document]
/// {@endtemplate}
@Target({TargetKind.method})
final class Tailable extends ReflectableAnnotation with EqualsAndHashCode implements TailableQuery {
  /// {@template jetleaf_mongo_tailable_annotation_class}
  /// Reflective [Class] handle for [Tailable].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the annotation in the materialized runtime registry under
  /// [DataPackageNames.DATA_MONGO], so `Class<Tailable>()` comparisons and
  /// annotation lookups work without mirrors.
  /// {@endtemplate}
  static final Class<Tailable> CLASS = Class<Tailable>(null, DataPackageNames.DATA_MONGO);

  /// {@template jetleaf_mongo_tailable_annotation_await_data}
  /// Whether the cursor blocks briefly for new data before returning an empty
  /// batch, instead of returning immediately at the end of the result set.
  /// {@endtemplate}
  final bool awaitData;

  /// {@template jetleaf_mongo_tailable_annotation_max_await_time}
  /// Maximum time in milliseconds the cursor waits for new data on each poll,
  /// or `null` for the driver's default. Only meaningful with [awaitData].
  /// {@endtemplate}
  final int? maxAwaitTimeMS;

  /// {@macro jetleaf_mongo_tailable_annotation}
  const Tailable({this.awaitData = false, this.maxAwaitTimeMS});

  @override
  bool isAwaitData() => awaitData;

  @override
  int? getMaxAwaitTimeMS() => maxAwaitTimeMS;

  @override
  Type get annotationType => Tailable;

  @override
  List<Object?> equalizedProperties() => [awaitData, maxAwaitTimeMS];
}