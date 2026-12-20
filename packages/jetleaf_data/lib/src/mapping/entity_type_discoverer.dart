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

import '../annotation/entity.dart';
import 'entity_metadata.dart';
import 'entity_metadata_registry.dart';

/// {@template jetleaf_entity_type_discoverer}
/// Discovers concrete `@Entity` classes registered in the runtime.
///
/// Shared by the repository context, schema synchronization, and migration
/// generation so entity discovery has one definition.
/// {@endtemplate}
final class EntityTypeDiscoverer with EqualsAndHashCode {
  /// Reflective [Class] handle for [EntityTypeDiscoverer].
  static final Class<EntityTypeDiscoverer> CLASS =
      Class<EntityTypeDiscoverer>(null, PackageNames.DATA);

  /// {@macro jetleaf_entity_type_discoverer}
  const EntityTypeDiscoverer();

  /// Returns the runtime types annotated with `@Entity`.
  Iterable<Type> discover() {
    final types = <Type>[];
    for (final cls in Runtime.getAllClasses()) {
      if (cls.getIsAbstract()) continue;
      if (cls.getAnnotations().any((annotation) => annotation.getType() == Entity)) {
        types.add(cls.getType());
      }
    }
    return types;
  }

  /// Returns metadata for every discovered entity, resolved through [registry].
  List<EntityMetadata<dynamic>> discoverMetadata(EntityMetadataRegistry registry) =>
      [for (final type in discover()) registry.getForType(type)];

  @override
  List<Object?> equalizedProperties() => [runtimeType];
}