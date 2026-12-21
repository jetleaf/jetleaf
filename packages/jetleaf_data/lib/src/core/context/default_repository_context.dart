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

import 'package:jetleaf_core/core.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/logging.dart';
import 'package:jetleaf_core/pod.dart';

import '../configuration/data_configurer.dart';
import '../../annotation/entity.dart';
import '../../exception/data_access_exception.dart';
import '../../dialect/base/database_dialect.dart';
import '../../dialect/registry/default_dialect_registry.dart';
import '../../dialect/registry/dialect_registry.dart';
import '../../driver/pool/connection_pool.dart';
import '../../driver/client/database_client.dart';
import '../../mapping/auditor_aware.dart';
import '../../mapping/default_entity_metadata_registry.dart';
import '../../mapping/default_type_converter_registry.dart';
import '../../mapping/entity_metadata_registry.dart';
import '../../mapping/type_converter_registry.dart';
import '../../repository/executor/default_repository_executor.dart';
import '../../repository/executor/repository_executor.dart';
import '../../repository/factory_support/repository_factory_support.dart';
import './repository_context.dart';
import './repository_context_dependencies.dart';
import './repository_context_participant.dart';
import '../definition/repository_type_resolver.dart';

/// {@template jetleaf_default_repository_context}
/// The default runtime repository context.
///
/// It is the concrete [RepositoryContext]: it discovers repository classes,
/// builds a definition for each repository method, runs [DataConfigurer]s,
/// resolves the executor and drives [RepositoryContextParticipant]s
/// (migrations, schema synchronization, custom lifecycle work).
///
/// ### Startup sequence
/// On ready it:
/// 1. applies every [DataConfigurer] to the dialect, converter and metadata
///    registries;
/// 2. installs the [RepositoryTypeResolverRegistry];
/// 3. resolves the [RepositoryExecutor] - an executor pod, a
///    [RepositoryFactorySupport] pod, or a factory built from a
///    [DatabaseClient] or [ConnectionPool];
/// 4. discovers `@Repository` classes and registers their method definitions;
/// 5. runs participants' `onRepositoryContextReady`.
///
/// ### Reload and shutdown
/// On hot reload it evicts entity metadata for changed classes, rebuilds
/// definitions when a repository changed or the reload is structural, and
/// notifies participants. On destroy it notifies participants.
///
/// ### See Also
/// - [AbstractRepositoryContext]
/// - [RepositoryContextDependencies]
/// - [RepositoryContextParticipant]
/// {@endtemplate}
final class DefaultRepositoryContext extends AbstractRepositoryContext implements ApplicationContextAware, InitializingPod, DisposablePod, RefreshablePod {
  /// {@template jl_ctx_default_repository_context_class}
  /// Reflective [Class] handle for [DefaultRepositoryContext].
  ///
  /// [Class] is JetLeaf's runtime type descriptor, used as a key with the
  /// application context and pod registry. The handle identifies the concrete
  /// context implementation and is scoped to [PackageNames.DATA].
  ///
  /// ### Contract and invariants
  /// - Shared `static final` instance per isolate.
  ///
  /// ### See Also
  /// - [DefaultRepositoryContext]
  /// {@endtemplate}
  static final Class<DefaultRepositoryContext> CLASS = Class<DefaultRepositoryContext>(null, PackageNames.DATA);

  /// {@template jl_ctx_default_repository_context_event_bus}
  /// The application event bus injected by [setApplicationEventBus].
  ///
  /// `late` because the container sets it after construction. It is read by
  /// [getEventBus] and used by the inherited repository method interceptor to
  /// publish repository interception events.
  ///
  /// ### Notes
  /// Reading it before injection throws a [LateInitializationError].
  /// {@endtemplate}
  late ApplicationEventBus _eventBus;

  /// {@template jl_ctx_default_repository_context_application_context}
  /// The application context injected by [setApplicationContext].
  ///
  /// Every collaborator of this context - the executor, the type resolver
  /// registry, data configurers and participants - is resolved through it,
  /// usually wrapped in [_dependencies]. `late` because it is set after
  /// construction.
  ///
  /// ### Notes
  /// Reading it before injection throws a [LateInitializationError].
  /// {@endtemplate}
  late ApplicationContext _applicationContext;

  /// {@template jl_ctx_default_repository_context_executor}
  /// The executor returned by [getExecutor], or `null` until one is resolved.
  ///
  /// Set by [setExecutor] or by [_resolveExecutor] during [onReady], which
  /// prefers an executor pod, then a [RepositoryFactorySupport] pod, then a
  /// factory built from a [DatabaseClient] or [ConnectionPool]. It also
  /// participates in [equalizedProperties], so two contexts with the same
  /// executor and runtime type compare equal.
  /// {@endtemplate}
  RepositoryExecutor? _executor;

  /// {@template jl_ctx_default_repository_context_logger}
  /// Logger for repository discovery, obtained from [LogFactory] under the
  /// name `"repositoryContext"`.
  ///
  /// Trace-level messages report each repository class found and each
  /// definition added; they are only emitted when trace is enabled.
  ///
  /// ### See Also
  /// - [_discoverAndBuildDefinition]
  /// {@endtemplate}
  final Log _logger = LogFactory.getLog("repositoryContext");

  /// {@template jl_ctx_default_repository_context_constructor}
  /// Creates an empty repository context.
  ///
  /// The instance is a pod: the container injects the [ApplicationContext] and
  /// [ApplicationEventBus] through the aware setters, then calls [onReady],
  /// which applies configurers, resolves the executor and discovers repository
  /// definitions. Construct it directly only in tests or when you drive those
  /// lifecycle steps yourself.
  ///
  /// ### See Also
  /// - [DefaultRepositoryContext]
  /// - [onReady]
  /// {@endtemplate}
  DefaultRepositoryContext();

  /// {@template jl_ctx_default_repository_context_dependencies}
  /// Wraps [_applicationContext] in the resolver helper used by this class.
  ///
  /// A new [RepositoryContextDependencies] is created on every access; it is a
  /// thin stateless wrapper, so nothing is cached or shared.
  ///
  /// ### Returns
  /// A resolver bound to the injected application context.
  ///
  /// ### Notes
  /// Throws [LateInitializationError] if [_applicationContext] was not set.
  ///
  /// ### See Also
  /// - [RepositoryContextDependencies]
  /// {@endtemplate}
  RepositoryContextDependencies get _dependencies => RepositoryContextDependencies(_applicationContext);

  @override
  String getPackageName() => PackageNames.DATA;

  @override
  List<Object?> equalizedProperties() => [_executor, runtimeType];

  @override
  ApplicationEventBus getEventBus() => _eventBus;

  @override
  RepositoryExecutor getExecutor() {
    final executor = _executor;

    if (executor == null) {
      throw IllegalStateException(
        "No RepositoryExecutor available. You must provide a RepositoryExecutor, "
        "RepositoryFactorySupport, DatabaseClient, or ConnectionPool via the "
        "application context before accessing it.",
      );
    }

    return executor;
  }

  @override
  Future<void> onReady() async {
    await _applyDataConfigurers();
    await _configureTypeResolverRegistry();
    await _resolveExecutor();
    await _discoverAndBuildDefinition();
    await _runParticipants((participant) => participant.onRepositoryContextReady(this));
  }

  @override
  Future<void> onHotReload(HotReloadDelta delta, ApplicationContext context) async {
    final metadataRegistry = await _dependencies.resolve<EntityMetadataRegistry>(
      EntityMetadataRegistry.CLASS,
      DefaultEntityMetadataRegistry.getSharedInstance,
    );

    var hasEntityChange = false;
    var hasRepoChange = false;

    for (final cls in delta.getModifiedClasses()) {
      if (cls.hasDirectAnnotation<Entity>()) {
        hasEntityChange = true;
        if (metadataRegistry is DefaultEntityMetadataRegistry) {
          metadataRegistry.evict(cls.getType());
        }
      }
      if (cls.hasDirectAnnotation<Repository>()) {
        hasRepoChange = true;
      }
    }

    if (hasRepoChange || delta.isStructuralChange()) {
      await _discoverAndBuildDefinition();
    }

    if (hasEntityChange || delta.isStructuralChange()) {
      await _runParticipants((participant) => participant.onRepositoryContextHotReload(this, delta));
    }
  }

  @override
  Future<void> onDestroy() async {
    await _runParticipants((participant) => participant.onRepositoryContextDestroy(this));
  }

  /// {@template jl_ctx_default_repository_context_run_participants}
  /// Resolves every [RepositoryContextParticipant] pod, orders them and invokes [invoke] on each.
  ///
  /// Participants are sorted ascending by [Ordered.getOrder] so lower values
  /// run first; each call is awaited before the next, so a slow migration
  /// delays later participants. The method serves the ready, hot-reload and
  /// destroy phases, receiving a different callback each time.
  ///
  /// Participants are resolved with `allowEagerInit: true`: their pod
  /// definitions are registered after the repository context, so they are not
  /// instantiated yet when this lifecycle callback runs.
  ///
  /// ### Parameters
  /// - [invoke]: the phase-specific callback to run for each participant.
  ///
  /// ### Behavior
  /// When no participant is registered the loop is a no-op. Errors from a
  /// participant propagate and stop the remaining ones.
  /// {@endtemplate}
  Future<void> _runParticipants(Future<void> Function(RepositoryContextParticipant participant) invoke) async {
    final participants = await _dependencies.podsOf<RepositoryContextParticipant>(
      RepositoryContextParticipant.CLASS,
      allowEagerInit: true,
    );
    final ordered = participants.values.toList();
    OrderComparator.sortList(ordered);

    for (final participant in ordered) {
      await invoke(participant);
    }
  }

  /// {@template jl_ctx_default_repository_context_configure_type_resolver_registry}
  /// Resolves the [RepositoryTypeResolverRegistry] and installs it with [setTypeResolverRegistry].
  ///
  /// The registry is looked up as a pod; when none exists, the fallback builds
  /// [DefaultRepositoryTypeResolverRegistry.standard]. Running before discovery
  /// ensures definitions are classified with the application's resolvers
  /// rather than the constructor default.
  ///
  /// ### See Also
  /// - [setTypeResolverRegistry]
  /// - [_discoverAndBuildDefinition]
  /// {@endtemplate}
  Future<void> _configureTypeResolverRegistry() async {
    final registry = await _dependencies.resolve<RepositoryTypeResolverRegistry>(
      RepositoryTypeResolverRegistry.CLASS,
      DefaultRepositoryTypeResolverRegistry.standard,
    );
    setTypeResolverRegistry(registry);
  }

  /// {@template jl_ctx_default_repository_context_resolve_executor}
  /// Chooses the [RepositoryExecutor] for this context, in priority order.
  ///
  /// It tries:
  /// 1. an existing [RepositoryExecutor] pod;
  /// 2. a [RepositoryFactorySupport] pod, wrapped in [DefaultRepositoryExecutor];
  /// 3. a factory created by [_tryCreateRepositoryFactory] from a client or pool.
  ///
  /// If none applies, [_executor] stays `null` and [getExecutor] throws later.
  ///
  /// ### Behavior
  /// The first match wins and returns immediately, so a manually supplied
  /// executor overrides any factory configuration.
  /// {@endtemplate}
  Future<void> _resolveExecutor() async {
    if (await _applicationContext.containsType(RepositoryExecutor.CLASS)) {
      _executor = await _applicationContext.get(RepositoryExecutor.CLASS);
      return;
    }

    if (await _applicationContext.containsType(RepositoryFactorySupport.CLASS)) {
      final factory = await _applicationContext.get(RepositoryFactorySupport.CLASS);
      _executor = DefaultRepositoryExecutor(factory);
      return;
    }

    final resolvedFactory = await _tryCreateRepositoryFactory();
    if (resolvedFactory != null) {
      _executor = DefaultRepositoryExecutor(resolvedFactory);
    }
  }

  /// {@template jl_ctx_default_repository_context_apply_data_configurers}
  /// Runs every [DataConfigurer] pod against the shared registries.
  ///
  /// Returns immediately when no [DataConfigurer] is registered. Otherwise it
  /// resolves the [DialectRegistry] (using [DefaultDialectRegistry] when the
  /// resolved one is not a [ConfigurableDialectRegistry]), the
  /// [TypeConverterRegistry] and the [EntityMetadataRegistry], then calls
  /// `configureDialects`, `configureTypeConverters`,
  /// `configureEntityMetadata` and `configureRepositoryContext` on each
  /// configurer.
  ///
  /// ### Behavior
  /// Configurers run in the order the context returns them and share the same
  /// registry instances, so later configurers see earlier registrations.
  /// {@endtemplate}
  Future<void> _applyDataConfigurers() async {
    if (!await _applicationContext.containsType(DataConfigurer.CLASS)) {
      return;
    }

    final dependencies = _dependencies;
    final dialectRegistry = await dependencies.resolve<DialectRegistry>(
      DialectRegistry.CLASS,
      DefaultDialectRegistry.getSharedInstance,
    );
    final configurableDialectRegistry = dialectRegistry is ConfigurableDialectRegistry
        ? dialectRegistry
        : DefaultDialectRegistry.getSharedInstance();
    final converterRegistry = await dependencies.resolve<TypeConverterRegistry>(
      TypeConverterRegistry.CLASS,
      DefaultTypeConverterRegistry.getSharedInstance,
    );
    final metadataRegistry = await dependencies.resolve<EntityMetadataRegistry>(
      EntityMetadataRegistry.CLASS,
      DefaultEntityMetadataRegistry.getSharedInstance,
    );

    final configurers = await dependencies.podsOf<DataConfigurer>(
      DataConfigurer.CLASS,
      allowEagerInit: true,
    );
    for (final configurer in configurers.values) {
      configurer.configureDialects(configurableDialectRegistry);
      configurer.configureTypeConverters(converterRegistry);
      configurer.configureEntityMetadata(metadataRegistry);
      configurer.configureRepositoryContext(this);
    }
  }

  /// {@template jl_ctx_default_repository_context_try_create_repository_factory}
  /// Builds a [RepositoryFactorySupport] from a connection pool or database client, if either exists.
  ///
  /// It prefers a [ConnectionPool] and falls back to a [DatabaseClient] only
  /// when no pool is available. If neither is a pod, it returns `null` and
  /// [_resolveExecutor] leaves the executor unset. The [DatabaseDialect] and
  /// [AuditorAware] are resolved optionally and may be `null`, letting the
  /// factory apply its own defaults.
  ///
  /// ### Returns
  /// A configured factory, or `null` when there is no client and no pool.
  ///
  /// ### Notes
  /// The factory constructor requires exactly one of client or pool; this
  /// method preserves that by resolving the client only when the pool is
  /// `null`.
  ///
  /// ### See Also
  /// - [RepositoryFactorySupport]
  /// {@endtemplate}
  Future<RepositoryFactorySupport?> _tryCreateRepositoryFactory() async {
    final dependencies = _dependencies;

    ConnectionPool? pool;
    DatabaseClient? client;
    pool = await dependencies.resolveNullable<ConnectionPool>(ConnectionPool.CLASS);
    if (pool == null) {
      client = await dependencies.resolveNullable<DatabaseClient>(DatabaseClient.CLASS);
    }
    if (pool == null && client == null) {
      return null;
    }

    final dialect = await dependencies.resolveNullable<DatabaseDialect>(DatabaseDialect.CLASS);
    final auditorAware = await dependencies.resolveNullable<AuditorAware>(AuditorAware.CLASS);
    final context = _applicationContext;
    final eventBus = context is ConfigurableApplicationContext ? context.getApplicationEventBus() : null;

    return RepositoryFactorySupport(
      client: client,
      pool: pool,
      dialect: dialect,
      auditorAware: auditorAware,
      eventBus: eventBus,
    );
  }

  /// {@template jl_ctx_default_repository_context_discover_and_build_definition}
  /// Scans the application context for [Repository]-annotated classes and registers their methods.
  ///
  /// For every pod definition it:
  /// - skips classes without a direct [Repository] annotation;
  /// - obtains the repository instance with `getPod`, wrapping failures in a
  ///   [DataAccessException];
  /// - walks the class's methods, keeps those accepted by
  ///   [_isRepositoryMethod] and stores a definition built by
  ///   [buildDefinition].
  ///
  /// Trace logging reports each discovered class and each added method.
  ///
  /// ### Throws
  /// [DataAccessException] when a repository pod cannot be created.
  ///
  /// ### Behavior
  /// Called from [onReady] and again from [onHotReload] when a repository
  /// changed or the reload is structural.
  /// {@endtemplate}
  Future<void> _discoverAndBuildDefinition() async {
    final names = _applicationContext.getDefinitionNames();
    for (final name in names) {
      final definition = _applicationContext.getDefinition(name);
      final cls = definition.type;

      if (!cls.hasDirectAnnotation<Repository>()) {
        continue;
      }

      if (_logger.getIsTraceEnabled()) {
        _logger.trace("Found a repository annotated class ${cls.getQualifiedName()}");
      }

      final Object target;
      try {
        target = await _applicationContext.getPod(name);
      } on Object catch (error) {
        throw DataAccessException('Could not initialize repository pod "$name"', error);
      }

      for (final method in cls.getMethods()) {
        if (!_isRepositoryMethod(method)) {
          continue;
        }

        addDefinition(buildDefinition(method, target));

        if (_logger.getIsTraceEnabled()) {
          _logger.trace("Added RepositoryMethodDefinition for ${method.getName()} in ${cls.getQualifiedName()}");
        }
      }
    }
  }

  /// {@template jl_ctx_default_repository_context_is_repository_method}
  /// Decides whether [method] belongs to a repository contract.
  ///
  /// It rejects methods inherited from [Object] (via
  /// [MethodUtils.getDefaultMethodNames]) and anything declared in `dart:` or
  /// `package:jetleaf_core/`, which are framework mixins rather than repository
  /// API. Everything else is accepted, including user methods that carry no
  /// annotation.
  ///
  /// ### Parameters
  /// - [method]: the reflected method to test.
  ///
  /// ### Returns
  /// `true` when the method should get a definition, `false` otherwise.
  ///
  /// ### Notes
  /// The check is name- and package-based, not annotation-based, so a helper
  /// method declared on the repository class is also registered.
  /// {@endtemplate}
  bool _isRepositoryMethod(Method method) {
    if (MethodUtils.getDefaultMethodNames().contains(method.getName())) return false;

    final qualified = method.getDeclaringClass().getQualifiedName();
    if (qualified.startsWith('dart:')) return false;
    if (qualified.startsWith('package:jetleaf_core/')) return false;

    return true;
  }

  @override
  void setApplicationContext(ApplicationContext applicationContext) {
    _applicationContext = applicationContext;
  }

  @override
  void setApplicationEventBus(ApplicationEventBus applicationEventBus) {
    _eventBus = applicationEventBus;
  }

  @override
  void setExecutor(RepositoryExecutor executor) {
    _executor = executor;
  }
}