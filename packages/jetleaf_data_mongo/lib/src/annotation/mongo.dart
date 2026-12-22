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
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:meta/meta_meta.dart';

/// {@template jetleaf_mongo_db_ref_annotation}
/// Marks a property as a **database reference** to another document.
///
/// A reference stores the target document's identity (and collection) rather
/// than embedding the whole document. Resolution is performed lazily by the
/// mapping layer, which loads the referenced document through its metadata.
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
final class DBRef extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_mongo_db_ref_annotation_class}
  /// Reflective [Class] handle for [DBRef].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the annotation in the materialized runtime registry under
  /// [DataPackageNames.DATA_MONGO], so `Class<DBRef>()` comparisons and
  /// annotation lookups work without mirrors.
  /// {@endtemplate}
  static final Class<DBRef> CLASS = Class<DBRef>(null, DataPackageNames.DATA_MONGO);

  /// {@macro jetleaf_mongo_db_ref_annotation}
  const DBRef();

  @override
  Type get annotationType => DBRef;

  @override
  List<Object?> equalizedProperties() => const [];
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
/// The annotation is metadata only: the repository method's return type must
/// also be a stream or cursor type the driver understands. It has no effect on
/// ordinary find methods.
///
/// ### See Also
/// - [Document]
/// {@endtemplate}
@Target({TargetKind.method})
final class Tailable extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_mongo_tailable_annotation_class}
  /// Reflective [Class] handle for [Tailable].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the annotation in the materialized runtime registry under
  /// [DataPackageNames.DATA_MONGO], so `Class<Tailable>()` comparisons and
  /// annotation lookups work without mirrors.
  /// {@endtemplate}
  static final Class<Tailable> CLASS = Class<Tailable>(null, DataPackageNames.DATA_MONGO);

  /// {@macro jetleaf_mongo_tailable_annotation}
  const Tailable();

  @override
  Type get annotationType => Tailable;

  @override
  List<Object?> equalizedProperties() => const [];
}