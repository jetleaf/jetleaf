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

import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/lang.dart';

import '../annotation/entity.dart';
import './entity_metadata.dart';
import './entity_metadata_registry.dart';

/// {@template jetleaf_entity_type_discoverer}
/// Discovers concrete `@Entity` classes registered in the runtime.
///
/// Shared by the repository context, schema synchronization, and migration
/// generation so entity discovery has one definition.
/// {@endtemplate}
final class EntityTypeDiscoverer with EqualsAndHashCode {
  /// {@template jetleaf_entity_type_discoverer_class_handle}
  /// Reflective [Class] handle for [EntityTypeDiscoverer].
  ///
  /// A [Class] is Jetleaf's unified reflection descriptor for a Dart type,
  /// exposing its declaration, annotations, fields and constructors at
  /// runtime. This handle names the discoverer with `null` as the protection
  /// domain, meaning the current domain, and [PackageNames.DATA] as its
  /// owning package.
  ///
  /// ### See Also
  /// - [EntityTypeDiscoverer]
  /// {@endtemplate}
  static final Class<EntityTypeDiscoverer> CLASS = Class<EntityTypeDiscoverer>(null, PackageNames.DATA);

  /// {@template jetleaf_entity_type_discoverer_constructor}
  /// Creates a stateless discoverer.
  ///
  /// The class holds no configuration or cache, so a `const` instance can be
  /// shared freely; discovery reads the runtime registry on each call.
  /// {@endtemplate}
  const EntityTypeDiscoverer();

  /// {@template jetleaf_entity_type_discoverer_discover}
  /// Returns the runtime types annotated with `@Entity`.
  ///
  /// It walks every class known to the runtime through
  /// [Runtime.getAllClasses], skips abstract classes because they cannot be
  /// instantiated as rows, and keeps classes carrying the [Entity]
  /// annotation. The order follows the runtime's class order and is not
  /// otherwise guaranteed.
  ///
  /// ### Returns
  /// A fresh [Iterable] of [Type] values; empty when no entity is registered.
  /// Callers may iterate it once and store or sort the result.
  ///
  /// ### Notes
  /// Only classes present in the runtime registry are visible. A class
  /// declared in a library the runtime did not retain does not appear.
  ///
  /// ### See Also
  /// - [discoverMetadata]
  /// {@endtemplate}
  Iterable<Type> discover() {
    final types = <Type>[];
    for (final cls in Runtime.getAllClasses()) {
      if (cls.getIsAbstract()) continue;

      // Declaration-level annotations can be empty in AOT builds; resolve the
      // runtime Class instead, exactly as the pod factory does.
      final clazz = Class.fromQualifiedName(cls.getQualifiedName());
      if (clazz.hasDirectAnnotation<Entity>()) {
        types.add(cls.getType());
      }
    }
    return types;
  }

  /// {@template jetleaf_entity_type_discoverer_discover_metadata}
  /// Returns metadata for every discovered entity, resolved through
  /// [registry].
  ///
  /// It combines [discover] with [EntityMetadataRegistry.getForType], so each
  /// type found in the runtime is converted into its mapped descriptor. It is
  /// the metadata counterpart of [discover] for callers that need descriptors
  /// rather than raw types.
  ///
  /// ### Parameters
  /// - [registry]: the registry that builds or returns cached descriptors.
  ///
  /// ### Returns
  /// A list with one `EntityMetadata<dynamic>` per discovered type, in
  /// discovery order. It is empty when no entity is registered.
  ///
  /// ### Throws
  /// Propagates any exception the registry raises while resolving a type,
  /// such as a mapping exception for an invalid entity.
  /// {@endtemplate}
  List<EntityMetadata<dynamic>> discoverMetadata(EntityMetadataRegistry registry) =>
      [for (final type in discover()) registry.getForType(type)];

  /// {@template jetleaf_entity_type_discoverer_discover_from}
  /// Discovers `@Entity` types from the pod definitions of [context].
  ///
  /// This mirrors repository discovery (`Class.hasDirectAnnotation`), which
  /// works in AOT builds where declaration-level annotations may be empty.
  /// Falls back to [discover] when the context has no entity definitions.
  ///
  /// ### Parameters
  /// - [context]: the application context whose registered definitions are
  ///   inspected.
  ///
  /// ### Returns
  /// The distinct entity [Type]s found among the definitions, or the result of
  /// [discover] when the context contributes none.
  ///
  /// ### Behavior
  /// Definitions are visited in the context's own order and collected into a
  /// set, so duplicates collapse. The fallback keeps AOT and JIT behaviour
  /// aligned when the pod registry is empty.
  ///
  /// ### See Also
  /// - [discover]
  /// - [discoverMetadata]
  /// {@endtemplate}
  Iterable<Type> discoverFrom(ApplicationContext context) {
    final types = <Type>{};
    for (final name in context.getDefinitionNames()) {
      final type = context.getDefinition(name).type;
      if (type.hasDirectAnnotation<Entity>()) {
        types.add(type.getType());
      }
    }
    return types.isEmpty ? discover() : types;
  }

  @override
  List<Object?> equalizedProperties() => [runtimeType];
}