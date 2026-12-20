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

import '../../mapping/entity_metadata.dart';
import '../../mapping/type_converter_registry.dart';
import './row_mapper.dart';

/// {@template jetleaf_entity_row_mapper}
/// Reflective [RowMapper] that hydrates `@Entity` instances of type [T] using
/// [EntityMetadata] and [TypeConverterRegistry].
///
/// Matches column names case-insensitively and normalizes underscores so both
/// `snake_case` SQL columns and `camelCase` document keys map cleanly to
/// entity properties.
/// {@endtemplate}
@Generic(EntityRowMapper)
final class EntityRowMapper<T> with EqualsAndHashCode implements RowMapper<T> {
  /// {@template jetleaf_entity_row_mapper_class}
  /// Reflective [Class] handle for [EntityRowMapper].
  ///
  /// The handle describes the generic mapper type to the Jetleaf runtime so it
  /// can be resolved and inspected without an instance. It is bound to the
  /// [PackageNames.DATA] package name and is meant for type identity and
  /// lookup, not for constructing mappers.
  ///
  /// ### See Also
  /// - [RowMapper]
  /// - [EntityRowMapper]
  /// {@endtemplate}
  static final Class<EntityRowMapper> CLASS = Class<EntityRowMapper>(null, PackageNames.DATA);

  /// {@template jetleaf_entity_row_mapper_metadata}
  /// The entity descriptor that drives hydration.
  ///
  /// It supplies the mapped columns, their property names and field types, the
  /// reflective field map and the zero-argument factory that [mapRow] uses to
  /// create and fill an instance. It is never null and is exposed through
  /// [getMetadata].
  ///
  /// ### See Also
  /// - [EntityMetadata]
  /// {@endtemplate}
  final EntityMetadata<T> _metadata;
  /// {@template jetleaf_entity_row_mapper_converters}
  /// The converter registry used to turn raw column values into typed entity
  /// attributes.
  ///
  /// It defaults to [TypeConverterRegistry.instance] when the constructor
  /// receives no registry, and is exposed through [getConverters]. [mapRow]
  /// calls [TypeConverterRegistry.fromColumn] with each column's field type,
  /// so the registry, not the mapper, decides how driver values are decoded.
  ///
  /// ### See Also
  /// - [TypeConverterRegistry]
  /// {@endtemplate}
  final TypeConverterRegistry _converters;

  /// {@template jetleaf_entity_row_mapper_constructor}
  /// Creates a row mapper for the given metadata.
  ///
  /// ### Parameters
  /// - [metadata]: the entity descriptor used to instantiate and populate rows.
  /// - [converters]: the registry used for column-to-attribute conversion.
  ///   When omitted, the shared [TypeConverterRegistry.instance] is used.
  ///
  /// ### Example
  /// ```dart
  /// final mapper = EntityRowMapper(UserMetadata);
  /// final user = mapper.mapRow({'id': 1, 'email': 'user@example.com'});
  /// ```
  ///
  /// ### See Also
  /// - [getMetadata]
  /// - [getConverters]
  /// {@endtemplate}
  EntityRowMapper(
    this._metadata, [
    TypeConverterRegistry? converters,
  ]) : _converters = converters ?? TypeConverterRegistry.instance;

  /// {@template jetleaf_entity_row_mapper_get_metadata}
  /// Returns the [EntityMetadata] that drives row hydration.
  ///
  /// Callers use it to inspect table coordinates, columns or relationships of
  /// the entity this mapper produces, without holding the private field.
  ///
  /// ### Returns
  /// The same descriptor passed to the constructor; never null.
  /// {@endtemplate}
  EntityMetadata<T> getMetadata() => _metadata;

  /// {@template jetleaf_entity_row_mapper_get_converters}
  /// Returns the [TypeConverterRegistry] used for column value conversion.
  ///
  /// It is the registry the constructor resolved, either the one supplied by
  /// the caller or [TypeConverterRegistry.instance].
  ///
  /// ### Returns
  /// The registry used by [mapRow]; never null.
  /// {@endtemplate}
  TypeConverterRegistry getConverters() => _converters;

  /// {@template jetleaf_entity_row_mapper_normalize}
  /// Normalizes a column or property name for case- and separator-insensitive
  /// matching.
  ///
  /// It lower-cases [value] and removes every underscore, so `snake_case` SQL
  /// columns (`user_name`), `camelCase` document keys (`userName`) and
  /// mixed-case names (`USER_NAME`) all collapse to the same key. This lets one
  /// mapper serve relational rows and document maps alike.
  ///
  /// ### Parameters
  /// - [value]: the raw column or property name.
  ///
  /// ### Returns
  /// The normalized key used by [mapRow] to pair row entries with columns.
  /// {@endtemplate}
  static String _normalize(String value) => value.toLowerCase().replaceAll('_', '');

  @override
  T mapRow(Map<String, Object?> row) {
    final normalized = <String, Object?>{};
    for (final entry in row.entries) {
      normalized[_normalize(entry.key)] = entry.value;
    }

    final entity = _metadata.newInstance();
    for (final column in _metadata.getColumns()) {
      final normalizedName = _normalize(column.getName());
      if (!normalized.containsKey(normalizedName)) {
        continue;
      }

      final raw = normalized[normalizedName];
      _metadata.writeAttribute(
        entity,
        column.getProperty(),
        _converters.fromColumn(raw, column.getFieldType()),
      );
    }

    return entity;
  }

  @override
  List<Object?> equalizedProperties() => [_metadata, _converters];
}