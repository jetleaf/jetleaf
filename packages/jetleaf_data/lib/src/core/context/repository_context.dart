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

import 'package:jetleaf_core/core.dart' show ApplicationContext, ApplicationContextAware, ApplicationEventBusAware;
import 'package:jetleaf_core/lang.dart';
import 'package:meta/meta.dart';

import '../../../repository.dart';
import '../definition/repository_method_definition.dart';
import '../definition/repository_type_resolver.dart';
import '../interceptor/repository_method_interceptor.dart';

/// {@template jetleaf_repository_context}
/// The container-level registry of repository method definitions, plus the
/// executor that runs them.
///
/// It is the bridge between repository interception and execution:
/// - interceptors look a method up with [getDefinition] to learn its
///   [RepositoryType] and whether it is internal;
/// - callers obtain the shared [getExecutor] to derive, bind and run queries.
///
/// Implementations also participate in the application event bus, so
/// repository events can be published.
///
/// ### See Also
/// - [ConfigurableRepositoryContext]
/// - [RepositoryMethodDefinition]
/// - [RepositoryExecutor]
/// {@endtemplate}
abstract interface class RepositoryContext implements ApplicationEventBusAware {
  /// {@template jl_ctx_repository_context_class}
  /// Reflective [Class] handle for [RepositoryContext].
  ///
  /// [Class] is JetLeaf's runtime type descriptor: it carries a type's
  /// qualified name, package and members without requiring a live [Type].
  /// This handle identifies the context interface when it is looked up in the
  /// application context or registered as a pod.
  ///
  /// ### Contract and invariants
  /// - One shared `static final` instance per isolate.
  /// - The descriptor is scoped to [PackageNames.DATA].
  ///
  /// ### Notes
  /// No protection domain is passed, so the current one is used, and the
  /// package is fixed to [PackageNames.DATA]. The handle relies on generated
  /// runtime metadata rather than a source declaration.
  ///
  /// ### See Also
  /// - [RepositoryContext]
  /// - [ConfigurableRepositoryContext]
  /// {@endtemplate}
  static final Class<RepositoryContext> CLASS = Class<RepositoryContext>(null, PackageNames.DATA);

  /// {@template jl_ctx_repository_context_get_definition}
  /// Looks up the [RepositoryMethodDefinition] registered for a repository [method].
  ///
  /// The context keys definitions by declaring type, method name and parameter
  /// signature, so same-named methods on different repositories or overloads do
  /// not collide. Interceptors call this before invoking a repository method to
  /// learn its [RepositoryType] and whether it is an internal framework method;
  /// a `null` result means the method was not discovered as a repository method
  /// and should be skipped.
  ///
  /// ### Parameters
  /// - [method]: the reflected repository method to classify.
  ///
  /// ### Returns
  /// The matching definition, or `null` when none is registered.
  ///
  /// ### See Also
  /// - [ConfigurableRepositoryContext.addDefinition]
  /// - [RepositoryExecutor]
  /// {@endtemplate}
  RepositoryMethodDefinition? getDefinition(Method method);

  /// {@template jl_ctx_repository_context_get_executor}
  /// Returns the [RepositoryExecutor] used to run repository operations.
  ///
  /// The executor is the entry point for query derivation, parameter binding
  /// and statement dispatch. Callers obtain it once per operation instead of
  /// constructing their own, so every repository in an application shares the
  /// same configured client, dialect and metadata.
  ///
  /// ### Returns
  /// The active executor; implementations may throw when none has been
  /// configured yet.
  ///
  /// ### See Also
  /// - [RepositoryContext.getDefinition]
  /// - [ConfigurableRepositoryContext.setExecutor]
  /// {@endtemplate}
  RepositoryExecutor getExecutor();
}

/// {@template jetleaf_configurable_repository_context}
/// A [RepositoryContext] that can be populated and reconfigured.
///
/// Startup discovery calls [addDefinition] for every repository method, and
/// the data configuration installs the executor with [setExecutor] and the
/// classifier with [setTypeResolverRegistry]. Tests and custom setups use the
/// same methods.
///
/// ### Usage Example
/// ```dart
/// final context = DefaultRepositoryContext();
/// context.setExecutor(myExecutor);
/// context.addDefinition(myRepositoryDefinition);
/// ```
///
/// ### See Also
/// - [RepositoryContext]
/// - [AbstractRepositoryContext]
/// {@endtemplate}
abstract interface class ConfigurableRepositoryContext implements RepositoryContext {
  /// {@template jl_ctx_configurable_repository_context_class}
  /// Reflective [Class] handle for [ConfigurableRepositoryContext].
  ///
  /// A [Class] descriptor is the runtime identity of a Dart type, used as a
  /// lookup key in the application context and pod registry. This handle
  /// identifies the configurable context interface, for example when a data
  /// configurer requests it.
  ///
  /// ### Contract and invariants
  /// - Shared `static final` instance, scoped to [PackageNames.DATA].
  ///
  /// ### See Also
  /// - [ConfigurableRepositoryContext]
  /// {@endtemplate}
  static final Class<ConfigurableRepositoryContext> CLASS = Class<ConfigurableRepositoryContext>(null, PackageNames.DATA);

  /// {@template jl_ctx_configurable_repository_context_add_definition}
  /// Registers, or replaces, the definition for one repository method.
  ///
  /// Discovery builds a definition for every repository method it finds and
  /// adds it here; interceptors later look it up by method. Adding the same
  /// method twice replaces the earlier entry instead of duplicating it, because
  /// the registry is keyed by declaring type, method name and parameter
  /// signature.
  ///
  /// ### Parameters
  /// - [definition]: the method metadata to store; its `getMethod()` supplies
  ///   the key.
  ///
  /// ### Behavior
  /// Implementations are expected to be thread-safe; the default context
  /// guards the registry with a lock.
  ///
  /// ### See Also
  /// - [RepositoryContext.getDefinition]
  /// {@endtemplate}
  void addDefinition(RepositoryMethodDefinition definition);

  /// {@template jl_ctx_configurable_repository_context_set_executor}
  /// Installs the [RepositoryExecutor] returned by [RepositoryContext.getExecutor].
  ///
  /// Called during startup once the context has resolved an executor pod, a
  /// repository factory or a database client or pool, and again on hot reload
  /// when the executor changes. Later calls replace the previous executor.
  ///
  /// ### Parameters
  /// - [executor]: the executor to use for all subsequent repository calls.
  ///
  /// ### See Also
  /// - [RepositoryContext.getExecutor]
  /// {@endtemplate}
  void setExecutor(RepositoryExecutor executor);

  /// {@template jl_ctx_configurable_repository_context_set_type_resolver_registry}
  /// Replaces the [RepositoryTypeResolverRegistry] used to classify methods.
  ///
  /// The registry decides whether a method is `custom`, `base`, `crud`,
  /// `listCrud`, `pageable` or `listPageable`, which in turn drives executor
  /// dispatch. Startup installs the registry resolved from the application
  /// context; this setter lets configuration override it before definitions are
  /// built.
  ///
  /// ### Parameters
  /// - [registry]: the registry to use from now on.
  ///
  /// ### See Also
  /// - [AbstractRepositoryContext.getTypeResolverRegistry]
  /// - [AbstractRepositoryContext.buildDefinition]
  /// {@endtemplate}
  void setTypeResolverRegistry(RepositoryTypeResolverRegistry registry);
}

/// {@template jetleaf_abstract_repository_context}
/// The base context implementation: a definition registry plus the interceptor
/// that observes repository calls.
///
/// It extends [RepositoryMethodInterceptor] and implements
/// [ConfigurableRepositoryContext], so it is both where definitions live and
/// the component that sees each invocation. It:
/// - keys definitions by declaring type, method name and parameter signature;
/// - guards the registry with a lock;
/// - classifies methods through the configured
///   [RepositoryTypeResolverRegistry].
///
/// ### See Also
/// - [RepositoryMethodDefinition]
/// - [RepositoryTypeResolverRegistry]
/// {@endtemplate}
abstract class AbstractRepositoryContext extends RepositoryMethodInterceptor
    implements ConfigurableRepositoryContext, ApplicationContextAware {
  /// {@template jl_ctx_abstract_repository_context_class}
  /// Reflective [Class] handle for [AbstractRepositoryContext].
  ///
  /// [Class] is JetLeaf's runtime type descriptor, used as a key with the
  /// application context and pod registry. The handle identifies the abstract
  /// context base class.
  ///
  /// ### Contract and invariants
  /// - Shared `static final` instance, scoped to [PackageNames.DATA].
  ///
  /// ### See Also
  /// - [AbstractRepositoryContext]
  /// {@endtemplate}
  static final Class<AbstractRepositoryContext> CLASS = Class<AbstractRepositoryContext>(null, PackageNames.DATA);

  /// {@template jl_ctx_abstract_repository_context_application_context}
  /// The application context injected by [setApplicationContext].
  ///
  /// The protected lookup helpers ([resolvePod], [resolveNullablePod] and
  /// [podsOf]) delegate to it, as does [getApplicationContext] for subclasses
  /// that need the full context. It is `late` because the container sets it
  /// after construction.
  ///
  /// ### Notes
  /// Reading it before injection throws a [LateInitializationError].
  /// {@endtemplate}
  late ApplicationContext _applicationContext;

  /// {@template jl_ctx_abstract_repository_context_get_application_context}
  /// Returns the [ApplicationContext] injected into this context.
  ///
  /// Subclasses use it when they need to make a context call that the
  /// protected helpers do not wrap, rather than holding their own reference.
  ///
  /// ### Returns
  /// The injected application context; never `null` after initialization.
  ///
  /// ### Notes
  /// Throws a [LateInitializationError] when called before
  /// [setApplicationContext].
  /// {@endtemplate}
  @protected
  ApplicationContext getApplicationContext() => _applicationContext;

  /// {@template jl_ctx_abstract_repository_context_resolve_nullable_pod}
  /// Returns the pod registered for [type], or `null` when there is none.
  ///
  /// It checks `containsType` first and only then calls `get`, so a missing type
  /// is not an error. This is the building block for optional collaborators,
  /// such as the dialect, the auditor provider or a database client.
  ///
  /// ### Parameters
  /// - [type]: reflective handle of the requested type.
  ///
  /// ### Returns
  /// The pod instance, or `null` when the context does not contain [type].
  ///
  /// ### See Also
  /// - [resolvePod]
  /// {@endtemplate}
  @protected
  Future<T?> resolveNullablePod<T>(Class<T> type) async {
    final context = getApplicationContext();
    if (!await context.containsType(type)) return null;
    return context.get(type);
  }

  /// {@template jl_ctx_abstract_repository_context_resolve_pod}
  /// Returns the pod for [type], falling back to [fallback] when absent.
  ///
  /// The fallback is a factory, so it only runs when the type is missing; use it
  /// for shared defaults such as a default registry's shared instance. Errors
  /// thrown by the fallback propagate to the caller.
  ///
  /// ### Parameters
  /// - [type]: reflective handle of the requested type.
  /// - [fallback]: builds the value when no pod is registered.
  ///
  /// ### Returns
  /// The pod, or the result of [fallback].
  ///
  /// ### See Also
  /// - [resolveNullablePod]
  /// {@endtemplate}
  @protected
  Future<T> resolvePod<T>(Class<T> type, T Function() fallback) async => await resolveNullablePod(type) ?? fallback();

  /// {@template jl_ctx_abstract_repository_context_pods_of}
  /// Returns every pod assignable to [type], keyed by pod name.
  ///
  /// Used to gather extension points that may have several implementations,
  /// such as data configurers or context participants. Callers that care about
  /// order must sort the returned values themselves.
  ///
  /// ### Parameters
  /// - [type]: reflective handle of the common assignable type.
  /// - [allowEagerInit]: when `true`, pods that are registered but not yet
  ///   instantiated are created before being returned. Leave it `false` to only
  ///   see pods that already exist as singletons.
  ///
  /// ### Returns
  /// A map from pod name to instance; empty when none is registered.
  ///
  /// ### Notes
  /// Extension points resolved from a lifecycle callback (such as
  /// [RepositoryContextParticipant]s during repository-context startup) must
  /// pass `true`: their definitions are registered after the repository
  /// context, so they are not instantiated yet when the callback runs.
  /// {@endtemplate}
  @protected
  Future<Map<String, T>> podsOf<T>(Class<T> type, {bool allowEagerInit = false}) =>
      getApplicationContext().getPodsOf<T>(type, allowEagerInit: allowEagerInit);

  /// {@template jl_ctx_abstract_repository_context_definitions}
  /// Registry of known repository method definitions.
  ///
  /// Keys are built by [_buildKey] from the declaring class's qualified name,
  /// the method name and the parameter signature; values are the
  /// [RepositoryMethodDefinition]s added by [addDefinition].
  ///
  /// ### Behavior
  /// All reads and writes go through `synchronized(_definitions, ...)`, so the
  /// map is safe to share between concurrent repository invocations. It is
  /// mutable for the lifetime of the context and is never cleared.
  ///
  /// ### See Also
  /// - [_buildKey]
  /// - [getDefinition]
  /// - [addDefinition]
  /// {@endtemplate}
  final Map<String, RepositoryMethodDefinition> _definitions = {};

  /// {@template jl_ctx_abstract_repository_context_type_resolver_registry}
  /// Backing field for [getTypeResolverRegistry].
  ///
  /// Starts as [DefaultRepositoryTypeResolverRegistry.standard], the resolver
  /// set for the built-in repository contracts, and is replaced by
  /// [setTypeResolverRegistry] once the application context resolves a
  /// configured registry. [buildDefinition] reads it for every method.
  ///
  /// ### See Also
  /// - [getTypeResolverRegistry]
  /// - [setTypeResolverRegistry]
  /// {@endtemplate}
  RepositoryTypeResolverRegistry _typeResolverRegistry = DefaultRepositoryTypeResolverRegistry.standard();

  /// {@template jl_ctx_abstract_repository_context_get_type_resolver_registry}
  /// Returns the registry currently used to classify repository methods.
  ///
  /// This is the live registry, not a copy: pass it to code that needs to
  /// resolve a method without going through [buildDefinition]. It differs from
  /// the value installed at construction only after [setTypeResolverRegistry]
  /// has run.
  ///
  /// ### Returns
  /// The current [RepositoryTypeResolverRegistry]; never `null`.
  ///
  /// ### See Also
  /// - [setTypeResolverRegistry]
  /// - [buildDefinition]
  /// {@endtemplate}
  @protected
  RepositoryTypeResolverRegistry getTypeResolverRegistry() => _typeResolverRegistry;

  @override
  void setApplicationContext(ApplicationContext applicationContext) {
    _applicationContext = applicationContext;
  }

  @override
  void setTypeResolverRegistry(RepositoryTypeResolverRegistry registry) {
    _typeResolverRegistry = registry;
  }

  @override
  RepositoryMethodDefinition? getDefinition(Method method) {
    return synchronized(_definitions, () {
      final key = _buildKey(method);
      return _definitions[key];
    });
  }

  @override
  void addDefinition(RepositoryMethodDefinition definition) {
    return synchronized(_definitions, () {
      final key = _buildKey(definition.getMethod());
      _definitions.remove(key);
      _definitions.add(key, definition);
    });
  }

  /// {@template jl_ctx_abstract_repository_context_build_key}
  /// Builds the registry key that uniquely identifies [method].
  ///
  /// The key combines the declaring class's qualified name, the method name
  /// and each parameter as `name:type`, joined by commas. Including parameter
  /// types keeps overloads and same-named methods on different repositories
  /// from colliding.
  ///
  /// ### Parameters
  /// - [method]: the reflected method to key.
  ///
  /// ### Returns
  /// A string of the form `"<qualified-class>#<method-name>(<params>)"`.
  ///
  /// ### Notes
  /// The format is internal to this class: [getDefinition] and [addDefinition]
  /// must use the same method to agree on keys, so it is not part of any public
  /// contract.
  /// {@endtemplate}
  String _buildKey(Method method) {
    final parameters = method
      .getParameters()
      .map((parameter) => '${parameter.getName()}:${parameter.getLinkDeclaration().getType()}')
      .join(',');
    return "${method.getDeclaringClass().getQualifiedName()}#${method.getName()}($parameters)";
  }

  /// {@template jl_ctx_abstract_repository_context_build_definition}
  /// Creates the [RepositoryMethodDefinition] for [method] invoked on [target].
  ///
  /// It asks the configured [RepositoryTypeResolverRegistry] to classify the
  /// method, then wraps the result in a [DataRepositoryMethodDefinition] carrying the
  /// resolved [RepositoryType] and whether the method is internal to the
  /// framework. Discovery calls this for each repository method before
  /// registering it with [addDefinition].
  ///
  /// ### Parameters
  /// - [method]: the reflected repository method.
  /// - [target]: the repository instance the method will run on; resolvers use
  ///   its runtime type to decide which contract declared the method.
  ///
  /// ### Returns
  /// A definition whose type is `RepositoryType.custom` when no resolver
  /// matched.
  ///
  /// ### See Also
  /// - [RepositoryTypeResolverRegistry.resolve]
  /// - [DataRepositoryMethodDefinition]
  /// {@endtemplate}
  @protected
  RepositoryMethodDefinition buildDefinition(Method method, Object target) {
    final resolution = _typeResolverRegistry.resolve(method, target);
    return DataRepositoryMethodDefinition(
      isInternal: resolution.isInternal(),
      method: method,
      type: resolution.getType(),
    );
  }
}
