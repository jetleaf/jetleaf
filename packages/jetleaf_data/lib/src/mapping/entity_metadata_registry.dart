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

import './default_entity_metadata_registry.dart';
import './entity_metadata.dart';
import './naming_strategy.dart';

/// {@template jetleaf_entity_metadata_registry}
/// Read-only registry contract for looking up [EntityMetadata] descriptors by
/// entity [Type] or generic type parameter [T].
///
/// ### See Also
/// - [ConfigurableEntityMetadataRegistry]
/// - [DefaultEntityMetadataRegistry]
/// - [EntityMetadata]
/// {@endtemplate}
abstract interface class EntityMetadataRegistry {
  /// {@template jetleaf_entity_metadata_registry_class_handle}
  /// Reflective [Class] handle for [EntityMetadataRegistry].
  ///
  /// A [Class] is Jetleaf's unified reflection descriptor for a Dart type: it
  /// gives access to the type's declaration, annotations, fields, constructors
  /// and generic arguments at runtime. The framework passes these handles
  /// around instead of raw [Type] values when it needs to resolve annotations
  /// or instantiate the described type.
  ///
  /// The first constructor argument is a protection domain; `null` means the
  /// current domain. The second is [PackageNames.DATA], the package that owns
  /// this interface. The handle names the interface itself, not a loaded
  /// entity class, so do not use it to look up entity classes; use [get] or
  /// [getForType] for that.
  ///
  /// ### See Also
  /// - [EntityMetadataRegistry]
  /// - [EntityMetadata]
  /// {@endtemplate}
  static final Class<EntityMetadataRegistry> CLASS = Class<EntityMetadataRegistry>(null, PackageNames.DATA);

  /// {@template jetleaf_entity_metadata_registry_instance}
  /// Shared default [DefaultEntityMetadataRegistry] instance.
  ///
  /// Convenience access for callers that do not participate in dependency
  /// injection, such as migration tooling or tests. It is the same object
  /// returned by [getSharedInstance] and by
  /// [DefaultEntityMetadataRegistry.instance], so metadata cached through one
  /// reference is visible through the others.
  ///
  /// ### Notes
  /// The registry is mutable, since its cache and naming strategy can change,
  /// so this is a shared singleton rather than a constant. Prefer injecting an
  /// [EntityMetadataRegistry] when you need isolation, for example in tests
  /// that must not pollute the shared cache.
  ///
  /// ### See Also
  /// - [getSharedInstance]
  /// - [DefaultEntityMetadataRegistry]
  /// {@endtemplate}
  static final DefaultEntityMetadataRegistry instance = DefaultEntityMetadataRegistry.instance;

  /// {@template jetleaf_entity_metadata_registry_get_shared_instance}
  /// Returns the shared default [DefaultEntityMetadataRegistry] instance.
  ///
  /// Equivalent to reading [instance], but usable where a method call reads
  /// better, or where a registry factory is expected. It delegates to
  /// [DefaultEntityMetadataRegistry.getSharedInstance], so both entry points
  /// always return the same object.
  ///
  /// ### Returns
  /// The process-wide registry singleton; never `null`.
  ///
  /// ### See Also
  /// - [instance]
  /// {@endtemplate}
  static DefaultEntityMetadataRegistry getSharedInstance() => DefaultEntityMetadataRegistry.getSharedInstance();

  /// {@template jetleaf_entity_metadata_registry_get}
  /// Returns the [EntityMetadata] for entity type [T], building it on first
  /// use.
  ///
  /// This is the typed lookup: callers that know the entity class at compile
  /// time, such as repository implementations and row mappers, write
  /// `registry.get<User>()` and receive `EntityMetadata<User>` without a cast.
  /// Implementations serve the result from a cache keyed by [T] when possible.
  ///
  /// ### Type parameters
  /// - `T`: the entity class; it must be an entity for a build to succeed.
  ///
  /// ### Returns
  /// Metadata whose entity type is exactly [T].
  ///
  /// ### Throws
  /// Implementations may throw a mapping exception when [T] is not an entity
  /// or declares no identifier. [DefaultEntityMetadataRegistry] lets the
  /// builder raise them.
  ///
  /// ### See Also
  /// - [getForType]
  /// - [EntityMetadata]
  /// {@endtemplate}
  EntityMetadata<T> get<T>();

  /// {@template jetleaf_entity_metadata_registry_get_for_type}
  /// Returns the [EntityMetadata] for the runtime [entityType], building it on
  /// first use.
  ///
  /// Use this overload when only a [Type] is available at runtime, for example
  /// when walking classes discovered from the runtime or resolving metadata
  /// for a repository whose entity type was erased. The result is
  /// `EntityMetadata<dynamic>` because the static type parameter is unknown;
  /// callers must tolerate the erased type.
  ///
  /// ### Parameters
  /// - [entityType]: the runtime type of the entity class.
  ///
  /// ### Returns
  /// Metadata describing [entityType]. Implementations cache it under the
  /// same key, so later lookups are cheap.
  ///
  /// ### Throws
  /// Implementations may throw when [entityType] cannot be resolved to an
  /// entity class. [DefaultEntityMetadataRegistry] resolves the name through
  /// [Class.forName] and lets the builder raise a mapping exception.
  ///
  /// ### See Also
  /// - [get]
  /// {@endtemplate}
  EntityMetadata<dynamic> getForType(Type entityType);

  /// {@template jetleaf_entity_metadata_registry_contains}
  /// Reports whether metadata for [entityType] is already registered.
  ///
  /// It answers "would a lookup hit the cache?" without building anything,
  /// which lets callers decide whether to resolve metadata now or defer to a
  /// later lookup.
  ///
  /// ### Parameters
  /// - [entityType]: the runtime type to probe.
  ///
  /// ### Returns
  /// `true` when an entry exists for [entityType], `false` otherwise.
  ///
  /// ### Notes
  /// A `true` result does not guarantee a typed [get] will reuse the entry: a
  /// descriptor cached as `EntityMetadata<dynamic>` still counts as present.
  /// {@endtemplate}
  bool contains(Type entityType);

  /// {@template jetleaf_entity_metadata_registry_get_naming_strategy}
  /// Returns the [NamingStrategy] this registry applies when it builds new
  /// entity metadata.
  ///
  /// The strategy maps Dart class and field names to physical table and column
  /// names. Reading it lets tooling preview the generated names, or decide
  /// whether to override them, before registering metadata.
  ///
  /// ### Returns
  /// The active strategy. [DefaultEntityMetadataRegistry] returns the strategy
  /// of its builder, which defaults to [NamingStrategy.snakeCase].
  ///
  /// ### See Also
  /// - [NamingStrategy]
  /// - [ConfigurableEntityMetadataRegistry.setNamingStrategy]
  /// {@endtemplate}
  NamingStrategy getNamingStrategy();
}

/// {@template jetleaf_configurable_entity_metadata_registry}
/// Configurable extension of [EntityMetadataRegistry] supporting runtime
/// registration of custom [EntityMetadata] descriptors and [NamingStrategy]
/// customization.
/// {@endtemplate}
abstract interface class ConfigurableEntityMetadataRegistry implements EntityMetadataRegistry {
  /// {@template jetleaf_configurable_entity_metadata_registry_class_handle}
  /// Reflective [Class] handle for [ConfigurableEntityMetadataRegistry].
  ///
  /// A [Class] descriptor exposes a Dart type's declaration, annotations and
  /// members at runtime. The handle names this interface with a `null`
  /// protection domain, meaning the current domain, and [PackageNames.DATA]
  /// as its owning package, so reflection utilities can identify the type
  /// without an instance.
  ///
  /// ### See Also
  /// - [ConfigurableEntityMetadataRegistry]
  /// - [EntityMetadataRegistry.CLASS]
  /// {@endtemplate}
  static final Class<ConfigurableEntityMetadataRegistry> CLASS = Class<ConfigurableEntityMetadataRegistry>(null, PackageNames.DATA);

  /// {@template jetleaf_configurable_entity_metadata_registry_register}
  /// Registers pre-built [metadata] in the registry.
  ///
  /// Use it to seed the registry with descriptors produced elsewhere, for
  /// example by a code generator or a test fixture, or to replace the cached
  /// entry for an entity type after it changed.
  /// [DefaultEntityMetadataRegistry] keys the entry by
  /// [EntityMetadata.getEntityType], so registering a second descriptor for
  /// the same type overwrites the first.
  ///
  /// ### Parameters
  /// - [metadata]: the descriptor to store; it must not be `null`.
  ///
  /// ### Behavior
  /// The write is synchronized with other registry access. Afterwards
  /// [contains] returns `true` for that type, and [get] or [getForType]
  /// return the registered descriptor when the requested type matches.
  ///
  /// ### See Also
  /// - [clear]
  /// {@endtemplate}
  void register(EntityMetadata<dynamic> metadata);

  /// {@template jetleaf_configurable_entity_metadata_registry_set_naming_strategy}
  /// Replaces the [NamingStrategy] used when building new entity metadata.
  ///
  /// The strategy decides generated table and column names, so
  /// [DefaultEntityMetadataRegistry] clears its cache when the strategy
  /// changes; stale descriptors are never served. Call it during application
  /// setup, before repositories resolve their metadata.
  ///
  /// ### Parameters
  /// - [namingStrategy]: the strategy to apply to future builds.
  ///
  /// ### Behavior
  /// Already-built metadata objects are unaffected; only entries rebuilt after
  /// this call use the new strategy.
  ///
  /// ### See Also
  /// - [getNamingStrategy]
  /// {@endtemplate}
  void setNamingStrategy(NamingStrategy namingStrategy);

  /// {@template jetleaf_configurable_entity_metadata_registry_clear}
  /// Removes every cached [EntityMetadata] entry.
  ///
  /// Call it when the underlying reflection data or naming strategy changed
  /// and all descriptors must be rebuilt, or between tests that share the
  /// default singleton. The registry stays usable: the next lookup rebuilds
  /// metadata from scratch.
  ///
  /// ### Behavior
  /// The operation is synchronized with other registry access and is a no-op
  /// on an empty cache.
  ///
  /// ### See Also
  /// - [register]
  /// - [DefaultEntityMetadataRegistry.evict]
  /// {@endtemplate}
  void clear();
}