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

/// {@template jetleaf_mongo_document_reference_converter}
/// [TypeConverter] that stores a `@DBRef` property as the referenced
/// document's identifier and rebuilds it on read.
///
/// A document reference is a property whose type is another persistent
/// entity, for example `@DBRef() AppUser? owner`. The mapping layer keeps it
/// as a column, so this converter is what crosses the boundary:
///
/// - **Write** ([toColumn]): given the target entity, it reads the target's
///   identifier column and returns that value, so the document stores an id
///   instead of trying to serialize the whole object. A value that is already
///   an identifier, or a `{ $id: ... }` reference document, is returned as is.
/// - **Read** ([fromColumn]): given the stored id, it resolves the target type
///   from [EntityMetadataRegistry]. When a [PersistenceContext] is active it
///   returns the managed instance if one exists, otherwise an
///   identifier-only stub obtained from
///   [PersistenceContext.getReference]; without a context it creates an
///   empty target and writes the identifier into it.
///
/// ### Contract and invariants
/// - It only claims types that are annotated `@Entity`, so scalar fields and
///   embeddables pass through untouched.
/// - `null` is preserved in both directions.
/// - The read always produces an identifier stub synchronously. An eager
///   reference (`@DBRef(lazy: false)`) is completed afterwards by the
///   repository through `DocumentReferenceResolver`, which loads the target,
///   caches it per read and terminates cycles. A lazy reference keeps the stub
///   and is loaded through [MongoReferenceResolver] and `LazyReference` by the
///   generated accessor. The stub is therefore the offline fallback when no
///   resolver or repository is available, not the final value.
///
/// ### See Also
/// - [MongoReferenceResolver]
/// - `PersistenceContext`
/// - `EntityMetadata`
/// {@endtemplate}
final class MongoDocumentReferenceConverter extends BaseTypeConverter {
  /// {@template jetleaf_mongo_document_reference_converter_class}
  /// Reflective [Class] handle for [MongoDocumentReferenceConverter].
  /// {@endtemplate}
  static final Class<MongoDocumentReferenceConverter> CLASS =
      Class<MongoDocumentReferenceConverter>(null, PackageNames.DATA);

  /// {@template jetleaf_mongo_document_reference_converter_registry}
  /// Registry used to resolve target metadata, or `null` for the shared
  /// runtime registry.
  /// {@endtemplate}
  final EntityMetadataRegistry? _metadataRegistry;

  /// {@macro jetleaf_mongo_document_reference_converter}
  const MongoDocumentReferenceConverter([this._metadataRegistry]);

  /// {@template jetleaf_mongo_document_reference_converter_registry_accessor}
  /// Returns the registry used to resolve target metadata.
  /// {@endtemplate}
  EntityMetadataRegistry getMetadataRegistry() =>
      _metadataRegistry ?? DefaultEntityMetadataRegistry.getSharedInstance();

  @override
  bool canConvertToColumn(Type attributeType) =>
      !_scalarTypes.contains(attributeType) && _tryMetadata(attributeType) != null;

  /// {@template jetleaf_mongo_document_reference_converter_scalar_types}
  /// Types that are never entities, checked before touching the registry so
  /// ordinary field conversion stays cheap.
  /// {@endtemplate}
  static const Set<Type> _scalarTypes = {
    Object,
    String,
    int,
    double,
    num,
    bool,
    DateTime,
    Duration,
    List,
    Set,
    Map,
    Iterable,
  };

  @override
  Object? toColumn(Object? value) {
    if (value == null) return null;
    if (value is Map) {
      return value[r'$id'] ?? value['id'] ?? value['_id'] ?? value;
    }

    final metadata = _tryMetadata(value.runtimeType);
    final idColumn = metadata?.getIdColumn();
    if (metadata == null || idColumn == null) {
      return value;
    }
    return metadata.readAttribute(value, idColumn.getProperty());
  }

  @override
  Object? fromColumn(Object? value, Type attributeType) {
    if (value == null) return null;

    final metadata = _tryMetadata(attributeType);
    final idColumn = metadata?.getIdColumn();
    if (metadata == null || idColumn == null) {
      return value;
    }

    final rawId = value is Map ? (value[r'$id'] ?? value['id'] ?? value['_id']) : value;
    if (rawId == null) return null;
    final id = _coerceId(rawId, idColumn.getFieldType());
    if (id == null) return null;

    final context = PersistenceContextHolder.getCurrent();
    if (context != null) {
      final managed = context.find(metadata, id);
      if (managed != null) return managed;
      return context.getReference<dynamic>(metadata, id);
    }

    final stub = metadata.newInstance();
    metadata.writeAttribute(stub, idColumn.getProperty(), id);
    return stub;
  }

  /// {@template jetleaf_mongo_document_reference_converter_try_metadata}
  /// Returns metadata for [type], or `null` when it is not a mapped entity.
  /// {@endtemplate}
  EntityMetadata<dynamic>? _tryMetadata(Type type) {
    try {
      return getMetadataRegistry().getForType(type);
    } on Object {
      return null;
    }
  }

  /// {@template jetleaf_mongo_document_reference_converter_coerce_id}
  /// Coerces a stored identifier to the declared id field type.
  ///
  /// Only the common driver widening is handled: a numeric string for an
  /// `int` field is parsed. Everything else is returned unchanged.
  /// {@endtemplate}
  Object? _coerceId(Object? raw, Type fieldType) {
    if (fieldType == int && raw is String) {
      return int.tryParse(raw) ?? raw;
    }
    return raw;
  }

  @override
  List<Object?> equalizedProperties() => [runtimeType, _metadataRegistry];
}
