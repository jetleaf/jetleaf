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

import '../base/database_dialect.dart';
import './dialect_contributor.dart';
import './dialect_registry.dart';

/// {@template default_dialect_registry_built_in_dialect_contributors}
/// The [DialectContributor]s shipped by `jetleaf_data` itself.
///
/// Core is engine-free, so this list is empty. Engine packages contribute
/// their dialects through [DataConfigurer]s or by passing their contributors
/// to [DefaultDialectRegistry.defaults]. It is the default value of the
/// `contributors` parameter of that factory, so a caller who supplies nothing
/// gets a registry with no dialects and no URL patterns.
///
/// ### See Also
/// - [DialectContributor]
/// - [DefaultDialectRegistry.defaults]
/// {@endtemplate}
const List<DialectContributor> _BUILT_IN_DIALECT_CONTRIBUTORS = <DialectContributor>[];

/// {@template jetleaf_default_dialect_registry}
/// Default synchronized implementation of [ConfigurableDialectRegistry].
///
/// Core is engine-free, so nothing is pre-registered by
/// [DefaultDialectRegistry.defaults] or [DefaultDialectRegistry.instance]
/// unless contributors are supplied. [DefaultDialectRegistry.defaults] asks a
/// list of [DialectContributor]s to register their dialects and URL patterns,
/// so an engine package can supply its own contributor without touching this
/// class. For example, `jetleaf_data_sql` and `jetleaf_data_mongo` provide the
/// SQL and document contributors.
///
/// The registry keeps a map of lower-case names to dialect factories, an
/// ordered list of URL patterns and an optional default name. Every access to
/// the factory map is wrapped in `synchronized`, so concurrent callers in the
/// same isolate never observe a partially updated map. Names are
/// case-insensitive and aliases such as `postgres` and `mongo` are ordinary
/// entries.
///
/// ### Usage Example
/// ```dart
/// final registry = DefaultDialectRegistry.defaults(
///   contributors: [MongoDialectContributor()],
/// );
/// final dialect = registry.forUrl('mongodb://localhost:27017/app');
/// ```
///
/// ### Contract and invariants
/// - A lookup by name constructs a new dialect from the stored factory.
/// - URL resolution tries registered patterns in insertion order; a registry
///   without patterns cannot infer a dialect from a URL.
/// - The default dialect is honoured only while its name is registered.
/// - [clear] removes factories but leaves URL patterns and the default name.
///
/// ### See Also
/// - [DialectRegistry]
/// - [ConfigurableDialectRegistry]
/// - [DatabaseDialect]
/// {@endtemplate}
final class DefaultDialectRegistry with EqualsAndHashCode implements ConfigurableDialectRegistry {
  /// {@template default_dialect_registry_class}
  /// Reflective [Class] handle for [DefaultDialectRegistry].
  ///
  /// The runtime type system identifies types by [Class] descriptors instead
  /// of raw Dart `Type` objects. This handle is registered under
  /// [PackageNames.DATA] so the application context and the generated AOT
  /// registry can find the concrete registry class by name. The protection
  /// domain is `null`, meaning the current domain.
  ///
  /// ### See Also
  /// - [DialectRegistry.CLASS]
  /// {@endtemplate}
  static final Class<DefaultDialectRegistry> CLASS = Class<DefaultDialectRegistry>(null, PackageNames.DATA);

  /// {@template default_dialect_registry_instance}
  /// Process-wide shared default registry instance.
  ///
  /// Initialized lazily on first access by [DefaultDialectRegistry.defaults].
  /// It is a single mutable object per
  /// isolate: registrations made through it are visible to every component
  /// that uses it, including [DialectRegistry.instance]. Prefer a private
  /// [DefaultDialectRegistry] in tests to avoid cross-test leakage.
  ///
  /// ### See Also
  /// - [getSharedInstance]
  /// - [DefaultDialectRegistry.defaults]
  /// {@endtemplate}
  static final DefaultDialectRegistry instance = DefaultDialectRegistry.defaults();

  /// {@template default_dialect_registry_get_shared_instance}
  /// Returns the process-wide shared default registry.
  ///
  /// Equivalent to reading [instance]; provided for symmetry with the other
  /// JetLeaf registries that expose `getSharedInstance()`.
  ///
  /// ### Returns
  /// The shared mutable [DefaultDialectRegistry], never `null`.
  ///
  /// ### See Also
  /// - [instance]
  /// {@endtemplate}
  static DefaultDialectRegistry getSharedInstance() => instance;

  /// {@template default_dialect_registry_factories}
  /// Maps a lower-case dialect name (or alias) to the factory that creates it.
  ///
  /// Entries are added by [register] and removed by [unregister] and [clear].
  /// Every access goes through `synchronized` on this map because it is shared
  /// mutable state. Factories rather than instances are stored so that each
  /// [getDialect] call can build a fresh, connection-free dialect.
  /// {@endtemplate}
  final Map<String, DatabaseDialect Function()> _factories = {};

  /// {@template default_dialect_registry_url_patterns}
  /// Ordered URL matchers consulted by [getDialectForUrl].
  ///
  /// Each entry pairs a [RegExp] with a lower-case dialect name, added by
  /// [registerUrlPattern] (usually from a [DialectContributor]). The list is
  /// scanned in insertion order and the first matching pattern wins. It is
  /// guarded by `synchronized` on the list itself and is not cleared by
  /// [clear].
  /// {@endtemplate}
  final List<MapEntry<RegExp, String>> _urlPatterns = [];

  /// {@template default_dialect_registry_default_dialect_name}
  /// The lower-case name configured by [setDefaultDialect], or `null`.
  ///
  /// [getDefaultDialect] uses it only while the name is still registered;
  /// otherwise it falls back to the single registered dialect, if any. It is
  /// not cleared by [clear].
  /// {@endtemplate}
  String? _defaultDialectName;

  /// {@template default_dialect_registry_constructor}
  /// Creates an empty registry.
  ///
  /// The new instance has no dialect factories, no URL patterns and no
  /// default dialect. Use [DefaultDialectRegistry.defaults] (or [instance])
  /// when engine contributors should be applied.
  ///
  /// ### Example
  /// ```dart
  /// final registry = DefaultDialectRegistry();
  /// print(registry.getNames()); // []
  /// ```
  ///
  /// ### See Also
  /// - [DefaultDialectRegistry.defaults]
  /// {@endtemplate}
  DefaultDialectRegistry();

  /// {@template default_dialect_registry_defaults}
  /// Creates a [DefaultDialectRegistry] populated by [contributors].
  ///
  /// Each contributor is applied through [registerContributor], which lets it
  /// register dialect names, aliases and URL patterns. Core is engine-free, so
  /// the default [contributors] list is empty; engine packages pass their own
  /// contributors, for example `SqlDialectContributor` from
  /// `jetleaf_data_sql` or `MongoDialectContributor` from `jetleaf_data_mongo`.
  ///
  /// No default dialect is configured. Each call creates an independent
  /// registry, so registrations on one do not affect another.
  ///
  /// ### Parameters
  /// - [contributors]: the contributors to apply, in order. Pass an empty
  ///   iterable to build a registry with no dialects and no URL patterns.
  ///
  /// ### Returns
  /// A new mutable registry holding the contributed factories.
  ///
  /// ### Example
  /// ```dart
  /// final registry = DefaultDialectRegistry.defaults(
  ///   contributors: [MongoDialectContributor()],
  /// );
  /// print(registry.supports('mongo')); // true
  /// ```
  ///
  /// ### See Also
  /// - [DefaultDialectRegistry]
  /// - [instance]
  /// {@endtemplate}
  factory DefaultDialectRegistry.defaults({
    Iterable<DialectContributor> contributors = _BUILT_IN_DIALECT_CONTRIBUTORS,
  }) {
    final registry = DefaultDialectRegistry();
    for (final contributor in contributors) {
      registry.registerContributor(contributor);
    }
    return registry;
  }

  @override
  void registerContributor(DialectContributor contributor) => contributor.contribute(this);

  @override
  void registerDialect(DatabaseDialect dialect, {
    Iterable<String> aliases = const [],
  }) {
    register(dialect.getName(), () => dialect);
    for (final alias in aliases) {
      register(alias, () => dialect);
    }
  }

  @override
  void register(String name, DatabaseDialect Function() factory) {
    synchronized(_factories, () {
      _factories[name.toLowerCase()] = factory;
    });
  }

  @override
  void registerUrlPattern(RegExp pattern, String dialectName) {
    synchronized(_urlPatterns, () => _urlPatterns.add(MapEntry(pattern, dialectName.toLowerCase())));
  }

  @override
  void setDefaultDialect(String? name) {
    _defaultDialectName = name?.toLowerCase();
  }

  @override
  DatabaseDialect? getDefaultDialect() {
    final name = _defaultDialectName;
    if (name != null && supports(name)) {
      return getDialect(name);
    }

    final names = getNames();
    return names.length == 1 ? getDialect(names.single) : null;
  }

  @override
  void unregister(String name) {
    synchronized(_factories, () {
      _factories.remove(name.toLowerCase());
    });
  }

  @override
  void clear() {
    synchronized(_factories, _factories.clear);
  }

  @override
  bool supports(String name) => synchronized(_factories, () => _factories.containsKey(name.toLowerCase()));

  @override
  List<String> getNames() => synchronized(_factories, () => _factories.keys.toList()..sort());

  @override
  DatabaseDialect getDialect(String name) {
    final factory = synchronized(
      _factories,
      () => _factories[name.toLowerCase()],
    );
    if (factory == null) {
      throw IllegalArgumentException('Unknown dialect "$name". Available: ${getNames().join(', ')}');
    }
    return factory();
  }

  @override
  DatabaseDialect get(String name) => getDialect(name);

  @override
  DatabaseDialect getDialectForUrl(String url) {
    final custom = synchronized(_urlPatterns, () {
      for (final entry in _urlPatterns) {
        if (entry.key.hasMatch(url)) return entry.value;
      }
      return null;
    });
    if (custom != null) {
      return getDialect(custom);
    }

    throw IllegalArgumentException('Cannot infer a dialect from url "$url". Register one with DialectRegistry.register()');
  }

  @override
  DatabaseDialect forUrl(String url) => getDialectForUrl(url);

  @override
  List<Object?> equalizedProperties() => [getNames(), runtimeType];
}