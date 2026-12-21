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

import './entity_metadata.dart';
import './entity_metadata_builder.dart';
import './entity_metadata_registry.dart';
import './naming_strategy.dart';

/// {@template jetleaf_default_entity_metadata_registry}
/// Default synchronized implementation of [ConfigurableEntityMetadataRegistry]
/// that builds and caches [EntityMetadata] descriptors on demand via
/// [EntityMetadataBuilder].
///
/// ### Thread Safety
/// All cache reads and writes are synchronized via JetLeaf's `synchronized`
/// primitive.
///
/// ### Usage Example
/// ```dart
/// final registry = DefaultEntityMetadataRegistry();
/// final metadata = registry.get<User>();
/// print('Table: ${metadata.getTableName()}');
/// ```
///
/// ### See Also
/// - [EntityMetadataRegistry]
/// - [ConfigurableEntityMetadataRegistry]
/// - [EntityMetadataBuilder]
/// {@endtemplate}
final class DefaultEntityMetadataRegistry with EqualsAndHashCode implements ConfigurableEntityMetadataRegistry {
  /// {@template jetleaf_default_entity_metadata_registry_class_handle}
  /// Reflective [Class] handle for [DefaultEntityMetadataRegistry].
  ///
  /// A [Class] is Jetleaf's unified reflection descriptor for a Dart type,
  /// exposing its declaration, annotations, fields and constructors at
  /// runtime. The handle names this concrete registry with `null` as the
  /// protection domain, meaning the current domain, and [PackageNames.DATA] as
  /// its owning package, so reflection utilities can identify it without an
  /// instance.
  ///
  /// ### See Also
  /// - [DefaultEntityMetadataRegistry]
  /// - [EntityMetadataRegistry.CLASS]
  /// {@endtemplate}
  static final Class<DefaultEntityMetadataRegistry> CLASS = Class<DefaultEntityMetadataRegistry>(null, PackageNames.DATA);

  /// {@template jetleaf_default_entity_metadata_registry_instance}
  /// Process-wide shared default registry instance.
  ///
  /// It is the singleton returned by [getSharedInstance] and exposed as
  /// [EntityMetadataRegistry.instance]. Because the registry caches built
  /// metadata, sharing one instance means repeated lookups across the process
  /// reuse the same descriptors.
  ///
  /// ### Notes
  /// The instance is mutable: [setNamingStrategy] and [clear] change its state
  /// for every consumer. Create your own registry when you need isolation.
  ///
  /// ### See Also
  /// - [getSharedInstance]
  /// {@endtemplate}
  static final DefaultEntityMetadataRegistry instance = DefaultEntityMetadataRegistry();

  /// {@template jetleaf_default_entity_metadata_registry_get_shared_instance}
  /// Returns the process-wide shared default registry instance.
  ///
  /// A method form of [instance], useful when a caller expects a factory or
  /// obtains the registry through an interface. Both always return the same
  /// object.
  ///
  /// ### Returns
  /// The shared [DefaultEntityMetadataRegistry]; never `null`.
  /// {@endtemplate}
  static DefaultEntityMetadataRegistry getSharedInstance() => instance;

  /// {@template jetleaf_default_entity_metadata_registry_builder_field}
  /// The [EntityMetadataBuilder] used to construct metadata on cache misses.
  ///
  /// It carries the active [NamingStrategy] and performs the reflective work
  /// of turning an entity class into an [EntityMetadata] descriptor. It is
  /// replaced, not mutated, by [setNamingStrategy], which is why the field is
  /// not `final`.
  ///
  /// ### Notes
  /// Read it through [getNamingStrategy] when you only need the strategy.
  /// {@endtemplate}
  EntityMetadataBuilder _builder;
  /// {@template jetleaf_default_entity_metadata_registry_cache_field}
  /// Cache of built metadata keyed by the entity's runtime [Type].
  ///
  /// Every read and write goes through `synchronized` on this map, so the map
  /// doubles as the lock object for the registry. Keys are entity types and
  /// values are built descriptors. An entry may be
  /// `EntityMetadata<dynamic>` when it was created by [getForType]; [get]
  /// detects that mismatch and rebuilds with the precise type instead of
  /// casting it.
  ///
  /// ### See Also
  /// - [clear]
  /// - [evict]
  /// {@endtemplate}
  final Map<Type, EntityMetadata<dynamic>> _cache = {};

  /// {@template jetleaf_default_entity_metadata_registry_constructor}
  /// Creates a registry, optionally backed by a custom [builder].
  ///
  /// ### Parameters
  /// - [builder]: the metadata builder to use. When omitted, a default
  ///   `const EntityMetadataBuilder()` is created, which uses
  ///   [NamingStrategy.snakeCase].
  ///
  /// ### Example
  /// ```dart
  /// final registry = DefaultEntityMetadataRegistry();
  /// final customized = DefaultEntityMetadataRegistry(
  ///   EntityMetadataBuilder(namingStrategy: NamingStrategy.camelCase),
  /// );
  /// ```
  /// {@endtemplate}
  DefaultEntityMetadataRegistry([EntityMetadataBuilder? builder])
      : _builder = builder ?? const EntityMetadataBuilder();

  @override
  NamingStrategy getNamingStrategy() => _builder.getNamingStrategy();

  @override
  void setNamingStrategy(NamingStrategy namingStrategy) {
    synchronized(_cache, () {
      _builder = EntityMetadataBuilder(namingStrategy: namingStrategy);
      _cache.clear();
    });
  }

  @override
  bool contains(Type entityType) {
    return synchronized(_cache, () => _cache.containsKey(entityType));
  }

  @override
  EntityMetadata<T> get<T>() {
    return synchronized(_cache, () {
      final cached = _cache[T];
      // A cached entry may have been created through [getForType] as
      // `EntityMetadata<dynamic>`. Generic metadata is invariant, so casting
      // it to `EntityMetadata<T>` would fail; rebuild it with the precise
      // type instead of reusing the mismatched instance.
      if (cached != null && cached.getEntityType() == T) {
        return cached as EntityMetadata<T>;
      }

      final built = _builder.build<T>(Class<T>());
      _cache[T] = built;
      return built;
    });
  }

  @override
  EntityMetadata<dynamic> getForType(Type type) {
    return synchronized(_cache, () {
      final cached = _cache[type];
      if (cached != null) {
        return cached;
      }

      final Class<dynamic> entityClass = Class.forName(type.toString());
      final built = _builder.build(entityClass);
      _cache[type] = built;
      return built;
    });
  }

  @override
  void register(EntityMetadata<dynamic> metadata) {
    synchronized(_cache, () {
      _cache[metadata.getEntityType()] = metadata;
    });
  }

  @override
  void clear() {
    synchronized(_cache, _cache.clear);
  }

  /// {@template jetleaf_default_entity_metadata_registry_evict}
  /// Removes the cached metadata for [entityType].
  ///
  /// Unlike [clear], which empties the whole cache, this drops a single entry
  /// so the next lookup for [entityType] rebuilds it from current reflection
  /// data. It is used when a class definition changed but the rest of the
  /// cache is still valid, for example during hot reload.
  ///
  /// ### Parameters
  /// - [entityType]: the runtime type whose entry should be discarded.
  ///
  /// ### Behavior
  /// Synchronized with other registry access; a missing key is ignored.
  /// {@endtemplate}
  void evict(Type entityType) {
    synchronized(_cache, () {
      _cache.remove(entityType);
    });
  }

  @override
  List<Object?> equalizedProperties() => [_builder, runtimeType];
}