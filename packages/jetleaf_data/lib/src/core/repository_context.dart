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

import 'package:jetleaf_core/core.dart' show ApplicationEventBusAware;
import 'package:jetleaf_core/lang.dart';

import '../../repository.dart';
import './repository_definition.dart';
import './repository_type_resolver.dart';
import './repository_method_interceptor.dart';

/// {@template jetleaf_repository_context}
/// A context interface for managing [Repository] definitions and providing
/// a [RepositoryExecutor] for repository operations.
///
/// Implementations are responsible for:
/// - Storing and retrieving [RepositoryDefinition] instances
/// - Providing a consistent [RepositoryExecutor] for executing repository logic
/// - Integrating with the [ApplicationEventBus] to support event-driven workflows
/// {@endtemplate}
abstract interface class RepositoryContext implements ApplicationEventBusAware {
  /// A typed reference to the [RepositoryContext] class.
  static final Class<RepositoryContext> CLASS = Class<RepositoryContext>(null, PackageNames.DATA);

  /// Retrieves the registered [RepositoryDefinition] associated with the
  /// specified repository [method].
  RepositoryDefinition? getDefinition(Method method);

  /// Returns the configured [RepositoryExecutor] responsible for executing
  /// repository operations.
  RepositoryExecutor getExecutor();
}

/// {@template jetleaf_configurable_repository_context}
/// A configurable variant of [RepositoryContext] that allows dynamic
/// registration of [RepositoryDefinition]s and setting of the [RepositoryExecutor].
///
/// ### Usage Example
/// ```dart
/// final context = DefaultRepositoryContext();
/// context.setExecutor(myExecutor);
/// context.addDefinition(myRepositoryDefinition);
/// ```
/// {@endtemplate}
abstract interface class ConfigurableRepositoryContext implements RepositoryContext {
  /// Reflective class descriptor for [ConfigurableRepositoryContext].
  static final Class<ConfigurableRepositoryContext> CLASS = Class<ConfigurableRepositoryContext>(null, PackageNames.DATA);

  /// Adds a new [RepositoryDefinition] to the context.
  void addDefinition(RepositoryDefinition definition);

  /// Sets the [RepositoryExecutor] for this context.
  void setExecutor(RepositoryExecutor executor);

  /// Replaces the [RepositoryTypeResolverRegistry] used to classify methods.
  void setTypeResolverRegistry(RepositoryTypeResolverRegistry registry);
}

/// {@template jetleaf_abstract_repository_context}
/// An abstract base implementation of a repository context that stores and
/// provides metadata ([RepositoryDefinition]) for repository methods.
///
/// This context participates in the interception pipeline via
/// [RepositoryMethodInterceptor], allowing it to:
/// - Identify repository methods before invocation.
/// - Publish interception events.
/// - Resolve definitions for methods based on their declaring repository type.
/// - Maintain a synchronized registry of known repository method definitions.
/// {@endtemplate}
abstract class AbstractRepositoryContext extends RepositoryMethodInterceptor implements ConfigurableRepositoryContext {
  /// Reflective class descriptor for [AbstractRepositoryContext].
  static final Class<AbstractRepositoryContext> CLASS = Class<AbstractRepositoryContext>(null, PackageNames.DATA);

  /// Internal registry mapping `"<qualified-class>#<method-name>" → RepositoryDefinition`.
  final Map<String, RepositoryDefinition> _definitions = {};

  RepositoryTypeResolverRegistry _typeResolverRegistry =
      DefaultRepositoryTypeResolverRegistry.standard();

  /// Returns the active type resolver registry.
  RepositoryTypeResolverRegistry getTypeResolverRegistry() => _typeResolverRegistry;

  @override
  void setTypeResolverRegistry(RepositoryTypeResolverRegistry registry) {
    _typeResolverRegistry = registry;
  }

  @override
  RepositoryDefinition? getDefinition(Method method) {
    return synchronized(_definitions, () {
      final key = _buildKey(method);
      return _definitions[key];
    });
  }

  @override
  void addDefinition(RepositoryDefinition definition) {
    return synchronized(_definitions, () {
      final key = _buildKey(definition.getMethod());
      _definitions.remove(key);
      _definitions.add(key, definition);
    });
  }

  /// Constructs a unique cache key for [method] from its declaring class,
  /// name, and parameter signature.
  String _buildKey(Method method) {
    final parameters = method
        .getParameters()
        .map((parameter) => '${parameter.getName()}:${parameter.getLinkDeclaration().getType()}')
        .join(',');
    return "${method.getDeclaringClass().getQualifiedName()}#${method.getName()}($parameters)";
  }

  /// Builds a new [RepositoryDefinition] for [method] on [target], using the
  /// configured [RepositoryTypeResolverRegistry].
  RepositoryDefinition buildDefinition(Method method, Object target) {
    final resolution = _typeResolverRegistry.resolve(method, target);
    return DataRepositoryDefinition(
      isInternal: resolution.isInternal(),
      method: method,
      type: resolution.getType(),
    );
  }
}