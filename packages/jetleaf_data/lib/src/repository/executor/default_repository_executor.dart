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

import 'package:jetleaf_core/intercept.dart';
import 'package:jetleaf_core/lang.dart';

import '../../../repository.dart';
import '../../core/zone/zone_repository_invocation_holder.dart';
import '../../exception/result_exception.dart';
import '../../paging/page.dart';
import '../../paging/pageable.dart';
import '../../paging/sort.dart';
import '../../query/example/example.dart';
import '../../query/example/example_predicate_builder.dart';
import '../../query/query_criteria.dart';

/// {@template jetleaf_default_repository_executor}
/// Default production implementation of [RepositoryExecutor], backed by
/// [RepositoryFactorySupport].
///
/// [DefaultRepositoryExecutor] connects Jetleaf's class-based repository
/// hierarchy ([Repository], [CrudRepository], [ListCrudRepository],
/// [PagingAndSortRepository], [ListPagingAndSortRepository],
/// [JetleafRepository]) with the entity-mapping, dialect and query-derivation
/// engine in [SimpleJetleafRepository] and [ProxyableRepository].
///
/// ### Two entry paths
/// 1. **Direct executor methods.** [findById], [findAll], [save], [delete],
///    [findPage], [deleteAllInBatch] and the rest resolve the entity's
///    [SimpleJetleafRepository] through [_repoFor] and call it.
/// 2. **Query entry points.** When a custom method on a `@Repository` class is
///    intercepted by `RepositoryMethodInterceptor`, the active
///    [MethodInvocation] is bound in [ZoneRepositoryInvocationHolder]. A call
///    to `query()`, `queryList()` or `querySet()` inside that method reaches
///    [execute] or [executeIterable], which dispatch the bound invocation
///    through [_dispatchInvocation]: the method name is parsed (or its
///    `@Query` read), the arguments are bound, and the query runs against the
///    configured dialect and client.
///
/// ### Entity resolution
/// The target entity type comes from the repository passed to the executor, or
/// from the invocation target. It must be a concrete type: a `dynamic` or
/// `Object` entity yields no result. Metadata, the simple repository, the
/// client and the dialect are all obtained from the factory.
///
/// ### Configuration
/// The executor holds one [RepositoryFactorySupport]. Register your own
/// executor subclass as a pod to change client or dialect selection; see
/// [getFactory] for the backing configuration.
///
/// ### Usage Example
/// ```dart
/// Future<User?> loadUser(
///   RepositoryFactorySupport factory,
///   Repository<User, String> users,
/// ) {
///   final executor = DefaultRepositoryExecutor(factory);
///   return executor.findById<User, String>('user-1', users);
/// }
/// ```
///
/// ### See Also
/// - [RepositoryExecutor], the contract.
/// - [RepositoryFactorySupport], the configuration source.
/// - [SimpleJetleafRepository] and [ProxyableRepository], the execution
///   engine.
/// {@endtemplate}
class DefaultRepositoryExecutor extends RepositoryExecutor with EqualsAndHashCode {
  /// {@template jetleaf_default_repository_executor_class}
  /// Reflective class descriptor for [DefaultRepositoryExecutor].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<DefaultRepositoryExecutor> CLASS = Class<DefaultRepositoryExecutor>(null, PackageNames.DATA);

  /// {@template jetleaf_default_repository_executor_factory}
  /// The factory that supplies entity metadata, simple repositories, the
  /// database client and the dialect for every operation.
  ///
  /// [DefaultRepositoryExecutor] holds one factory for its lifetime. It is
  /// used by:
  ///
  /// - [_repoFor], which creates or looks up the entity's
  ///   [SimpleJetleafRepository];
  /// - [_dispatchInvocation], which reads the metadata registry, the simple
  ///   repository, the effective client and the dialect from it;
  /// - [getFactory], which exposes it to callers.
  ///
  /// It is also part of the executor's equality: two executors are equal when
  /// they wrap the same factory.
  /// {@endtemplate}
  final RepositoryFactorySupport _factory;

  /// {@macro jetleaf_default_repository_executor}
  const DefaultRepositoryExecutor(this._factory);

  /// {@template jetleaf_default_repository_executor_get_factory}
  /// Returns the backing [RepositoryFactorySupport].
  ///
  /// Use it to reach the configured [DatabaseClient], [DatabaseDialect],
  /// [EntityMetadataRegistry] or [TypeConverterRegistry] from code that already
  /// holds the executor, for example a custom [RepositoryExecutor] subclass or
  /// a test.
  /// {@endtemplate}
  RepositoryFactorySupport getFactory() => _factory;

  /// {@template jetleaf_default_repository_executor_repo_for}
  /// Returns the [SimpleJetleafRepository] that performs operations for
  /// [repository].
  ///
  /// Two cases:
  ///
  /// - When the generic [T] is concrete (not `dynamic` or `Object`), it calls
  ///   `createSimple<T, ID>()`. The factory caches simple repositories by
  ///   entity type, so repeated calls share one instance.
  /// - Otherwise it reads the entity type from the repository and calls
  ///   `createForType`, casting the result. Use this when only the runtime
  ///   repository knows its entity type.
  /// {@endtemplate}
  SimpleJetleafRepository<T, ID> _repoFor<T, ID>(Repository<T, ID> repository) {
    if (T != dynamic && T != Object) {
      return _factory.createSimple<T, ID>();
    }
    final entityType = repository.getType();
    return _factory.createForType(entityType) as SimpleJetleafRepository<T, ID>;
  }

  @override
  Future<T?> execute<T>([Repository<dynamic, dynamic>? repository]) async {
    final invocation = ZoneRepositoryInvocationHolder.getCurrent();
    if (invocation == null) {
      return null;
    }

    final result = await _dispatchInvocation(invocation, repository);
    final resolved = result is Stream ? await result.toList() : result;
    final value = resolved is Iterable ? (resolved.isEmpty ? null : resolved.first) : resolved;
    if (value == null && _requiresValue<T>()) {
      throw EmptyResultDataAccessException(
        'Query ${invocation.getMethod().getName()} returned no result, but '
        '${T.toString()} is non-nullable',
      );
    }
    return value as T?;
  }

  /// {@template jetleaf_default_repository_executor_requires_value}
  /// Whether a `null` result for [T] is an error rather than a valid value.
  ///
  /// Nullable types, `dynamic`, `void`, `Never` and `Null` can legitimately
  /// receive `null`; every other type represents a required value.
  /// {@endtemplate}
  bool _requiresValue<T>() {
    final name = T.toString();
    if (name == 'dynamic' || name == 'void' || name == 'Never' || name == 'Null') {
      return false;
    }
    return !name.endsWith('?');
  }

  @override
  Future<Iterable<T>> executeIterable<T>([Repository<dynamic, dynamic>? repository]) async {
    final invocation = ZoneRepositoryInvocationHolder.getCurrent();
    if (invocation == null) {
      return const [];
    }

    final result = await _dispatchInvocation(invocation, repository);
    if (result == null) {
      return const [];
    }
    // A streaming query method is intercepted as a lazy Stream by the proxy,
    // while the generated method that called queryIterable expects an
    // Iterable. Drain the stream here so its elements keep their type instead
    // of being cast as a whole to T.
    if (result is Stream) {
      final rows = await result.toList();
      return rows.cast<T>();
    }
    if (result is Iterable) {
      return result.cast<T>();
    }
    return <T>[result as T];
  }

  @override
  Stream<T> executeStream<T>([Repository<dynamic, dynamic>? repository]) {
    // The invocation is bound only while the intercepted method runs, so it
    // must be captured eagerly. The returned stream is still lazy: it uses the
    // captured invocation when listened to, and resolving the ambient client
    // happens inside the stream body.
    final invocation = ZoneRepositoryInvocationHolder.getCurrent();
    if (invocation == null) {
      return const Stream.empty();
    }

    return _streamInvocation<T>(invocation, repository);
  }

  /// {@template jetleaf_default_repository_executor_stream_invocation}
  /// Streams the result of an already captured [invocation].
  ///
  /// The dispatch is lazy for stream-shaped methods: it returns the stream
  /// produced by the proxy without draining it, so rows are read only when the
  /// caller listens and stop when the subscription is cancelled. A stream is
  /// forwarded element by element with its type checked against `T`, an
  /// iterable is yielded in order, and any other value becomes a one-element
  /// stream.
  ///
  /// ### Parameters
  /// - [invocation]: the intercepted call, captured while its zone binding was
  ///   active.
  /// - [repository]: the repository the call belongs to, when known.
  ///
  /// ### Returns
  /// A single-subscription stream of `T`.
  /// {@endtemplate}
  Stream<T> _streamInvocation<T>(
    MethodInvocation<dynamic> invocation,
    Repository<dynamic, dynamic>? repository,
  ) async* {
    final result = await _dispatchInvocation(invocation, repository);
    if (result == null) {
      return;
    }

    if (result is Stream) {
      await for (final element in result) {
        yield element as T;
      }
      return;
    }

    if (result is Iterable) {
      for (final element in result) {
        yield element as T;
      }
      return;
    }

    yield result as T;
  }

  /// {@template jetleaf_default_repository_executor_dispatch_invocation}
  /// Builds a proxy for [invocation] and runs the derived or declared query.
  ///
  /// ### Parameters
  /// - [invocation]: the intercepted repository call, carrying the target, the
  ///   method and the bound arguments.
  /// - [repository]: the repository to resolve the entity type from. When
  ///   `null`, the invocation's target is used.
  ///
  /// ### Resolution steps
  ///
  /// 1. The target is [repository] when supplied, otherwise the invocation's
  ///    target.
  /// 2. The entity type is read from the target when it is a [Repository]. A
  ///    `null`, `dynamic` or `Object` type returns `null`: there is no entity
  ///    to map.
  /// 3. Entity metadata comes from the factory's metadata registry, and the
  ///    simple repository is created for the entity type.
  /// 4. A [ProxyableRepository] is built for the method's declaring class
  ///    with the factory's effective client and dialect.
  /// 5. Arguments are normalized: positional arguments stay a list, and named
  ///    arguments are converted from `String` keys to [Symbol] keys, the form
  ///    [ProxyableRepository.invokeMethod] expects.
  ///
  /// ### Returns
  /// Whatever the proxy returns: an entity, a list, a count, `null`, and so
  /// on. Exceptions from query derivation, conversion or the database
  /// propagate to the caller.
  /// {@endtemplate}
  Future<dynamic> _dispatchInvocation(MethodInvocation<dynamic> invocation, Repository<dynamic, dynamic>? repository) async {
    final target = repository ?? invocation.getTarget();
    final method = invocation.getMethod();
    final entityType = target is Repository ? target.getType() : null;
    if (entityType == null || entityType == dynamic || entityType == Object) {
      return null;
    }

    final metadata = _factory.getMetadataRegistry().getForType(entityType);
    final simple = _factory.createForType(entityType);
    // The repository instance carries reified type arguments
    // (`JetleafRepository<Account, String>`), so its page factory produces a
    // real `Page<Account>` even though the proxy itself is erased.
    final pageFactory = target is Repository
      ? (List<dynamic> rows, Pageable pageable, int total) => target.createPage(rows, pageable, total)
      : null;
    final proxy = ProxyableRepository(
      repositoryClass: method.getDeclaringClass(),
      metadata: metadata,
      client: _factory.getEffectiveClient(),
      dialect: _factory.getDialect(),
      simple: simple,
      pageFactory: pageFactory,
      lookupStrategy: _factory.getQueryLookupStrategy(),
    );

    final args = invocation.getArgument();
    final positional = args?.getPositionalArguments() ?? const <Object?>[];
    final namedStrings = args?.getNamedArguments() ?? const <String, Object?>{};
    final namedSymbols = <Symbol, Object?>{
      for (final entry in namedStrings.entries) ...{
        Symbol(entry.key): entry.value
      },
    };

    return proxy.invokeMethod(method, positional, namedSymbols);
  }

  @override
  Future<T?> findById<T, ID>(ID id, Repository<T, ID> repository) => _repoFor(repository).findById(id);

  @override
  Future<T?> findByProperty<T, ID>(
    String property,
    bool ignoreCase,
    Repository<T, ID> repository, [
    Object? value,
  ]) => _repoFor(repository).findByProperty(property, ignoreCase, value);

  @override
  Future<Iterable<T>> findByExample<T, ID>(
    Example<T> example,
    Repository<T, ID> repository,
  ) async {
    final entityType = repository.getType();
    final metadata = _factory.getMetadataRegistry().getForType(entityType);
    final simple = _factory.createForType(entityType);
    final predicate = const ExamplePredicateBuilder().build(example, metadata);
    final rows = await simple.executeCriteria(predicate.toQueryCriteria(metadata));
    return rows.cast<T>();
  }

  @override
  Future<void> fetchCollections<T, ID>(
    List<T> owners,
    List<String> paths,
    Repository<T, ID> repository,
  ) async {
    if (owners.isEmpty) return;
    final entityType = repository.getType();
    final metadata = _factory.getMetadataRegistry().getForType(entityType);
    final simple = _factory.createForType(entityType);
    await simple.fetchCollectionsForCriteria(
      QueryCriteria.select(metadata: metadata, fetchPaths: paths),
      owners,
    );
  }

  @override
  Future<bool> existsById<T, ID>(ID id, Repository<T, ID> repository) => _repoFor(repository).existsById(id);

  @override
  Future<Iterable<T>> findAll<T, ID>(Repository<T, ID> repository) => _repoFor(repository).findAll();

  @override
  Future<Iterable<T>> findAllById<T, ID>(
    Iterable<ID> ids,
    Repository<T, ID> repository,
  ) => _repoFor(repository).findAllById(ids);

  @override
  Future<int> getCount<T, ID>(Repository<T, ID> repository) => _repoFor(repository).count();

  @override
  Future<S> save<T, ID, S extends T>(
    S entity,
    Repository<T, ID> repository,
  ) => _repoFor(repository).save<S>(entity);

  @override
  Future<Iterable<S>> saveAll<T, ID, S extends T>(
    Iterable<S> entities,
    Repository<T, ID> repository,
  ) => _repoFor(repository).saveAll<S>(entities);

  @override
  Future<void> flush<T, ID>(Repository<T, ID> repository) => _repoFor(repository).flush();

  @override
  Future<S> saveAndFlush<T, ID, S extends T>(
    S entity,
    Repository<T, ID> repository,
  ) => _repoFor(repository).saveAndFlush<S>(entity);

  @override
  Future<List<S>> saveAllAndFlush<T, ID, S extends T>(
    Iterable<S> entities,
    Repository<T, ID> repository,
  ) => _repoFor(repository).saveAllAndFlush<S>(entities);

  @override
  Future<void> deleteById<T, ID>(ID id, Repository<T, ID> repository) => _repoFor(repository).deleteById(id);

  @override
  Future<void> deleteEntity<T, ID>(T entity, Repository<T, ID> repository) => _repoFor(repository).delete(entity);

  @override
  Future<void> deleteAllById<T, ID>(
    Iterable<ID> ids,
    Repository<T, ID> repository,
  ) => _repoFor(repository).deleteAllById(ids);

  @override
  Future<void> deleteAllEntities<T, ID>(
    Iterable<T> entities,
    Repository<T, ID> repository,
  ) => _repoFor(repository).deleteAllByEntities(entities);

  @override
  Future<void> deleteAllInBatch<T, ID>(
    Iterable<T> entities,
    Repository<T, ID> repository,
  ) => _repoFor(repository).deleteAllInBatch(entities);

  @override
  Future<void> deleteAll<T, ID>(Repository<T, ID> repository) => _repoFor(repository).deleteAllRecords();

  @override
  Future<Iterable<T>> findAllSorted<T, ID>(
    Sort sort,
    Repository<T, ID> repository,
  ) => _repoFor(repository).findAllSorted(sort);

  @override
  Future<Page<T>> findPage<T, ID>(
    Pageable pageable,
    Repository<T, ID> repository,
  ) => _repoFor(repository).findPage(pageable);

  @override
  Stream<T> streamAll<T, ID>(
    Repository<T, ID> repository, {
    int batchSize = RepositoryExecutor.DEFAULT_STREAM_BATCH_SIZE,
  }) => _repoFor(repository).streamAllRows();

  @override
  Stream<T> streamAllSorted<T, ID>(
    Sort sort,
    Repository<T, ID> repository, {
    int batchSize = RepositoryExecutor.DEFAULT_STREAM_BATCH_SIZE,
  }) => _repoFor(repository).streamAllSortedRows(sort);

  @override
  Stream<T> streamAllById<T, ID>(
    Iterable<ID> ids,
    Repository<T, ID> repository, {
    int batchSize = RepositoryExecutor.DEFAULT_STREAM_BATCH_SIZE,
  }) async* {
    if (batchSize <= 0) {
      throw IllegalArgumentException('batchSize must be greater than zero, got $batchSize');
    }

    // Chunk the identifiers so one statement stays below the driver's
    // bound-parameter limit; each chunk streams through its own cursor.
    final chunk = <ID>[];
    for (final id in ids) {
      chunk.add(id);
      if (chunk.length < batchSize) {
        continue;
      }
      yield* _repoFor(repository).streamByIds(chunk);
      chunk.clear();
    }
    if (chunk.isNotEmpty) {
      yield* _repoFor(repository).streamByIds(chunk);
    }
  }

  @override
  List<Object?> equalizedProperties() => [_factory, runtimeType];
}