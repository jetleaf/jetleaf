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

import './connection_factory.dart';

/// {@template jetleaf_connection_factory_registry}
/// Named view over every [ConnectionFactory] pod in the application.
///
/// Type-based injection can only deliver one [ConnectionFactory] at a time: a
/// second factory of the same type makes the dependency ambiguous. This
/// registry keeps them all, keyed by pod name, and selects one explicitly.
/// That lets an application talk to several databases in one process, for
/// example a primary relational store plus a reporting or tenant pool.
///
/// The registry itself is not a [ConnectionFactory], so registering it never
/// adds another candidate to [ConnectionFactory] injection. The plain
/// single-factory case keeps working: when exactly one factory is registered,
/// [getDefault] returns it without any configuration.
///
/// ### Contract and invariants
/// - [getNames] and [getFactories] describe the same registration set.
/// - [getDefault] honours an explicitly configured default; otherwise it
///   resolves only when exactly one factory exists.
/// - [get] throws [IllegalArgumentException] for an unknown name.
/// - Lookups are case-insensitive: a pod registered as `mainPool` is reachable
///   as `mainpool`.
///
/// ### See Also
/// - [ConnectionFactory]
/// - [DefaultConnectionFactoryRegistry]
/// {@endtemplate}
abstract interface class ConnectionFactoryRegistry {
  /// {@template jetleaf_connection_factory_registry_class}
  /// Reflective [Class] handle for [ConnectionFactoryRegistry].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor, scoped here to
  /// [PackageNames.DATA] like the rest of the data family.
  /// {@endtemplate}
  static final Class<ConnectionFactoryRegistry> CLASS = Class<ConnectionFactoryRegistry>(null, PackageNames.DATA);

  /// {@template jetleaf_connection_factory_registry_get_default}
  /// Returns the factory used when a single connection is needed.
  ///
  /// Resolution order:
  /// 1. The explicitly configured default name, if it is still registered.
  /// 2. The only registered factory, when exactly one exists.
  ///
  /// ### Returns
  /// The selected [ConnectionFactory]; never `null`.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when no factory is registered, when the
  /// configured default no longer exists, or when several factories exist and
  /// none was selected.
  /// {@endtemplate}
  ConnectionFactory getDefault();

  /// {@template jetleaf_connection_factory_registry_get}
  /// Returns the factory registered under [name].
  ///
  /// ### Parameters
  /// - [name]: the pod name, matched case-insensitively.
  ///
  /// ### Returns
  /// The registered factory.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [name] is not registered; the message
  /// lists the available names.
  ///
  /// ### See Also
  /// - [find]
  /// {@endtemplate}
  ConnectionFactory get(String name);

  /// {@template jetleaf_connection_factory_registry_find}
  /// Returns the factory registered under [name], or `null`.
  ///
  /// Unlike [get], an unknown name is not an error. Use it when the name comes
  /// from configuration that may legitimately be absent.
  ///
  /// ### Parameters
  /// - [name]: the pod name, matched case-insensitively.
  ///
  /// ### Returns
  /// The registered factory, or `null`.
  /// {@endtemplate}
  ConnectionFactory? find(String name);

  /// {@template jetleaf_connection_factory_registry_contains}
  /// Returns `true` when a factory is registered under [name].
  ///
  /// The check is case-insensitive and cheap: it never creates a connection.
  /// {@endtemplate}
  bool contains(String name);

  /// {@template jetleaf_connection_factory_registry_get_names}
  /// Returns the registered factory names, sorted.
  ///
  /// The result is a snapshot; mutating it does not change the registry.
  /// {@endtemplate}
  List<String> getNames();

  /// {@template jetleaf_connection_factory_registry_get_factories}
  /// Returns every registered factory keyed by its pod name.
  ///
  /// ### Returns
  /// An unmodifiable map; it is empty when nothing is registered.
  /// {@endtemplate}
  Map<String, ConnectionFactory> getFactories();
}

/// {@template jetleaf_default_connection_factory_registry}
/// Immutable [ConnectionFactoryRegistry] over a map of named factories.
///
/// It is built from the `Map<String, ConnectionFactory>` resolved through
/// `ApplicationContext.getPodsOf`, with optional explicit selection through
/// `defaultName`. Because it is immutable, selection is expressed by
/// [withDefault], which returns a new registry rather than mutating shared
/// state.
///
/// ### Usage Example
/// ```dart
/// final registry = DefaultConnectionFactoryRegistry(
///   {'primary': primaryFactory, 'reporting': reportingFactory},
///   defaultName: 'primary',
/// );
/// final reporting = registry.get('reporting');
/// ```
///
/// ### See Also
/// - [ConnectionFactoryRegistry]
/// {@endtemplate}
final class DefaultConnectionFactoryRegistry with EqualsAndHashCode implements ConnectionFactoryRegistry {
  /// {@template jetleaf_default_connection_factory_registry_class}
  /// Reflective [Class] handle for [DefaultConnectionFactoryRegistry].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor, scoped here to
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<DefaultConnectionFactoryRegistry> CLASS = Class<DefaultConnectionFactoryRegistry>(null, PackageNames.DATA);

  /// {@template jetleaf_default_connection_factory_registry_factories}
  /// The registered factories keyed by their original pod name.
  ///
  /// The map is an unmodifiable copy, so the registry is stable even if the
  /// source map is later modified.
  /// {@endtemplate}
  final Map<String, ConnectionFactory> _factories;

  /// {@template jetleaf_default_connection_factory_registry_default_name}
  /// The explicitly selected default pod name, or `null`.
  ///
  /// [ConnectionFactoryRegistry.getDefault] falls back to the single
  /// registered factory when this is `null`.
  /// {@endtemplate}
  final String? _defaultName;

  /// {@template jetleaf_default_connection_factory_registry_constructor}
  /// Creates a registry over [factories].
  ///
  /// ### Parameters
  /// - [factories]: the named factories, usually the
  ///   `Map<String, ConnectionFactory>` returned by
  ///   `ApplicationContext.getPodsOf`.
  /// - [defaultName]: the factory [ConnectionFactoryRegistry.getDefault]
  ///   should return. It may name a pod that is not registered yet; the lookup
  ///   then fails with [IllegalArgumentException].
  ///
  /// ### Behavior
  /// The map is copied and made unmodifiable, so later changes to [factories]
  /// do not affect this registry.
  /// {@endtemplate}
  DefaultConnectionFactoryRegistry(
    Map<String, ConnectionFactory> factories, {
    String? defaultName,
  }) : _factories = Map<String, ConnectionFactory>.unmodifiable(factories),
       _defaultName = defaultName;

  /// {@template jetleaf_default_connection_factory_registry_with_default}
  /// Returns a copy of this registry with [name] as the explicit default.
  ///
  /// ### Parameters
  /// - [name]: the pod name to prefer in
  ///   [ConnectionFactoryRegistry.getDefault].
  ///
  /// ### Returns
  /// A new registry sharing the same factory map and using [name] as default.
  /// This registry is unchanged.
  /// {@endtemplate}
  DefaultConnectionFactoryRegistry withDefault(String name) =>
      DefaultConnectionFactoryRegistry(_factories, defaultName: name);

  @override
  ConnectionFactory getDefault() {
    final defaultName = _defaultName;
    if (defaultName != null) {
      final selected = find(defaultName);
      if (selected == null) {
        throw IllegalArgumentException(
          'The configured default ConnectionFactory "$defaultName" is not registered. '
          'Available: ${getNames().join(', ')}',
        );
      }
      return selected;
    }

    if (_factories.isEmpty) {
      throw IllegalArgumentException('No ConnectionFactory is registered. Register one as a pod or construct a connection factory directly.');
    }

    if (_factories.length == 1) {
      return _factories.values.single;
    }

    throw IllegalArgumentException(
      'Several ConnectionFactory pods are registered and none is selected: ${getNames().join(', ')}. '
      'Mark one with @Primary, inject it with @Qualifier, or configure a default in ConnectionFactoryRegistry.',
    );
  }

  @override
  ConnectionFactory get(String name) {
    final factory = find(name);
    if (factory == null) {
      throw IllegalArgumentException('Unknown ConnectionFactory "$name". Available: ${getNames().join(', ')}');
    }
    return factory;
  }

  @override
  ConnectionFactory? find(String name) {
    final direct = _factories[name];
    if (direct != null) return direct;

    final normalized = name.toLowerCase();
    for (final entry in _factories.entries) {
      if (entry.key.toLowerCase() == normalized) return entry.value;
    }
    return null;
  }

  @override
  bool contains(String name) => find(name) != null;

  @override
  List<String> getNames() => _factories.keys.toList()..sort();

  @override
  Map<String, ConnectionFactory> getFactories() => _factories;

  @override
  List<Object?> equalizedProperties() => [_factories, _defaultName];
}
