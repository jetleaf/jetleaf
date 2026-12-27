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

import 'package:jetleaf_data/document.dart';

/// {@template jetleaf_mongo_type_mapper}
/// MongoDB BSON implementation of [DocumentTypeMapper].
///
/// This is the mapper `MongoDialect` returns from its `getTypeMapper`, and it
/// is what converts entity attribute values to document field values and back
/// during insert, update, read and filter binding. The conversion behavior is
/// inherited from [DocumentTypeMapper]: `toDocument` converts a Dart value for
/// storage and `fromDocument` restores the declared field type of a column
/// when a document is read back.
///
/// It adds no behavior of its own. It exists so the MongoDB dialect has a
/// concrete, engine-named mapper that can specialize BSON conversions later
/// without changing the dialect contract.
///
/// ### Contract and invariants
/// - Conversion is delegated to a converter registry, shared by default and
///   injectable through the constructor.
/// - `null` values pass through both directions unchanged.
/// - Equality follows [DocumentTypeMapper]: two mappers are equal when they
///   have the same runtime type and the same converter registry.
///
/// ### See Also
/// - [DocumentTypeMapper]
/// - [CLASS]
/// - [MongoTypeMapper]
/// {@endtemplate}
final class MongoTypeMapper extends DocumentTypeMapper {
  /// {@template mongo_type_mapper_class}
  /// Reflective [Class] handle for [MongoTypeMapper].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it identifies the
  /// type in the materialized runtime registry, so `Class<MongoTypeMapper>()`
  /// comparisons and lookups work without mirrors. The handle is registered
  /// under [PackageNames.DATA], the package this mapper belongs to.
  ///
  /// It is `static final` because it is built once per isolate and shared.
  ///
  /// ### Example
  /// ```dart
  /// final handle = MongoTypeMapper.CLASS;
  /// ```
  /// {@endtemplate}
  static final Class<MongoTypeMapper> CLASS = Class<MongoTypeMapper>(null, PackageNames.DATA);

  /// {@template mongo_type_mapper_constructor}
  /// Creates a MongoDB document type mapper.
  ///
  /// ### Parameters
  /// - [converters]: the converter registry used for value conversions, or
  ///   `null` to use the shared `TypeConverterRegistry.instance`. It is
  ///   forwarded to [DocumentTypeMapper], which stores it and exposes it
  ///   through `getConverters`.
  ///
  /// ### Notes
  /// The registry takes part in equality, so two mappers built with different
  /// registries are not equal even though they behave the same for most
  /// values.
  ///
  /// ### Example
  /// ```dart
  /// final mapper = MongoTypeMapper();
  /// ```
  /// {@endtemplate}
  MongoTypeMapper([super.converters]);
}