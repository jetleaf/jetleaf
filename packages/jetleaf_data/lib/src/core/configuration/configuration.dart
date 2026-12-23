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

import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/logging.dart';
import 'package:jetleaf_core/pod.dart';

import '../../../repository.dart';
import '../context/repository_context.dart';

/// {@template repository_context_aware}
/// Indicates that a class is aware of and can receive a [RepositoryContext].
///
/// Implementing this interface allows the container, factory, or repository
/// infrastructure to inject the current repository context into the class,
/// enabling access to repository metadata, configuration, or lifecycle hooks.
///
/// ### Usage
/// ```dart
/// class MyRepository implements RepositoryContextAware {
///   late RepositoryContext _context;
///
///   @override
///   void setRepositoryContext(RepositoryContext context) {
///     _context = context;
///   }
///
///   void doSomething() {
///     print('Repository name: ${_context.repositoryName}');
///   }
/// }
/// ```
///
/// ### Notes
/// - Typically used in repository or data access classes that need
///   contextual information from the framework.
/// - The [setRepositoryContext] method is usually called automatically
///   by the repository infrastructure during initialization.
/// {@endtemplate}
abstract interface class RepositoryContextAware {
  /// {@template jetleaf_configuration_repository_context_aware_class}
  /// Reflective [Class] handle for [RepositoryContextAware].
  ///
  /// A [Class] is Jetleaf's runtime type descriptor: it carries the represented
  /// type, an optional instance and the package that owns the type. The pod and
  /// reflection registries index types by these handles, so the dependency
  /// injection container can find every pod that implements
  /// [RepositoryContextAware] and inject a [RepositoryContext] into it without
  /// importing the concrete implementing type.
  ///
  /// ### Notes
  /// - The descriptor has no instance and no protection domain, so it inherits
  ///   the current domain; it identifies the interface, not a usable object.
  /// - It is tagged with [PackageNames.DATA], the package that owns the type.
  ///
  /// ### See Also
  /// - [RepositoryContextAware]
  /// - [RepositoryContext]
  /// {@endtemplate}
  static final Class<RepositoryContextAware> CLASS = Class<RepositoryContextAware>(null, PackageNames.DATA);

  /// {@template jetleaf_configuration_repository_context_aware_set_repository_context}
  /// Injects the active [RepositoryContext] into this component.
  ///
  /// This is a lifecycle callback: the repository infrastructure calls it once
  /// after the pod is constructed and before any repository operation runs.
  /// Implementers keep the context and later read repository definitions, the
  /// executor, or configuration from it, and may register repository-related
  /// callbacks or hook into the execution pipeline.
  ///
  /// ### Parameters
  /// - [context]: the repository context for the current application. The
  ///   infrastructure passes the resolved context, never `null`.
  ///
  /// ### Behavior
  /// - Implementations typically store [context] in a field.
  /// - The method returns nothing; an exception thrown here aborts pod
  ///   initialization.
  ///
  /// ### Contract and invariants
  /// - It is called exactly once per component during initialization, under
  ///   the container's control.
  /// - Implementations must keep the instance they receive; a later call is
  ///   not guaranteed.
  ///
  /// ### Example
  /// ```dart
  /// class MyRepositoryAware implements RepositoryContextAware {
  ///   RepositoryContext? _context;
  ///
  ///   @override
  ///   void setRepositoryContext(RepositoryContext context) {
  ///     _context = context;
  ///   }
  /// }
  /// ```
  ///
  /// ### See Also
  /// - [RepositoryContext]
  /// - [ConfigurableRepositoryContext]
  /// {@endtemplate}
  void setRepositoryContext(RepositoryContext context);
}

/// {@template jetleaf_repository_aware_processor}
/// A [PodInitializationProcessor] that wires repository infrastructure into
/// pods during initialization.
///
/// For every pod that is a [Repository] or a [RepositoryContextAware] - and
/// only when a [RepositoryContext] pod exists - it runs before initialization:
/// - a [Repository] receives the context's [RepositoryExecutor] through
///   `setExecutor`;
/// - a [RepositoryContextAware] receives the context itself through
///   `setRepositoryContext`.
///
/// ### Why it exists
/// Repositories are ordinary pods; their constructors know nothing about the
/// executor. This processor is the single place that connects the two, so
/// repository implementations stay plain classes.
///
/// ### Contract and invariants
/// - It runs at priority `1`, before ordinary processors.
/// - The repository context is resolved once and cached per processor.
/// - It does nothing when no [RepositoryContext] pod is registered.
///
/// ### See Also
/// - [RepositoryApplicationModule], which registers it
/// - [RepositoryContextAware]
/// {@endtemplate}
final class RepositoryAwareProcessor extends PodInitializationProcessor implements PriorityOrdered {
  /// {@template jetleaf_configuration_repository_aware_processor_class}
  /// Reflective [Class] handle for [RepositoryAwareProcessor].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The pod registry uses
  /// this handle to identify and order the processor by type without importing
  /// it directly. The descriptor has no instance and belongs to
  /// [PackageNames.DATA].
  ///
  /// ### See Also
  /// - [RepositoryAwareProcessor]
  /// {@endtemplate}
  static final Class<RepositoryAwareProcessor> CLASS = Class<RepositoryAwareProcessor>(null, PackageNames.DATA);

  /// {@template jetleaf_configuration_repository_aware_processor_context_field}
  /// The application context used to resolve the active [RepositoryContext].
  ///
  /// Supplied through the constructor and never reassigned. The processor reads
  /// it to check whether a [RepositoryContext] pod is registered and to fetch
  /// that pod once per processor instance.
  ///
  /// ### See Also
  /// - [ApplicationContext]
  /// - [RepositoryContext]
  /// {@endtemplate}
  final ApplicationContext _context;

  /// {@template jetleaf_configuration_repository_aware_processor_cached_context}
  /// Cached [RepositoryContext] resolved from [_context], or `null` before the
  /// first resolution.
  ///
  /// The processor resolves the context at most once: `_getContext` stores the
  /// result here so later pods reuse it instead of querying the application
  /// context again. It is per-instance state, so every new processor starts
  /// empty.
  ///
  /// ### See Also
  /// - [RepositoryContext]
  /// - [_getContext]
  /// {@endtemplate}
  RepositoryContext? _repositoryContext;

  /// {@template jetleaf_configuration_repository_aware_processor_logger}
  /// Logger for repository-context diagnostics.
  ///
  /// Obtained from [LogFactory] for the [RepositoryAwareProcessor] type, so
  /// records are attributed to this processor. It traces which
  /// [RepositoryContext] is handed to repository pods; trace output is emitted
  /// only when debug logging is enabled.
  ///
  /// ### See Also
  /// - [Log]
  /// - [LogFactory]
  /// {@endtemplate}
  final Log _logger = LogFactory.getLog(RepositoryAwareProcessor);

  /// {@template jetleaf_configuration_repository_aware_processor_constructor}
  /// Creates a processor backed by the given application context.
  ///
  /// ### Parameters
  /// - [_context]: the application context used to look up the active
  ///   [RepositoryContext]. It is stored as-is and must not be `null`.
  ///
  /// ### Example
  /// ```dart
  /// final processor = RepositoryAwareProcessor(applicationContext);
  /// applicationContext.addPodProcessor(processor);
  /// ```
  ///
  /// ### See Also
  /// - [RepositoryApplicationModule]
  /// {@endtemplate}
  RepositoryAwareProcessor(this._context);

  @override
  int getOrder() => 1;

  @override
  Future<bool> shouldProcessBeforeInitialization(Object pod, Class podClass, String name) async {
    return await _context.containsType(RepositoryContext.CLASS) && (pod is Repository || pod is RepositoryContextAware);
  }

  @override
  Future<Object?> processBeforeInitialization(Object pod, Class podClass, String name) async {
    final instance = pod;

    if (instance is Repository) {
      final repositoryContext = await _getContext();
      instance.setExecutor(repositoryContext.getExecutor());
    }

    if (instance is RepositoryContextAware) {
      final repositoryContext = await _getContext();
      instance.setRepositoryContext(repositoryContext);
    }

    return instance;
  }

  /// {@template jetleaf_configuration_repository_aware_processor_get_context}
  /// Resolves and returns the active [RepositoryContext].
  ///
  /// It returns the cached `_repositoryContext` when one was already resolved;
  /// otherwise it asks `_context` for the pod registered under
  /// [RepositoryContext.CLASS] and caches the result. When debug logging is
  /// enabled it traces the context that will be used for repository execution.
  ///
  /// ### Returns
  /// The resolved context, non-null on success. The same instance is returned
  /// by later calls on this processor.
  ///
  /// ### Throws
  /// Whatever the application context throws when no [RepositoryContext] pod
  /// is registered or resolution fails; the cache is left unchanged in that
  /// case.
  ///
  /// ### See Also
  /// - [RepositoryContext]
  /// - [_repositoryContext]
  /// {@endtemplate}
  Future<RepositoryContext> _getContext() async {
    RepositoryContext repositoryContext;
    if (_repositoryContext case final context?) {
      repositoryContext = context;
    } else {
      repositoryContext = await _context.get(RepositoryContext.CLASS);
    }

    if (_logger.getIsDebugEnabled()) {
      _logger.trace("Provided $repositoryContext for repository execution");
    }

    return _repositoryContext = repositoryContext;
  }
}

/// {@template jetleaf_repository_application_module}
/// Registers the repository infrastructure with the application context.
///
/// `configure` adds one [RepositoryAwareProcessor] to the context, which then
/// wires the executor and repository context into repository pods. Modules are
/// discovered through their [CLASS] descriptor, so an application gets this
/// behavior simply by depending on `jetleaf_data`.
///
/// ### See Also
/// - [RepositoryAwareProcessor]
/// {@endtemplate}
final class RepositoryApplicationModule implements ApplicationModule {
  /// {@template jetleaf_configuration_repository_application_module_class}
  /// Reflective [Class] handle for [RepositoryApplicationModule].
  ///
  /// A [Class] is Jetleaf's runtime type descriptor. The application context
  /// uses it to discover this module as an [ApplicationModule] without a direct
  /// import. It has no instance and is tagged with [PackageNames.DATA].
  ///
  /// ### See Also
  /// - [RepositoryApplicationModule]
  /// {@endtemplate}
  static final Class<RepositoryApplicationModule> CLASS = Class<RepositoryApplicationModule>(null, PackageNames.DATA);

  /// {@template jetleaf_configuration_repository_application_module_constructor}
  /// Creates the repository application module.
  ///
  /// The module is stateless, so a single `const` instance is enough. The
  /// application context normally discovers it as an [ApplicationModule] and
  /// invokes [configure] during startup.
  ///
  /// ### Example
  /// ```dart
  /// const module = RepositoryApplicationModule();
  /// await module.configure(applicationContext);
  /// ```
  ///
  /// ### See Also
  /// - [RepositoryAwareProcessor]
  /// {@endtemplate}
  const RepositoryApplicationModule();

  @override
  Future<void> configure(ApplicationContext context) async {
    context.addPodProcessor(RepositoryAwareProcessor(context));
  }

  @override
  List<Object?> equalizedProperties() => [RepositoryApplicationModule];
}