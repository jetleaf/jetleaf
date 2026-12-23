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

import '../../mapping/column_metadata.dart';
import '../../mapping/type_converter_registry.dart';
import './type_mapper.dart';

/// {@template jetleaf_document_type_mapper}
/// Abstract base class mapping Dart entity attribute values to and from
/// document-store (BSON/JSON) field representations.
///
/// A document dialect uses it wherever a value crosses the boundary between an
/// entity and a stored document: writing an attribute into an insert or update
/// document, reading a field back into a property, and normalizing values
/// before they are compared in a filter. It is the document counterpart of
/// [SqlTypeMapper].
///
/// ### Contract and invariants
/// - `null` is preserved: both directions return `null` for a `null` input.
/// - Conversions go through the [TypeConverterRegistry] held in [_converters];
///   subclasses do not convert by hand.
/// - The mapper is a stateless descriptor: it holds only the registry.
///
/// ### See Also
/// - [DocumentDialect]
/// - [ColumnMetadata]
/// - [TypeConverterRegistry]
/// - [SqlTypeMapper]
/// {@endtemplate}
abstract class DocumentTypeMapper with EqualsAndHashCode implements TypeMapper {
  /// {@template jetleaf_document_type_mapper_class}
  /// Reflective [Class] handle for [DocumentTypeMapper].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor: a value that names a
  /// Dart type and the package it belongs to. It identifies this mapper type in
  /// the materialized runtime registry, so `Class<DocumentTypeMapper>()`
  /// comparisons and lookups work without mirrors. Dialects and registries read
  /// it when they match a mapper by type.
  ///
  /// ### See Also
  /// - [DocumentTypeMapper]
  /// {@endtemplate}
  static final Class<DocumentTypeMapper> CLASS = Class<DocumentTypeMapper>(null, PackageNames.DATA);

  /// {@template jetleaf_document_type_mapper_converters_field}
  /// The [TypeConverterRegistry] used for every value conversion.
  ///
  /// It is supplied to the constructor and falls back to
  /// [TypeConverterRegistry.instance] when omitted, so a mapper created without
  /// arguments shares the process-wide default converter chain. [getConverters]
  /// exposes it and [toDocument] and [fromDocument] read it; nothing mutates it
  /// after construction.
  ///
  /// ### See Also
  /// - [getConverters]
  /// - [toDocument]
  /// - [fromDocument]
  /// {@endtemplate}
  final TypeConverterRegistry _converters;

  /// {@template jetleaf_document_type_mapper_constructor}
  /// Creates a document type mapper backed by [converters].
  ///
  /// ### Parameters
  /// - [converters]: the converter registry to use. When omitted or `null`,
  ///   [TypeConverterRegistry.instance] (the shared default chain) is used.
  ///
  /// ### Notes
  /// The registry is stored as-is; the mapper never copies or rebuilds it, so
  /// converters registered on it later remain visible to this mapper.
  ///
  /// ### Example
  /// ```dart
  /// final mapper = MyDocumentTypeMapper();
  /// final registry = mapper.getConverters();
  /// ```
  /// {@endtemplate}
  DocumentTypeMapper([TypeConverterRegistry? converters])
      : _converters = converters ?? TypeConverterRegistry.instance;

  /// {@template jetleaf_document_type_mapper_get_converters}
  /// Returns the [TypeConverterRegistry] backing value conversions.
  ///
  /// ### Returns
  /// The registry passed to the constructor, or
  /// [TypeConverterRegistry.instance] when none was supplied. It is never
  /// `null`.
  ///
  /// ### See Also
  /// - [toDocument]
  /// - [fromDocument]
  /// {@endtemplate}
  TypeConverterRegistry getConverters() => _converters;

  /// {@template jetleaf_document_type_mapper_to_document}
  /// Converts an entity attribute [value] into its document field
  /// representation.
  ///
  /// ### Parameters
  /// - [value]: the attribute value read from the entity; may be `null`.
  /// - [column]: the mapped property descriptor for the field.
  ///
  /// ### Returns
  /// `null` for a `null` [value]; otherwise the result of
  /// `_converters.toColumn(value, value.runtimeType)`.
  ///
  /// ### Behavior
  /// The conversion is driven by the runtime type of [value]. [column] is
  /// accepted for symmetry with the SQL mapper and for callers that already
  /// hold the descriptor, but its declared field type is not consulted here. A
  /// registry converter registered for the runtime type therefore decides the
  /// output.
  ///
  /// ### See Also
  /// - [fromDocument]
  /// - [TypeConverterRegistry.toColumn]
  /// {@endtemplate}
  Object? toDocument(Object? value, ColumnMetadata column) {
    if (value == null) return null;
    return _converters.toColumn(value, value.runtimeType);
  }

  /// {@template jetleaf_document_type_mapper_from_document}
  /// Converts a document field [value] back into the declared attribute type
  /// of [column].
  ///
  /// ### Parameters
  /// - [value]: the raw document field value; may be `null`.
  /// - [column]: the mapped property descriptor, whose
  ///   [ColumnMetadata.getFieldType] is the target type.
  ///
  /// ### Returns
  /// `null` for a `null` [value]; otherwise the result of
  /// `_converters.fromColumn(value, column.getFieldType())`.
  ///
  /// ### Behavior
  /// Unlike [toDocument], the target type comes from [column], not from the
  /// runtime type of [value], so a stored `int` can come back as the declared
  /// `DateTime` or enum type.
  ///
  /// ### See Also
  /// - [toDocument]
  /// - [ColumnMetadata.getFieldType]
  /// {@endtemplate}
  Object? fromDocument(Object? value, ColumnMetadata column) {
    if (value == null) return null;
    return _converters.fromColumn(value, column.getFieldType());
  }

  @override
  List<Object?> equalizedProperties() => [runtimeType, _converters];
}