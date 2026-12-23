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

import '../base/database_dialect.dart';
import './default_dialect_registry.dart';
import './dialect_contributor.dart';

/// {@template jetleaf_dialect_registry}
/// Registry contract for resolving [DatabaseDialect] instances by engine name
/// or connection URL.
///
/// A dialect registry is the lookup table that connects a repository, a data
/// configuration or a connection string to the concrete [DatabaseDialect] that
/// knows how to render queries, escape identifiers and build schema statements
/// for one database engine. Names are matched case-insensitively, and a name
/// maps to a factory rather than to a shared dialect object, so every lookup
/// may return a fresh instance.
///
/// Two factories create the standard implementation:
/// - [DialectRegistry] builds an empty registry.
/// - [DialectRegistry.defaults] applies the supplied [DialectContributor]s
///   (none by default).
///
/// ### Contract and invariants
/// - [supports] and [getNames] describe the same registration set: a name is
///   listed by [getNames] exactly when [supports] returns `true` for it.
/// - [getDialect] throws [IllegalArgumentException] for an unknown name; use
///   [supports] first when the name is untrusted.
/// - [getDefaultDialect] may return `null`; callers must handle that case.
/// - Names are case-insensitive: `'MySQL'` and `'mysql'` address the same
///   registration.
///
/// ### See Also
/// - [ConfigurableDialectRegistry] for the mutation operations.
/// - [DefaultDialectRegistry] for the built-in implementation.
/// - [DatabaseDialect] for the resolved contract.
/// {@endtemplate}
abstract interface class DialectRegistry {
  /// {@template dialect_registry_class}
  /// Reflective [Class] handle for [DialectRegistry].
  ///
  /// The runtime type system identifies types by [Class] descriptors instead
  /// of raw Dart `Type` objects. This handle is registered under
  /// [PackageNames.DATA] so the application context and the generated AOT
  /// registry can find this interface by name when resolving dependencies.
  ///
  /// ### Notes
  /// The descriptor has no protection domain (`null`), so it inherits the
  /// current one. It describes the interface, not a usable instance; use
  /// [instance] or a factory to obtain a registry.
  ///
  /// ### See Also
  /// - [DialectRegistry]
  /// - [ConfigurableDialectRegistry.CLASS]
  /// {@endtemplate}
  static final Class<DialectRegistry> CLASS = Class<DialectRegistry>(null, PackageNames.DATA);

  /// {@template dialect_registry_instance}
  /// Shared process-wide [DefaultDialectRegistry] instance.
  ///
  /// Delegates to [DefaultDialectRegistry.instance], which is created by
  /// [DefaultDialectRegistry.defaults] on first access. Because it is a lazily
  /// initialized
  /// `static final`, the underlying registry is constructed once per isolate.
  ///
  /// Use it when you need the framework defaults without an application
  /// context. It is mutable shared state: registrations made through it are
  /// visible everywhere in the isolate, so tests and isolated components
  /// should build a private registry with [DefaultDialectRegistry] instead.
  ///
  /// ### See Also
  /// - [getSharedInstance]
  /// - [DefaultDialectRegistry.instance]
  /// {@endtemplate}
  static final DefaultDialectRegistry instance = DefaultDialectRegistry.instance;

  /// {@template dialect_registry_get_shared_instance}
  /// Returns the shared process-wide [DefaultDialectRegistry] instance.
  ///
  /// Equivalent to reading [instance]; the method exists so callers can use
  /// the same `getSharedInstance()` idiom as the other Jetleaf registries
  /// (for example `EntityMetadataRegistry` and `TypeConverterRegistry`).
  ///
  /// ### Returns
  /// The same mutable registry exposed by [instance], never `null`.
  ///
  /// ### See Also
  /// - [instance]
  /// - [DefaultDialectRegistry.getSharedInstance]
  /// {@endtemplate}
  static DefaultDialectRegistry getSharedInstance() => DefaultDialectRegistry.getSharedInstance();

  /// {@template dialect_registry_factory}
  /// Creates an empty [DefaultDialectRegistry].
  ///
  /// This is a redirecting factory: `DialectRegistry()` constructs a
  /// [DefaultDialectRegistry] with no registered dialects, no URL patterns and
  /// no default. Register what you need through the
  /// [ConfigurableDialectRegistry] methods before resolving anything. When the
  /// call site is meant to configure the registry, prefer
  /// `ConfigurableDialectRegistry()`: it returns the same implementation with
  /// the mutable contract as its static type, so no cast is needed.
  ///
  /// Use [DialectRegistry.defaults] instead when you want a registry built
  /// from a set of engine contributors.
  ///
  /// ### Example
  /// ```dart
  /// final registry = DialectRegistry();
  /// print(registry.getNames()); // []
  /// ```
  ///
  /// ### See Also
  /// - [DialectRegistry.defaults]
  /// - [DefaultDialectRegistry]
  /// {@endtemplate}
  factory DialectRegistry() = DefaultDialectRegistry;

  /// {@template dialect_registry_defaults_factory}
  /// Creates a [DefaultDialectRegistry] populated by [DialectContributor]s.
  ///
  /// This is a redirecting factory to [DefaultDialectRegistry.defaults]. Core
  /// is engine-free, so the default contributor list is empty; engine packages
  /// such as `jetleaf_data_sql` and `jetleaf_data_mongo` supply their own
  /// contributors. It has no default dialect set.
  ///
  /// Each call returns an independent registry, so registering a custom
  /// dialect on one does not affect another.
  ///
  /// ### Returns
  /// A new mutable registry containing the contributed dialect factories.
  ///
  /// ### Example
  /// ```dart
  /// final registry = DialectRegistry.defaults();
  /// print(registry.supports('postgresql')); // true
  /// ```
  ///
  /// ### See Also
  /// - [DialectRegistry]
  /// - [DefaultDialectRegistry.defaults]
  /// {@endtemplate}
  factory DialectRegistry.defaults() = DefaultDialectRegistry.defaults;

  /// {@template dialect_registry_supports}
  /// Returns `true` if a dialect is registered under [name].
  ///
  /// The lookup is case-insensitive (`'SQLite'` matches a registration made as
  /// `'sqlite'`). It only checks registration; it does not instantiate the
  /// dialect, so it is cheap and never throws.
  ///
  /// ### Parameters
  /// - [name]: the engine name or alias to test.
  ///
  /// ### Returns
  /// `true` when the name is registered, `false` otherwise.
  ///
  /// ### See Also
  /// - [getNames]
  /// - [getDialect]
  /// {@endtemplate}
  bool supports(String name);

  /// {@template dialect_registry_get_names}
  /// Returns the sorted list of all registered dialect names.
  ///
  /// The result is a snapshot: mutating it does not change the registry.
  /// Aliases are listed individually (`postgres` next to `postgresql`),
  /// because each alias is its own registration. Sorting makes the output
  /// stable for diagnostics and for the error message raised by [getDialect].
  ///
  /// ### Returns
  /// A new alphabetically sorted list; empty when nothing is registered.
  ///
  /// ### See Also
  /// - [supports]
  /// {@endtemplate}
  List<String> getNames();

  /// {@template dialect_registry_get_dialect}
  /// Resolves the [DatabaseDialect] registered under [name].
  ///
  /// The registry stores factories, not instances, so each call constructs a
  /// new dialect object. Dialects are expected to be lightweight and stateless
  /// with respect to connections, which makes that safe.
  ///
  /// ### Parameters
  /// - [name]: the engine name or alias, matched case-insensitively.
  ///
  /// ### Returns
  /// A freshly constructed dialect for the registration.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [name] is not registered; the message
  /// lists the available names from [getNames].
  ///
  /// ### See Also
  /// - [get]
  /// - [supports]
  /// {@endtemplate}
  DatabaseDialect getDialect(String name);

  /// {@template dialect_registry_get}
  /// Alias for [getDialect].
  ///
  /// Provides a shorter call site (`registry.get('mysql')`) for code that
  /// already holds a registry and wants a dialect by name. It has exactly the
  /// same lookup, case-insensitivity and failure behaviour as [getDialect],
  /// including the [IllegalArgumentException] for unknown names.
  ///
  /// ### Parameters
  /// - [name]: the engine name or alias, matched case-insensitively.
  ///
  /// ### Returns
  /// A freshly constructed dialect for the registration.
  ///
  /// ### See Also
  /// - [getDialect]
  /// - [forUrl]
  /// {@endtemplate}
  DatabaseDialect get(String name);

  /// {@template dialect_registry_get_dialect_for_url}
  /// Infers the [DatabaseDialect] that matches a connection [url].
  ///
  /// This is how a repository or data configuration turns a driver URL into a
  /// dialect without being told the engine. Implementations inspect the URL
  /// text; [DefaultDialectRegistry] consults the URL patterns registered by
  /// [DialectContributor]s (or directly through
  /// [ConfigurableDialectRegistry.registerUrlPattern]) in registration order.
  /// A plain registry without patterns cannot infer a dialect.
  ///
  /// ### Parameters
  /// - [url]: the connection string, such as
  ///   `jdbc:postgresql://localhost:5432/app`.
  ///
  /// ### Returns
  /// The dialect resolved from the matched registration.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when no pattern matches, or when the matched
  /// name is no longer registered.
  ///
  /// ### See Also
  /// - [forUrl]
  /// - [getDialect]
  /// {@endtemplate}
  DatabaseDialect getDialectForUrl(String url);

  /// {@template dialect_registry_for_url}
  /// Alias for [getDialectForUrl].
  ///
  /// Convenience form for callers that already hold a URL and want the
  /// matching dialect (`registry.forUrl(url)`). It shares the inference rules
  /// and the [IllegalArgumentException] failure of [getDialectForUrl].
  ///
  /// ### Parameters
  /// - [url]: the connection string.
  ///
  /// ### Returns
  /// The dialect inferred from [url].
  ///
  /// ### See Also
  /// - [getDialectForUrl]
  /// - [get]
  /// {@endtemplate}
  DatabaseDialect forUrl(String url);

  /// {@template dialect_registry_get_default_dialect}
  /// Returns the configured default dialect, or the only registered dialect.
  ///
  /// Resolution order:
  /// 1. If a default name was configured and is still registered, its dialect
  ///    is returned.
  /// 2. Otherwise, if exactly one name is registered, that dialect is
  ///    returned.
  /// 3. Otherwise `null`.
  ///
  /// ### Returns
  /// The default dialect, or `null` when no default is configured and the
  /// registry is empty or has more than one registration (ambiguous).
  ///
  /// ### See Also
  /// - [ConfigurableDialectRegistry.setDefaultDialect]
  /// {@endtemplate}
  DatabaseDialect? getDefaultDialect();
}

/// {@template jetleaf_configurable_dialect_registry}
/// Configurable extension of [DialectRegistry] supporting dynamic dialect
/// registration, removal, and clearing.
///
/// Implementations such as [DefaultDialectRegistry] are mutable: callers
/// register factories by name, add URL patterns for automatic inference, set a
/// default dialect, and remove registrations again. Every name is normalized
/// to lower case, so registrations are case-insensitive.
///
/// This is the contract used from a configuration class to add a custom
/// engine, and from tests to build isolated registries.
///
/// ### Contract and invariants
/// - Registering an existing name replaces its factory.
/// - [unregister] and [clear] remove factories only; implementations may keep
///   URL patterns and the configured default name, so a cleared registry can
///   still try to resolve a URL.
/// - A dialect registered under several names through [registerDialect] is
///   reached by each alias through the same factory; every lookup constructs a
///   new instance.
///
/// ### See Also
/// - [DialectRegistry]
/// - [DefaultDialectRegistry]
/// {@endtemplate}
abstract interface class ConfigurableDialectRegistry implements DialectRegistry {
  /// {@template configurable_dialect_registry_class}
  /// Reflective [Class] handle for [ConfigurableDialectRegistry].
  ///
  /// Registered under [PackageNames.DATA], it lets the application context and
  /// the generated AOT registry identify this interface when a component asks
  /// for a configurable registry. The protection domain is `null`, meaning the
  /// current domain.
  ///
  /// ### See Also
  /// - [DialectRegistry.CLASS]
  /// {@endtemplate}
  static final Class<ConfigurableDialectRegistry> CLASS = Class<ConfigurableDialectRegistry>(null, PackageNames.DATA);

  /// {@template configurable_dialect_registry_factory}
  /// Creates an empty mutable [DefaultDialectRegistry].
  ///
  /// This is the contribution-oriented counterpart of `DialectRegistry()`:
  /// the expression is statically typed as [ConfigurableDialectRegistry], so
  /// the registry's `register`, `registerDialect`, `registerUrlPattern`,
  /// `setDefaultDialect`, `unregister` and `clear` methods are callable without
  /// a cast. It is a redirecting factory to [DefaultDialectRegistry], so the
  /// returned object is the same implementation `DialectRegistry()` builds.
  ///
  /// Use `DialectRegistry()` when you only resolve dialects; use this factory
  /// when you configure them, for example in a [DataConfigurer] or a driver
  /// bootstrap.
  ///
  /// ### Returns
  /// A new, empty registry with no dialect names, URL patterns or default.
  ///
  /// ### Example
  /// ```dart
  /// final registry = ConfigurableDialectRegistry();
  /// registry.register('sqlite', SqliteDialect.new);
  /// ```
  ///
  /// ### See Also
  /// - [DialectRegistry]
  /// - [DefaultDialectRegistry]
  /// {@endtemplate}
  factory ConfigurableDialectRegistry() = DefaultDialectRegistry;

  /// {@template configurable_dialect_registry_register_contributor}
  /// Applies [contributor] to this registry.
  ///
  /// This is the self-registration entry point of the dialect SPI: the
  /// contributor registers its dialect factories, aliases and URL patterns by
  /// calling [register], [registerDialect] and [registerUrlPattern] on this
  /// registry. Engine packages call it from their configuration code so the
  /// core registry does not need to know about them.
  ///
  /// ### Parameters
  /// - [contributor]: the contributor to apply. Its [DialectContributor.getName]
  ///   is an identifier; the actual registrations are made by
  ///   [DialectContributor.contribute].
  ///
  /// ### Behavior
  /// Applying the same contributor twice is allowed: names are replaced and
  /// URL patterns are appended a second time.
  ///
  /// ### See Also
  /// - [DialectContributor]
  /// {@endtemplate}
  void registerContributor(DialectContributor contributor);

  /// {@template configurable_dialect_registry_register}
  /// Registers [factory] under [name].
  ///
  /// The name is normalized to lower case, so `'MySQL'` and `'mysql'` are the
  /// same registration. Registering an existing name replaces the previous
  /// factory rather than adding a duplicate. The factory is stored, not
  /// called: a new dialect is produced on each [getDialect].
  ///
  /// ### Parameters
  /// - [name]: the engine name or alias to register.
  /// - [factory]: produces a [DatabaseDialect] on demand; it should be cheap
  ///   and return an equivalent dialect every time.
  ///
  /// ### See Also
  /// - [registerDialect]
  /// - [unregister]
  /// {@endtemplate}
  void register(String name, DatabaseDialect Function() factory);

  /// {@template configurable_dialect_registry_register_dialect}
  /// Registers a concrete [dialect] under its own name and optional
  /// [aliases].
  ///
  /// The primary name is [DatabaseDialect.getName]. Every alias points to the
  /// same dialect object (the factory closes over [dialect]), which is useful
  /// for short forms such as `postgres` for `postgresql` or `mongo` for
  /// `mongodb`.
  ///
  /// ### Parameters
  /// - [dialect]: the dialect instance whose name and behaviour are registered.
  /// - [aliases]: additional names for the same dialect; empty by default.
  ///
  /// ### See Also
  /// - [register]
  /// {@endtemplate}
  void registerDialect(DatabaseDialect dialect, {Iterable<String> aliases = const []});

  /// {@template configurable_dialect_registry_register_url_pattern}
  /// Registers [pattern] so matching URLs resolve to [dialectName].
  ///
  /// When [getDialectForUrl] runs, patterns are consulted in registration
  /// order, and the first registered match wins. [dialectName] is
  /// normalized to lower case but must already be registered when a URL
  /// matches, otherwise resolution fails.
  ///
  /// ### Parameters
  /// - [pattern]: a regular expression tested against the full URL.
  /// - [dialectName]: the registered dialect name to return on a match.
  ///
  /// ### See Also
  /// - [getDialectForUrl]
  /// {@endtemplate}
  void registerUrlPattern(RegExp pattern, String dialectName);

  /// {@template configurable_dialect_registry_set_default_dialect}
  /// Sets (or clears) the default dialect name.
  ///
  /// [name] is normalized to lower case. Passing `null` clears the default.
  /// The name is not validated here: if it is not registered, the default is
  /// ignored by [getDefaultDialect] until a matching registration exists.
  ///
  /// ### Parameters
  /// - [name]: the dialect name to prefer, or `null` to clear it.
  ///
  /// ### See Also
  /// - [getDefaultDialect]
  /// {@endtemplate}
  void setDefaultDialect(String? name);

  /// {@template configurable_dialect_registry_unregister}
  /// Removes the dialect registration for [name].
  ///
  /// [name] is matched case-insensitively. Removing a name that is not
  /// registered is a no-op; no error is raised. URL patterns that point at the
  /// removed name are not removed, so a matching URL fails to resolve until
  /// the name is registered again.
  ///
  /// ### Parameters
  /// - [name]: the engine name or alias to remove.
  ///
  /// ### See Also
  /// - [register]
  /// - [clear]
  /// {@endtemplate}
  void unregister(String name);

  /// {@template configurable_dialect_registry_clear}
  /// Removes all dialect registrations.
  ///
  /// Only the name-to-factory entries are removed. In [DefaultDialectRegistry]
  /// the registered URL patterns and the configured default name survive, so
  /// [getNames] is empty afterwards while [getDialectForUrl] may still match a
  /// pattern and then fail because its dialect is gone.
  ///
  /// ### See Also
  /// - [unregister]
  /// {@endtemplate}
  void clear();
}