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
import 'package:jetleaf_core/context.dart';

import '../../dialect/base/database_dialect.dart';
import '../../dialect/registry/default_dialect_registry.dart';
import '../../dialect/registry/dialect_registry.dart';
import '../../driver/pool/connection_pool.dart';
import '../../driver/client/database_client.dart';
import '../../driver/client/pooled_connection.dart';
import '../../driver/client/query_result.dart';
import '../../driver/execution/row_cursor.dart';
import '../../driver/execution/statement_options.dart';
import '../../driver/execution/tailable_query_client.dart';
import '../../exception/mapping_exception.dart';
import '../../mapping/auditor_aware.dart';
import '../../mapping/default_entity_metadata_registry.dart';
import '../../mapping/default_type_converter_registry.dart';
import '../../mapping/entity_metadata.dart';
import '../../mapping/entity_metadata_registry.dart';
import '../../mapping/type_converter_registry.dart';
import '../proxyable/proxyable_repository.dart';
import '../core/simple_jetleaf_repository.dart';
import '../query_lookup_strategy.dart';
import '../../driver/pool/connection_factory.dart';

part 'pool_leasing_client.dart';

/// {@template jetleaf_repository_creator}
/// Creates the base [SimpleJetleafRepository] used by the factory.
///
/// Supply one through `RepositoryFactorySupport.baseImplementation` to swap
/// the repository implementation without replacing the factory. The creator
/// receives the resolved entity metadata, the effective [DatabaseClient], the
/// [DatabaseDialect] and the [TypeConverterRegistry], and must return a
/// repository for the requested entity and identifier types.
/// {@endtemplate}
typedef RepositoryCreator = SimpleJetleafRepository<dynamic, Object?> Function(
  EntityMetadata<dynamic> metadata,
  DatabaseClient client,
  DatabaseDialect dialect,
  TypeConverterRegistry converters,
);

/// {@template jetleaf_repository_factory_support}
/// Wires repositories to their persistence infrastructure.
///
/// A repository does not construct its own client, dialect or metadata. The
/// factory resolves them once and hands them to every repository it creates.
///
/// ### Responsibilities
/// - Resolve the [DatabaseDialect] (the explicit one, or SQLite as a fallback).
/// - Resolve entity [EntityMetadata] through the [EntityMetadataRegistry].
/// - Create and cache [SimpleJetleafRepository] instances, optionally through
///   a custom base implementation ([RepositoryCreator]).
/// - Create [ProxyableRepository] proxies for `dynamic` call sites and for
///   intercepted repository execution.
/// - Lease connections from a [ConnectionPool] when configured with one
///   instead of a fixed client.
///
/// ### Configuration
/// Exactly one of `client` and `pool` must be supplied; anything else throws
/// [IllegalArgumentException]. The dialect defaults to SQLite, and the
/// registries default to their shared instances.
///
/// ### Contract and invariants
/// - [getEffectiveClient] never returns `null`: it is either the fixed client
///   or a leasing facade over the pool.
/// - Repositories are bound to the client, dialect and converters that were
///   configured when they were created; the factory's configuration does not
///   change afterwards.
/// - [createSimple] and [createForType] share one cache keyed by the entity
///   [Type], so the identifier type is not part of the key.
/// - [getDialectRegistry] is for dialect lookups by name or URL. Repository
///   execution uses [getDialect], not the registry.
///
/// ### Caching
/// Simple repositories are cached by entity type only. A call with the same
/// entity but a different identifier type returns the cached instance.
///
/// ### Usage Example
/// ```dart
/// final factory = RepositoryFactorySupport(
///   client: myDatabaseClient,
///   dialect: const PostgreSqlDialect(),
/// );
///
/// final users = factory.createSimple<User, String>();
/// ```
///
/// ### See Also
/// - [SimpleJetleafRepository], the default repository implementation.
/// - [ProxyableRepository], used for derived queries.
/// - [PoolLeasingDatabaseClient], the pool-backed client.
/// {@endtemplate}
final class RepositoryFactorySupport with EqualsAndHashCode {
  /// {@template jetleaf_repository_factory_support_class}
  /// Reflective class descriptor for [RepositoryFactorySupport].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<RepositoryFactorySupport> CLASS = Class<RepositoryFactorySupport>(null, PackageNames.DATA);

  /// {@template jetleaf_repository_factory_support_client}
  /// The fixed client, or `null` when the factory leases from [_pool].
  ///
  /// Exactly one of this field and [_pool] is non-null. When set, every
  /// repository operation uses this client directly.
  /// {@endtemplate}
  final DatabaseClient? _client;

  /// {@template jetleaf_repository_factory_support_pool}
  /// The connection pool, or `null` when the factory uses [_client].
  ///
  /// Exactly one of this field and [_client] is non-null. When set,
  /// [getEffectiveClient] wraps it in a leasing facade that takes one
  /// connection per operation.
  /// {@endtemplate}
  final ConnectionPool? _pool;

  /// {@template jetleaf_repository_factory_support_dialect}
  /// The dialect used to render SQL or document queries.
  ///
  /// Never null: it is the configured dialect or [getDefaultDialect]. It is
  /// passed to every repository this factory creates.
  /// {@endtemplate}
  final DatabaseDialect _dialect;

  /// {@template jetleaf_repository_factory_support_base_implementation}
  /// Optional replacement for the default repository constructor.
  ///
  /// When set, [_createBase] calls it instead of constructing a
  /// [SimpleJetleafRepository], then attaches [_auditorAware] if the produced
  /// repository has none.
  /// {@endtemplate}
  final RepositoryCreator? _baseImplementation;

  /// {@template jetleaf_repository_factory_support_metadata_registry}
  /// Registry consulted for entity mapping.
  ///
  /// Resolves the [EntityMetadata] for an entity type when repositories are
  /// created. Defaults to the shared [DefaultEntityMetadataRegistry].
  /// {@endtemplate}
  final EntityMetadataRegistry _metadataRegistry;

  /// {@template jetleaf_repository_factory_support_dialect_registry}
  /// Registry consulted for dialect lookups by name or URL.
  ///
  /// It is exposed for callers that need to resolve a dialect explicitly. It
  /// does not select the dialect used by repositories; [_dialect] does.
  /// {@endtemplate}
  final DialectRegistry _dialectRegistry;

  /// {@template jetleaf_repository_factory_support_converter_registry}
  /// Registry used for attribute-to-column conversion.
  ///
  /// Shared by every repository created here. Defaults to the shared
  /// [DefaultTypeConverterRegistry].
  /// {@endtemplate}
  final TypeConverterRegistry _converterRegistry;

  /// {@template jetleaf_repository_factory_support_auditor_aware}
  /// Optional source of the current user for auditing annotations.
  ///
  /// When set, it populates `@CreatedBy` and `@LastModifiedBy` fields. It is
  /// also attached to repositories produced by a custom [_baseImplementation]
  /// when they have no provider of their own.
  /// {@endtemplate}
  final AuditorAware<dynamic>? _auditorAware;

  /// {@template jetleaf_repository_factory_support_event_bus}
  /// Optional event bus passed to repositories so `@DomainEvents` methods can
  /// publish after a write.
  /// {@endtemplate}
  final ApplicationEventBus? _eventBus;

  /// {@template jetleaf_repository_factory_support_query_lookup_strategy}
  /// Optional strategy deciding between declared and derived query execution.
  ///
  /// `null` keeps the framework default: `@Query` wins, otherwise the method
  /// name is derived.
  /// {@endtemplate}
  final RepositoryQueryLookupStrategy? _queryLookupStrategy;

  /// {@template jetleaf_repository_factory_support_repository_cache}
  /// Simple repositories by entity type.
  ///
  /// The key is the entity type only, so an entry created for
  /// `SimpleJetleafRepository<User, String>` is also returned for a request
  /// with a different identifier type. [clear] empties it; repositories
  /// already handed out are not affected.
  /// {@endtemplate}
  final Map<Type, SimpleJetleafRepository<dynamic, Object?>> _repositoryCache = {};

  /// {@template jetleaf_repository_factory_support_get_default_dialect}
  /// Returns the default dialect when none is configured.
  ///
  /// It is SQLite from the shared [DialectRegistry]: the embedded,
  /// zero-configuration option.
  ///
  /// ### Returns
  /// The `SqliteDialect` registered under `sqlite`.
  ///
  /// ### Notes
  /// This is a fallback, not a recommendation. If your driver is PostgreSQL
  /// or MySQL, pass the matching dialect explicitly, otherwise repositories
  /// render SQLite SQL. See the dialect page for the supported engines.
  ///
  /// ### Example
  /// ```dart
  /// final dialect = RepositoryFactorySupport.getDefaultDialect();
  /// print(dialect.getName()); // sqlite
  /// ```
  /// {@endtemplate}
  static DatabaseDialect getDefaultDialect() => DefaultDialectRegistry.getSharedInstance().getDialect('sqlite');

  /// {@template jetleaf_repository_factory_support_constructor}
  /// Creates a factory.
  ///
  /// ### Parameters
  /// Exactly one of [client] and [pool] must be given:
  /// - [client]: a fixed [DatabaseClient] used for every operation.
  /// - [pool]: a [ConnectionPool] from which one connection is leased per
  ///   operation.
  ///
  /// The rest are optional:
  /// - [dialect]: defaults to [getDefaultDialect] (SQLite).
  /// - [baseImplementation]: replaces the default repository constructor.
  /// - [metadataRegistry], [dialectRegistry], [converterRegistry]: default to
  ///   their shared instances.
  /// - [auditorAware]: populates `@CreatedBy` / `@LastModifiedBy`.
  /// - [queryLookupStrategy]: decides between declared and derived query
  ///   execution; when omitted, a `@Query` method runs as declared and every
  ///   other method runs as derived.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when both [client] and [pool] are given, or
  /// neither.
  ///
  /// ### Example
  /// ```dart
  /// final factory = RepositoryFactorySupport(
  ///   pool: connectionPool,
  ///   dialect: const PostgreSqlDialect(),
  /// );
  /// ```
  ///
  /// {@macro jetleaf_repository_factory_support}
  /// {@endtemplate}
  RepositoryFactorySupport({
    DatabaseClient? client,
    ConnectionPool? pool,
    DatabaseDialect? dialect,
    RepositoryCreator? baseImplementation,
    EntityMetadataRegistry? metadataRegistry,
    DialectRegistry? dialectRegistry,
    TypeConverterRegistry? converterRegistry,
    AuditorAware<dynamic>? auditorAware,
    RepositoryQueryLookupStrategy? queryLookupStrategy,
    ApplicationEventBus? eventBus,
  })  : _client = client,
        _pool = pool,
        _dialect = dialect ?? getDefaultDialect(),
        _baseImplementation = baseImplementation,
        _metadataRegistry = metadataRegistry ?? DefaultEntityMetadataRegistry.getSharedInstance(),
        _dialectRegistry = dialectRegistry ?? DefaultDialectRegistry.getSharedInstance(),
        _converterRegistry = converterRegistry ?? DefaultTypeConverterRegistry.getSharedInstance(),
        _auditorAware = auditorAware,
        _eventBus = eventBus,
        _queryLookupStrategy = queryLookupStrategy
  {
    if ((_client == null) == (_pool == null)) {
      throw IllegalArgumentException('Exactly one of RepositoryFactorySupport.client and .pool must be provided');
    }
  }

  /// {@template jetleaf_repository_factory_support_get_client}
  /// Returns the fixed [DatabaseClient], or `null` when configured with a pool.
  ///
  /// ### Returns
  /// The client passed to the constructor, or `null` for a pool-backed
  /// factory.
  ///
  /// ### Notes
  /// Exactly one of the client and the pool is configured. This getter exposes
  /// only the fixed client: it returns `null` even though a pool-backed
  /// factory still has a usable client. Use [getEffectiveClient] for the
  /// client repositories actually use.
  ///
  /// ### Example
  /// ```dart
  /// final client = factory.getClient();
  /// if (client != null) {
  ///   // configured with a fixed client
  /// }
  /// ```
  ///
  /// ### See Also
  /// - [getPool]
  /// - [getEffectiveClient]
  /// {@endtemplate}
  DatabaseClient? getClient() => _client;

  /// {@template jetleaf_repository_factory_support_get_pool}
  /// Returns the [ConnectionPool], or `null` when configured with a fixed client.
  ///
  /// ### Returns
  /// The pool passed to the constructor, or `null` for a client-backed
  /// factory.
  ///
  /// ### Notes
  /// When set, [getEffectiveClient] returns a leasing facade over this pool:
  /// each operation takes one connection and returns it. The pool itself is
  /// owned by the caller, not by the factory.
  ///
  /// ### Example
  /// ```dart
  /// final pool = factory.getPool();
  /// if (pool != null) {
  ///   print('${pool.getActiveCount()} active connections');
  /// }
  /// ```
  ///
  /// ### See Also
  /// - [getClient]
  /// - [getEffectiveClient]
  /// {@endtemplate}
  ConnectionPool? getPool() => _pool;

  /// {@template jetleaf_repository_factory_support_get_dialect}
  /// Returns the [DatabaseDialect] used to render SQL or document queries.
  ///
  /// ### Returns
  /// The configured dialect, or SQLite when none was supplied.
  ///
  /// ### Notes
  /// The dialect is fixed for the factory's lifetime and is handed to every
  /// repository it creates. It decides placeholder style, quoting, DDL and
  /// type mapping. The dialect registry is not consulted here; see
  /// [getDialectRegistry].
  ///
  /// ### Example
  /// ```dart
  /// final dialect = factory.getDialect();
  /// print(dialect.getName()); // e.g. postgresql
  /// ```
  /// {@endtemplate}
  DatabaseDialect getDialect() => _dialect;

  /// {@template jetleaf_repository_factory_support_get_base_implementation}
  /// Returns the optional custom base repository constructor.
  ///
  /// ### Returns
  /// The [RepositoryCreator] passed to the constructor, or `null` when the
  /// default [SimpleJetleafRepository] is used.
  ///
  /// ### Notes
  /// When present, [_createBase] calls it with the resolved metadata, client,
  /// dialect and converters. This is the extension point for substituting a
  /// repository implementation without replacing the factory.
  ///
  /// ### Example
  /// ```dart
  /// final creator = factory.getBaseImplementation();
  /// if (creator != null) {
  ///   // a custom repository implementation is configured
  /// }
  /// ```
  /// {@endtemplate}
  RepositoryCreator? getBaseImplementation() => _baseImplementation;

  /// {@template jetleaf_repository_factory_support_get_metadata_registry}
  /// Returns the [EntityMetadataRegistry] consulted for entity mapping.
  ///
  /// ### Returns
  /// The configured registry, or the shared default.
  ///
  /// ### Notes
  /// It resolves the table, columns, identifiers, relationships and indexes
  /// for an entity type when a repository is created. Because repositories are
  /// cached, changes to the registry only affect repositories created
  /// afterwards; call [clear] to force a rebuild.
  ///
  /// ### Example
  /// ```dart
  /// final metadata = factory.getMetadataRegistry().get<User>();
  /// print(metadata.getTableName());
  /// ```
  /// {@endtemplate}
  EntityMetadataRegistry getMetadataRegistry() => _metadataRegistry;

  /// {@template jetleaf_repository_factory_support_get_dialect_registry}
  /// Returns the [DialectRegistry] consulted when resolving dialects by name.
  ///
  /// ### Returns
  /// The configured registry, or the shared default.
  ///
  /// ### Notes
  /// This registry is for explicit lookups by name or URL, such as
  /// `registry.getDialect('postgres')`. It does not select the dialect used
  /// for repository execution; [getDialect] is the configured one.
  ///
  /// ### Example
  /// ```dart
  /// final postgres = factory.getDialectRegistry().getDialect('postgres');
  /// ```
  /// {@endtemplate}
  DialectRegistry getDialectRegistry() => _dialectRegistry;

  /// {@template jetleaf_repository_factory_support_get_type_converter_registry}
  /// Returns the [TypeConverterRegistry] used for attribute/column conversion.
  ///
  /// ### Returns
  /// The configured registry, or the shared default.
  ///
  /// ### Notes
  /// The same registry is shared by every repository this factory creates. It
  /// converts Dart attribute values to column values and back. Custom
  /// converters should be registered there before repositories are created.
  ///
  /// ### Example
  /// ```dart
  /// factory.getTypeConverterRegistry().register(const MoneyConverter());
  /// ```
  /// {@endtemplate}
  TypeConverterRegistry getTypeConverterRegistry() => _converterRegistry;

  /// {@template jetleaf_repository_factory_support_get_auditor_aware}
  /// Returns the optional [AuditorAware] provider for `@CreatedBy` /
  /// `@LastModifiedBy`.
  ///
  /// ### Returns
  /// The provider passed to the constructor, or `null` when no auditing
  /// provider is configured.
  ///
  /// ### Notes
  /// It supplies the current user when entities are saved. Repositories built
  /// by a custom [RepositoryCreator] receive it only if they have no provider
  /// of their own.
  ///
  /// ### Example
  /// ```dart
  /// final auditor = factory.getAuditorAware();
  /// final current = auditor == null ? null : await auditor.getCurrentAuditor();
  /// ```
  /// {@endtemplate}
  AuditorAware<dynamic>? getAuditorAware() => _auditorAware;

  /// {@template jetleaf_repository_factory_support_get_query_lookup_strategy}
  /// Returns the optional custom query lookup strategy.
  ///
  /// `null` means the repository proxy keeps the framework default
  /// (declared `@Query` first, derived otherwise).
  /// {@endtemplate}
  RepositoryQueryLookupStrategy? getQueryLookupStrategy() => _queryLookupStrategy;

  /// {@template jetleaf_repository_factory_support_get_effective_client}
  /// Returns the [DatabaseClient] repositories actually use.
  ///
  /// ### Returns
  /// The fixed client, or a [PoolLeasingDatabaseClient] over the pool. Never `null`.
  ///
  /// ### Behavior
  /// With a pool, the leasing client takes one connection per operation and
  /// returns it afterwards. The facade is created per call, but all instances
  /// share the same pool.
  ///
  /// ### Example
  /// ```dart
  /// final client = factory.getEffectiveClient();
  /// final rows = await client.query('SELECT * FROM users');
  /// ```
  /// {@endtemplate}
  DatabaseClient getEffectiveClient() {
    if (_client != null) {
      return _client;
    }

    return PoolLeasingDatabaseClient(_pool!);
  }

  /// {@template jetleaf_repository_factory_support_create_simple}
  /// Creates (or returns the cached) simple repository for entity [E] with
  /// identifier [I].
  ///
  /// ### Type parameters
  /// - [E]: the entity type.
  /// - [I]: the identifier type.
  ///
  /// ### Returns
  /// A [SimpleJetleafRepository] wired to the effective client, the dialect and
  /// the converter registry.
  ///
  /// ### Behavior
  /// The cache is keyed by [E] only. A second call with the same entity type
  /// but a different identifier type returns the cached repository, cast to
  /// the requested type, so keep the identifier type consistent per entity.
  ///
  /// ### Example
  /// ```dart
  /// final users = factory.createSimple<User, String>();
  /// ```
  /// {@endtemplate}
  SimpleJetleafRepository<E, I> createSimple<E, I>() {
    final cached = _repositoryCache[E];
    if (cached is SimpleJetleafRepository<E, I>) {
      return cached;
    }

    final metadata = _metadataRegistry.get<E>();
    final repository = _createBase<E, I>(
      metadata,
      getEffectiveClient(),
      _dialect,
      _converterRegistry,
    );
    _repositoryCache[E] = repository;
    return repository;
  }

  /// {@template jetleaf_repository_factory_support_create_dynamic}
  /// Creates a dynamic proxy for a `dynamic` repository call site of
  /// [repositoryContractType].
  ///
  /// ### Parameters
  /// - [repositoryContractType]: a type that extends or implements a generic
  ///   repository (for example `Repository<User, String>`), so the entity type
  ///   can be inferred from its type arguments.
  ///
  /// ### Returns
  /// The proxy, cast to [R].
  ///
  /// ### Throws
  /// [EntityMappingException] when the entity type cannot be inferred. Pass it
  /// explicitly with [createSimple] instead.
  ///
  /// ### Example
  /// ```dart
  /// abstract interface class UserQuery implements Repository<User, String> {
  ///   Future<User?> findByEmail(String email);
  /// }
  ///
  /// final users = factory.createDynamic<UserQuery>(UserQuery);
  /// ```
  /// {@endtemplate}
  R createDynamic<R>(Type repositoryContractType) {
    final entityType = _entityTypeOf(repositoryContractType);
    final metadata = _metadataRegistry.getForType(entityType);

    final proxy = ProxyableRepository(
      repositoryClass: Class.forName<dynamic>(repositoryContractType.toString()),
      metadata: metadata,
      client: getEffectiveClient(),
      dialect: _dialect,
      simple: _createBase<dynamic, Object?>(
        metadata,
        getEffectiveClient(),
        _dialect,
        _converterRegistry,
      ),
    );

    return proxy as R;
  }

  /// {@template jetleaf_repository_factory_support_create_for_type}
  /// Creates (or returns the cached) repository for a raw [entityType].
  ///
  /// ### Parameters
  /// - [entityType]: the runtime entity type. Its metadata is resolved through
  ///   the metadata registry.
  ///
  /// ### Returns
  /// A repository typed as `SimpleJetleafRepository<dynamic, Object?>`.
  ///
  /// ### Behavior
  /// Equivalent to [createSimple] when the entity type is not statically known.
  /// It shares the same cache, keyed by [entityType], so mixing calls returns
  /// the same instance.
  ///
  /// ### Example
  /// ```dart
  /// final repository = factory.createForType(User);
  /// final users = await repository.findAll();
  /// ```
  /// {@endtemplate}
  SimpleJetleafRepository<dynamic, Object?> createForType(Type entityType) {
    final cached = _repositoryCache[entityType];
    if (cached != null) {
      return cached;
    }

    final metadata = _metadataRegistry.getForType(entityType);
    final repo = _createBase<dynamic, Object?>(
      metadata,
      getEffectiveClient(),
      _dialect,
      _converterRegistry,
    );
    _repositoryCache[entityType] = repo;
    return repo;
  }

  /// {@template jetleaf_repository_factory_support_create_base}
  /// Builds one repository from already-resolved infrastructure.
  ///
  /// ### Parameters
  /// - [metadata]: the entity mapping.
  /// - [client]: the effective client.
  /// - [dialect]: the configured dialect.
  /// - [converters]: the converter registry.
  ///
  /// ### Returns
  /// A repository cast to `SimpleJetleafRepository<E, I>`.
  ///
  /// ### Behavior
  /// When a [RepositoryCreator] was configured, it is used and the auditor
  /// provider is attached if the created repository has none. Otherwise a
  /// [SimpleJetleafRepository] is constructed directly.
  /// {@endtemplate}
  SimpleJetleafRepository<E, I> _createBase<E, I>(
    EntityMetadata<E> metadata,
    DatabaseClient client,
    DatabaseDialect dialect,
    TypeConverterRegistry converters,
  ) {
    final custom = _baseImplementation;
    if (custom != null) {
      final repo = custom(metadata, client, dialect, converters);
      if (_auditorAware != null && repo.getAuditorAware() == null) {
        repo.setAuditorAware(_auditorAware);
      }
      return repo as SimpleJetleafRepository<E, I>;
    }

    return SimpleJetleafRepository<E, I>(
      metadata,
      client,
      dialect,
      converters: converters,
      auditorAware: _auditorAware,
      eventBus: _eventBus,
    );
  }

  /// {@template jetleaf_repository_factory_support_entity_type_of}
  /// Infers the entity type from a repository contract type.
  ///
  /// ### Parameters
  /// - [repositoryContractType]: a type that extends or implements a generic
  ///   repository.
  ///
  /// ### Returns
  /// The first interface or superclass type argument that is neither `Object`
  /// nor `dynamic`.
  ///
  /// ### Throws
  /// [EntityMappingException] when the type is not materialized or has no
  /// generic repository supertype.
  /// {@endtemplate}
  Type _entityTypeOf(Type repositoryContractType) {
    try {
      final contract = Class.forName<dynamic>(repositoryContractType.toString());
      for (final argument in contract.getAllInterfaceArguments()) {
        final type = argument.getType();
        if (type != Object && type != dynamic) {
          return type;
        }
      }

      for (final argument in contract.getSuperClassArguments()) {
        final type = argument.getType();
        if (type != Object && type != dynamic) {
          return type;
        }
      }
    } catch (_) {
      // Not materialized or not generic — handled below.
    }

    throw EntityMappingException(
      'Cannot infer the entity type of $repositoryContractType — '
      'pass it explicitly via createSimple<Entity, Id>() instead',
    );
  }

  /// {@template jetleaf_repository_factory_support_clear}
  /// Drops all cached repositories.
  ///
  /// ### Behavior
  /// Empties the cache that [createSimple] and [createForType] share.
  /// Repositories already handed out keep working; later calls build fresh
  /// instances from the current registry contents.
  ///
  /// ### When to call it
  /// - After mutating the metadata registry or the converter registry, so new
  ///   repositories pick the changes up.
  /// - Between tests, so cached repositories do not leak state from one test
  ///   to the next.
  ///
  /// ### Example
  /// ```dart
  /// factory.getMetadataRegistry().setNamingStrategy(CamelCaseNamingStrategy());
  /// factory.clear(); // next createSimple() rebuilds with the new strategy
  /// ```
  /// {@endtemplate}
  void clear() => _repositoryCache.clear();

  @override
  List<Object?> equalizedProperties() => [_client, _pool, _dialect, runtimeType];
}