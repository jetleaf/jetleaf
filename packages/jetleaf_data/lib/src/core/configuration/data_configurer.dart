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

import '../context/repository_context.dart';
import '../../dialect/registry/dialect_registry.dart';
import '../../mapping/entity_metadata_registry.dart';
import '../../mapping/type_converter_registry.dart';

/// {@template jetleaf_data_configurer}
/// Abstract extension point for customizing the Jetleaf Data subsystem at
/// application startup.
///
/// Applications or driver plugins implement or extend [DataConfigurer] and
/// register it as a pod to:
/// - Register custom [DatabaseDialect]s in the [DialectRegistry]
/// - Register custom [TypeConverter]s in the [TypeConverterRegistry]
/// - Pre-register or customize [EntityMetadata] in the [EntityMetadataRegistry]
/// - Customize the [ConfigurableRepositoryContext]
///
/// ### Usage Example
/// ```dart
/// @Service()
/// class CustomDataConfigurer extends DataConfigurer {
///   @override
///   void configureTypeConverters(TypeConverterRegistry registry) {
///     registry.register(const BoolConverter());
///   }
///
///   @override
///   void configureDialects(ConfigurableDialectRegistry registry) {
///     registry.registerDialect(const PostgreSqlDialect(), aliases: ['pg']);
///   }
/// }
/// ```
/// {@endtemplate}
abstract class DataConfigurer {
  /// {@template jetleaf_data_configurer_class}
  /// Reflective [Class] handle for [DataConfigurer].
  ///
  /// A [Class] is Jetleaf's runtime type descriptor. The application context
  /// and the generated AOT registry use this handle to find every registered
  /// configurer and call its hooks without importing the concrete subclass. It
  /// has no instance and belongs to [PackageNames.DATA].
  ///
  /// ### See Also
  /// - [DataConfigurer]
  /// {@endtemplate}
  static final Class<DataConfigurer> CLASS = Class<DataConfigurer>(null, PackageNames.DATA);

  /// {@template jetleaf_data_configurer_constructor}
  /// Const constructor for subclasses.
  ///
  /// [DataConfigurer] holds no state, so subclasses can be `const` and call
  /// this constructor through their superclass initializer. Constructing a
  /// configurer registers nothing by itself: the hooks run only when the
  /// application context calls them on a registered pod.
  ///
  /// ### Example
  /// ```dart
  /// class MyConfigurer extends DataConfigurer {
  ///   const MyConfigurer();
  /// }
  /// ```
  ///
  /// ### See Also
  /// - [DataConfigurer]
  /// {@endtemplate}
  const DataConfigurer();

  /// {@template jetleaf_data_configurer_configure_dialects}
  /// Hook for registering or overriding database dialects in [registry].
  ///
  /// The Jetleaf Data subsystem calls it during startup, before repositories
  /// resolve their dialect, so a configurer can add a driver's
  /// [DatabaseDialect] or replace a built-in one. The default implementation
  /// does nothing.
  ///
  /// ### Parameters
  /// - [registry]: the configurable dialect registry for this application.
  ///   Registrations are visible to every component that later resolves a
  ///   dialect from it.
  ///
  /// ### Behavior
  /// - Override it to call the registry's registration methods. Avoid
  ///   resolving dialects here unless every registration has already run.
  /// - Exceptions propagate and abort startup.
  ///
  /// ### Example
  /// ```dart
  /// @override
  /// void configureDialects(ConfigurableDialectRegistry registry) {
  ///   registry.registerDialect(const PostgreSqlDialect(), aliases: ['pg']);
  /// }
  /// ```
  ///
  /// ### See Also
  /// - [ConfigurableDialectRegistry]
  /// - [DialectRegistry]
  /// {@endtemplate}
  void configureDialects(ConfigurableDialectRegistry registry) {}

  /// {@template jetleaf_data_configurer_configure_type_converters}
  /// Hook for registering custom attribute ↔ column type converters in
  /// [registry].
  ///
  /// Converters translate entity attribute values to their database
  /// representation and back. The subsystem calls this hook during startup so
  /// an application can add converters for its own value types before any
  /// entity is mapped. The default implementation does nothing.
  ///
  /// ### Parameters
  /// - [registry]: the type converter registry for this application. The
  ///   registry on this hook is the read-write contract; `register` adds or
  ///   replaces converters.
  ///
  /// ### Behavior
  /// - Registration is order-sensitive: converters are consulted in priority
  ///   order, and `register` accepts an `append` flag to control placement.
  /// - Exceptions propagate and abort startup.
  ///
  /// ### Example
  /// ```dart
  /// @override
  /// void configureTypeConverters(TypeConverterRegistry registry) {
  ///   registry.register(const BoolConverter());
  /// }
  /// ```
  ///
  /// ### See Also
  /// - [TypeConverterRegistry]
  /// - [TypeConverter]
  /// {@endtemplate}
  void configureTypeConverters(TypeConverterRegistry registry) {}

  /// {@template jetleaf_data_configurer_configure_entity_metadata}
  /// Hook for pre-registering or inspecting entity metadata in [registry].
  ///
  /// Metadata describes one mapped entity: its table, columns, identifier and
  /// relationship mapping. The subsystem calls this hook during startup so an
  /// application can warm the registry, inspect what is already known, or react
  /// to the active naming strategy. The default implementation does nothing.
  ///
  /// ### Parameters
  /// - [registry]: the entity metadata registry for this application. This
  ///   hook receives the read-only contract, so it can look entries up but not
  ///   register or clear them.
  ///
  /// ### Behavior
  /// - Lookups build and cache metadata on first access; calling them here
  ///   makes later mapping cheaper.
  /// - Exceptions propagate and abort startup.
  ///
  /// ### Example
  /// ```dart
  /// @override
  /// void configureEntityMetadata(EntityMetadataRegistry registry) {
  ///   final naming = registry.getNamingStrategy();
  ///   // Inspect or log the naming strategy before entities are mapped.
  /// }
  /// ```
  ///
  /// ### See Also
  /// - [EntityMetadataRegistry]
  /// - [EntityMetadata]
  /// {@endtemplate}
  void configureEntityMetadata(EntityMetadataRegistry registry) {}

  /// {@template jetleaf_data_configurer_configure_repository_context}
  /// Hook for customizing the [ConfigurableRepositoryContext].
  ///
  /// The repository context holds repository definitions, the executor used to
  /// run repository methods, and the type resolver registry that classifies
  /// them. The subsystem calls this hook during startup so an application can
  /// replace any of those before repositories are used. The default
  /// implementation does nothing.
  ///
  /// ### Parameters
  /// - [context]: the configurable context for this application. It exposes
  ///   `addDefinition`, `setExecutor` and `setTypeResolverRegistry`.
  ///
  /// ### Behavior
  /// - Changes affect subsequent repository operations, not calls already in
  ///   flight.
  /// - Exceptions propagate and abort startup.
  ///
  /// ### Example
  /// ```dart
  /// @override
  /// void configureRepositoryContext(ConfigurableRepositoryContext context) {
  ///   context.setTypeResolverRegistry(
  ///     DefaultRepositoryTypeResolverRegistry.standard(),
  ///   );
  /// }
  /// ```
  ///
  /// ### See Also
  /// - [ConfigurableRepositoryContext]
  /// - [RepositoryContext]
  /// {@endtemplate}
  void configureRepositoryContext(ConfigurableRepositoryContext context) {}
}