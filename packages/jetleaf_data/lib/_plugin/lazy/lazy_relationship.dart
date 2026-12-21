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

/// {@template jetleaf_data_lazy_relationship_cardinality}
/// Cardinality of a generated lazy accessor.
///
/// [toOne] relationships load a single entity by foreign key; [toMany]
/// relationships load a collection with one batched query.
/// {@endtemplate}
enum LazyRelationshipCardinality {
  /// A single related entity (`@OneToOne`, `@ManyToOne`).
  toOne,

  /// A collection of related entities (`@OneToMany`, `@ManyToMany`).
  toMany,
}

/// {@template jetleaf_data_lazy_relationship}
/// One `@Lazy()` relationship discovered on an entity.
///
/// It carries everything the emitter needs to write a cached reference getter
/// and an explicit async accessor: the property name, the target type and its
/// import, the cardinality, and the expressions used to read the foreign key
/// or the inverse property.
///
/// Instances are immutable value objects ([EqualsAndHashCode]) so repeated
/// scans of unchanged source compare equal.
/// {@endtemplate}
final class LazyRelationship with EqualsAndHashCode {
  /// Dart field name of the relationship on the entity.
  final String property;

  /// Simple name of the related type.
  final String targetType;

  /// Import URI that makes [targetType] visible in the generated library.
  final String targetImport;

  /// Whether the relationship targets one entity or a collection.
  final LazyRelationshipCardinality cardinality;

  /// Whether a to-one relationship may be `null`.
  final bool targetNullable;

  /// Expression on the entity that yields the foreign key, for to-one
  /// relationships.
  final String? foreignKeyExpression;

  /// Expression on the entity that yields the owner identifier, for to-many
  /// relationships.
  final String? ownerIdExpression;

  /// Inverse property on the child entity, for to-many relationships.
  final String? mappedBy;

  /// {@macro jetleaf_data_lazy_relationship}
  const LazyRelationship({
    required this.property,
    required this.targetType,
    required this.targetImport,
    required this.cardinality,
    this.targetNullable = true,
    this.foreignKeyExpression,
    this.ownerIdExpression,
    this.mappedBy,
  });

  /// `true` when the relationship targets a collection.
  bool isToMany() => cardinality == LazyRelationshipCardinality.toMany;

  /// Name of the cached reference getter, for example `profileReference`.
  String get referenceGetterName => '${property}Reference';

  /// Name of the private `Expando` that caches the reference per owner.
  String get cacheFieldName => '_${property}Reference';

  /// Name of the explicit async accessor, for example `loadProfile`.
  String get loadMethodName => 'load${_pascalCase(property)}';

  @override
  List<Object?> equalizedProperties() => [
    property,
    targetType,
    targetImport,
    cardinality,
    targetNullable,
    foreignKeyExpression,
    ownerIdExpression,
    mappedBy,
  ];
}

/// {@template jetleaf_data_lazy_entity}
/// One `@Entity` class that declares at least one `@Lazy()` relationship.
///
/// The model is the emitter's input: it records the entity name, the source
/// path (for the manifest), the import that makes the entity visible in the
/// generated library, and the discovered relationships in declaration order.
/// {@endtemplate}
final class LazyEntityModel with EqualsAndHashCode {
  /// Simple name of the entity class.
  final String className;

  /// Project-relative source path of the entity, using `/` separators.
  final String sourcePath;

  /// Import URI that makes [className] visible in the generated library.
  final String ownerImport;

  /// Relationships discovered on the entity, in declaration order.
  final List<LazyRelationship> relationships;

  /// {@macro jetleaf_data_lazy_entity}
  const LazyEntityModel({
    required this.className,
    required this.sourcePath,
    required this.ownerImport,
    required this.relationships,
  });

  /// Name of the generated extension, for example `$UserLazy`.
  String get extensionName => '\$${className}Lazy';

  /// Generated file name, for example `user.lazy.dart`.
  String get fileName => '${_toSnakeCase(className)}.lazy.dart';

  @override
  List<Object?> equalizedProperties() => [
    className,
    sourcePath,
    ownerImport,
    relationships,
  ];
}

String _pascalCase(String value) {
  if (value.isEmpty) return value;
  return value[0].toUpperCase() + value.substring(1);
}

String _toSnakeCase(String input) {
  final buffer = StringBuffer();
  for (var i = 0; i < input.length; i++) {
    final character = input[i];
    if (character.toUpperCase() == character &&
        character.toLowerCase() != character) {
      if (i > 0) buffer.write('_');
      buffer.write(character.toLowerCase());
    } else {
      buffer.write(character);
    }
  }
  return buffer.toString();
}
