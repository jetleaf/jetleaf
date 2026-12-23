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

import 'dart:async';

import 'package:jetleaf_core/lang.dart';

import '../../paging/page.dart';
import '../../paging/page_request.dart';
import '../../paging/pageable.dart';
import '../../paging/sort.dart';
import '../../query/example/example.dart';
import '../../../repository.dart';

/// {@template jetleaf_repository_executor}
/// The strategy contract that performs repository operations for
/// [Repository] instances.
///
/// A repository does not talk to a database itself. It delegates to the
/// optional [RepositoryExecutor] stored in [Repository.executor]; when none is
/// attached, repository methods return neutral values. The executor is what
/// makes them do real work.
///
/// This abstract class supplies no-op defaults for every operation, so a
/// subclass overrides only what its store supports:
///
/// | Method family | Default result |
/// | --- | --- |
/// | Single reads ([execute], [findById], [findByProperty]) | `null` |
/// | Multi reads ([executeIterable], [findAll], [findAllById], [findAllSorted]) | An empty iterable |
/// | [existsById] | `false` |
/// | [getCount] | `0` |
/// | [save] | The entity, unchanged |
/// | [saveAll] | An empty iterable |
/// | [flush] and every delete | Nothing |
/// | [findPage] | [Page.empty] |
///
/// ### Extending it
/// Override the operations your store implements and leave the rest alone.
/// A store-backed executor typically reads entity metadata, renders a
/// statement with a dialect and executes it with a client;
/// [DefaultRepositoryExecutor] does that for the default stack.
///
/// Keep an executor stateless with respect to the repository: every method
/// receives the [Repository] it operates on, so one executor can serve many
/// repositories.
///
/// ### Implementation contract
/// - Every method receives the [Repository] it acts on. Do not cache one
///   repository inside the executor; one executor serves many.
/// - Calls must be safe to run concurrently for different repositories.
/// - Absent data is not an error: return `null`, an empty iterable, `false`
///   or `0` instead of throwing.
/// - Results are entity instances of the repository's entity type, not raw
///   rows.
/// - `T` is the entity type, `ID` the identifier type, and `S` a subtype of
///   `T` preserved by the save methods.
///
/// ### Error handling
/// The defaults never throw. An implementation that talks to a store should
/// report failures as a `DataAccessException` subtype rather than a raw driver
/// error, so callers can handle them uniformly.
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
/// - [Repository], which holds the executor.
/// - [DefaultRepositoryExecutor], the production implementation.
/// - [RepositoryFactorySupport], which supplies metadata, client and dialect.
/// {@endtemplate}
abstract class RepositoryExecutor {
  /// {@template jetleaf_repository_executor_constructor}
  /// Creates a stateless executor.
  ///
  /// Implementations that hold no mutable state should stay `const`-
  /// constructible so they can be registered as pods cheaply.
  ///
  /// {@macro jetleaf_repository_executor}
  /// {@endtemplate}
  const RepositoryExecutor();

  /// {@template jetleaf_repository_executor_class}
  /// Holds the [Class] metadata for the [RepositoryExecutor] type.
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<RepositoryExecutor> CLASS = Class<RepositoryExecutor>(null, PackageNames.DATA);

  /// {@template jetleaf_repository_executor_execute}
  /// Executes the current repository invocation and returns one result of
  /// type [T].
  ///
  /// Backs [Repository.query]. The invocation is the intercepted repository
  /// method call, so implementations read it from the active zone rather than
  /// from an argument.
  ///
  /// ### Parameters
  /// - [repository]: the repository the invocation belongs to, when known.
  ///
  /// ### Returns
  /// The single result, or `null` when there is no invocation or no result.
  /// The default returns `null`.
  ///
  /// ### Example
  /// ```dart
  /// final user = await executor.execute<User>(users);
  /// ```
  ///
  /// ### See Also
  /// - [executeIterable] for methods that return several rows.
  /// - [Repository.query], the API that calls this method.
  /// {@endtemplate}
  Future<T?> execute<T>([Repository<dynamic, dynamic>? repository]) async => null;

  /// {@template jetleaf_repository_executor_execute_iterable}
  /// Executes the current repository invocation and returns multiple results
  /// of type [T].
  ///
  /// Backs [Repository.queryIterable] and therefore `queryList()` and
  /// `querySet()`.
  ///
  /// ### Parameters
  /// - [repository]: the repository the invocation belongs to, when known.
  ///
  /// ### Returns
  /// An iterable of results, empty when there is no invocation or no result.
  /// The default returns an empty iterable.
  ///
  /// ### Example
  /// ```dart
  /// final users = await executor.executeIterable<User>(users);
  /// ```
  ///
  /// ### See Also
  /// - [execute] for single-result methods.
  /// - [Repository.queryIterable], the API that calls this method.
  /// {@endtemplate}
  Future<Iterable<T>> executeIterable<T>([Repository<dynamic, dynamic>? repository]) async => const [];

  /// {@template jetleaf_repository_executor_execute_stream}
  /// Executes the current repository invocation and returns its results as a
  /// stream of [T].
  ///
  /// Backs [Repository.queryStream] and therefore every repository method that
  /// declares a `Stream<T>` return type. The invocation is read from the active
  /// zone, like [execute] and [executeIterable], so no query is passed here.
  ///
  /// ### Parameters
  /// - [repository]: the repository the invocation belongs to, when known.
  ///
  /// ### Returns
  /// A lazy stream of results, empty when there is no invocation or no result.
  /// The default returns an empty stream.
  ///
  /// ### Behavior
  /// Implementations should not read anything before the stream is listened
  /// to, should emit each element as it becomes available, and should release
  /// the underlying cursor when the stream completes, fails or is cancelled.
  ///
  /// ### Example
  /// ```dart
  /// final users = executor.executeStream<User>(usersRepository);
  /// await for (final user in users) {
  ///   print(user.email);
  /// }
  /// ```
  ///
  /// ### See Also
  /// - [executeIterable] for an eagerly resolved collection.
  /// - [Repository.queryStream], the API that calls this method.
  /// {@endtemplate}
  Stream<T> executeStream<T>([Repository<dynamic, dynamic>? repository]) => const Stream.empty();

  /// {@template jetleaf_repository_executor_find_by_id}
  /// Finds an entity by its [id].
  ///
  /// ### Parameters
  /// - [id]: the identifier, in the repository's id type.
  /// - [repository]: the repository to read from.
  ///
  /// ### Returns
  /// The matching entity, or `null` when none exists. The default returns
  /// `null`.
  ///
  /// ### Example
  /// ```dart
  /// final user = await executor.findById<User, String>('user-1', users);
  /// ```
  /// {@endtemplate}
  Future<T?> findById<T, ID>(ID id, Repository<T, ID> repository) async => null;

  /// {@template jetleaf_repository_executor_find_by_property}
  /// Finds a single entity by a given [property].
  ///
  /// ### Parameters
  /// - [property]: the Dart property name to match.
  /// - [ignoreCase]: whether text comparison ignores case.
  /// - [repository]: the repository to read from.
  /// - [value]: the value to match. When omitted, the default executor matches
  ///   the first row where the property is not null.
  ///
  /// ### Returns
  /// The first matching entity, or `null`. The default returns `null`.
  ///
  /// ### Example
  /// ```dart
  /// final user = await executor.findByProperty<User, String>(
  ///   'email',
  ///   false,
  ///   users,
  ///   'ada@example.com',
  /// );
  /// ```
  /// {@endtemplate}
  Future<T?> findByProperty<T, ID>(String property, bool ignoreCase, Repository<T, ID> repository, [Object? value]) async => null;

  /// {@template jetleaf_repository_executor_find_by_example}
  /// Finds every entity matching [example].
  ///
  /// Backs [JetleafRepository.findAllByExample]. The example pairs a probe
  /// entity with an [ExampleMatcher], so the executor turns the participating
  /// properties into predicates instead of running a method-name query.
  ///
  /// ### Parameters
  /// - [example]: the probe and matcher.
  /// - [repository]: the repository to read from.
  ///
  /// ### Returns
  /// The matching entities, empty when nothing matches. The default returns an
  /// empty iterable.
  /// {@endtemplate}
  Future<Iterable<T>> findByExample<T, ID>(Example<T> example, Repository<T, ID> repository) async => const [];

  /// {@template jetleaf_repository_executor_fetch_collections}
  /// Hydrates the requested to-many relationships on [owners].
  ///
  /// Backs [JetleafRepository.fetchCollections]. A row cannot carry a
  /// collection, so after the owners are mapped this runs one follow-up query
  /// per path for all owners at once.
  ///
  /// ### Parameters
  /// - [owners]: the already-loaded entities.
  /// - [paths]: dotted relationship paths to load; empty means the entity's
  ///   eager collections.
  /// - [repository]: the repository the entities belong to.
  ///
  /// ### Returns
  /// Nothing; the collections on [owners] are filled in place.
  ///
  /// ### Behavior
  /// The default does nothing when no executor is attached.
  /// {@endtemplate}
  Future<void> fetchCollections<T, ID>(
    List<T> owners,
    List<String> paths,
    Repository<T, ID> repository,
  ) async {}

  /// {@template jetleaf_repository_executor_exists_by_id}
  /// Checks whether an entity with the given [id] exists.
  ///
  /// ### Parameters
  /// - [id]: the identifier to look for.
  /// - [repository]: the repository to read from.
  ///
  /// ### Returns
  /// `true` when a matching entity exists. The default returns `false`.
  ///
  /// ### Example
  /// ```dart
  /// if (await executor.existsById<User, String>('user-1', users)) {
  ///   // present
  /// }
  /// ```
  ///
  /// ### Notes
  /// An implementation should answer from a cheap existence probe when the
  /// store has one; the default executor loads the row and tests it instead.
  /// {@endtemplate}
  Future<bool> existsById<T, ID>(ID id, Repository<T, ID> repository) async => false;

  /// {@template jetleaf_repository_executor_find_all}
  /// Retrieves all entities from [repository].
  ///
  /// ### Returns
  /// An iterable of every entity, empty when the repository is empty. The
  /// default returns an empty iterable.
  ///
  /// ### Behavior
  /// The result is unbounded. Implementations may return rows in storage
  /// order; use [findAllSorted] or [findPage] when order or size matters.
  ///
  /// ### Example
  /// ```dart
  /// final all = await executor.findAll<User, String>(users);
  /// ```
  ///
  /// ### Notes
  /// The default executor's result is a [List] in storage order. Prefer
  /// [findPage] or [findAllSorted] when the table is large or order matters.
  /// {@endtemplate}
  Future<Iterable<T>> findAll<T, ID>(Repository<T, ID> repository) async => const [];

  /// {@template jetleaf_repository_executor_find_all_by_id}
  /// Retrieves all entities matching [ids].
  ///
  /// ### Parameters
  /// - [ids]: the identifiers to load. Missing ids are omitted by
  ///   implementations.
  /// - [repository]: the repository to read from.
  ///
  /// ### Returns
  /// An iterable of matching entities. The default returns an empty iterable.
  ///
  /// ### Example
  /// ```dart
  /// final some = await executor.findAllById<User, String>(
  ///   ['user-1', 'user-2'],
  ///   users,
  /// );
  /// ```
  ///
  /// ### Notes
  /// Implementations typically issue one `IN` lookup for the whole set rather
  /// than one per id, omit ids that do not exist, and return storage order.
  /// {@endtemplate}
  Future<Iterable<T>> findAllById<T, ID>(Iterable<ID> ids, Repository<T, ID> repository) async => const [];

  /// {@template jetleaf_repository_executor_get_count}
  /// Returns the total number of entities in [repository].
  ///
  /// ### Returns
  /// The row count. The default returns `0`, which is indistinguishable from
  /// an empty repository.
  ///
  /// ### Example
  /// ```dart
  /// final total = await executor.getCount<User, String>(users);
  /// ```
  ///
  /// ### Notes
  /// It counts the whole repository, not a predicate. Use a derived `countBy…`
  /// method for filtered counts.
  /// {@endtemplate}
  Future<int> getCount<T, ID>(Repository<T, ID> repository) async => 0;

  /// {@template jetleaf_repository_executor_save}
  /// Saves [entity] to [repository].
  ///
  /// ### Parameters
  /// - [entity]: the entity to save.
  /// - [repository]: the repository to write to.
  ///
  /// ### Returns
  /// The saved entity. The default returns [entity] unchanged **without
  /// persisting it**, so a caller cannot use the result to prove a write.
  ///
  /// ### Type parameters
  /// [S] keeps the caller's concrete entity type.
  ///
  /// ### Example
  /// ```dart
  /// final saved = await executor.save<User, String, User>(user, users);
  /// ```
  ///
  /// ### See Also
  /// - [saveAll] for a collection.
  /// - [saveAndFlush] when the write must reach the store immediately.
  /// {@endtemplate}
  Future<S> save<T, ID, S extends T>(S entity, Repository<T, ID> repository) async => entity;

  /// {@template jetleaf_repository_executor_save_all}
  /// Saves multiple [entities] to [repository].
  ///
  /// ### Returns
  /// The saved entities. The default returns an empty iterable and persists
  /// nothing.
  ///
  /// ### Behavior
  /// Implementations should preserve the iteration order of [entities]. Saving
  /// is not necessarily atomic; wrap it in a transaction when the whole set
  /// must succeed or fail together.
  /// {@endtemplate}
  Future<Iterable<S>> saveAll<T, ID, S extends T>(Iterable<S> entities, Repository<T, ID> repository) async => const [];

  /// {@template jetleaf_repository_executor_flush}
  /// Flushes pending changes for [repository].
  ///
  /// Call this when buffered writes must reach the store before the next read
  /// or before the surrounding transaction ends. The default does nothing.
  ///
  /// ### See Also
  /// - [saveAndFlush] and [saveAllAndFlush], which call it after saving.
  ///
  /// ### Notes
  /// The default does nothing, so it is safe to call unconditionally. An
  /// implementation that buffers writes should send them here.
  /// {@endtemplate}
  Future<void> flush<T, ID>(Repository<T, ID> repository) async {}

  /// {@template jetleaf_repository_executor_save_and_flush}
  /// Saves [entity] and flushes immediately.
  ///
  /// ### Returns
  /// The saved instance, as returned by [save].
  ///
  /// ### Behavior
  /// The default implementation calls [save] and then [flush], returning the
  /// saved instance. Override it when the store can make the pair atomic.
  ///
  /// ### Example
  /// ```dart
  /// final saved = await executor.saveAndFlush<User, String, User>(user, users);
  /// ```
  /// {@endtemplate}
  Future<S> saveAndFlush<T, ID, S extends T>(S entity, Repository<T, ID> repository) async {
    final saved = await save<T, ID, S>(entity, repository);
    await flush<T, ID>(repository);
    return saved;
  }

  /// {@template jetleaf_repository_executor_save_all_and_flush}
  /// Saves [entities] and flushes immediately.
  ///
  /// ### Returns
  /// The saved entities as a [List], in iteration order.
  ///
  /// ### Behavior
  /// The default implementation calls [saveAll], flushes and returns the
  /// results as a [List]. Override it when the store can make the pair atomic.
  ///
  /// ### Example
  /// ```dart
  /// final saved = await executor.saveAllAndFlush<User, String, User>(
  ///   [ada, grace],
  ///   users,
  /// );
  /// ```
  /// {@endtemplate}
  Future<List<S>> saveAllAndFlush<T, ID, S extends T>(Iterable<S> entities, Repository<T, ID> repository) async {
    final saved = List<S>.from(await saveAll<T, ID, S>(entities, repository));
    await flush<T, ID>(repository);
    return saved;
  }

  /// {@template jetleaf_repository_executor_delete_by_id}
  /// Deletes the entity with [id].
  ///
  /// The default does nothing. Implementations should treat an unknown id as a
  /// no-op rather than an error.
  ///
  /// ### See Also
  /// - [deleteEntity] when you already hold the entity.
  /// - [deleteAllById] for several ids in one statement.
  ///
  /// ### Notes
  /// The default executor loads the entity first, so a versioned entity is
  /// checked for optimistic locking and an unknown id is a no-op.
  /// {@endtemplate}
  Future<void> deleteById<T, ID>(ID id, Repository<T, ID> repository) async {}

  /// {@template jetleaf_repository_executor_delete_entity}
  /// Deletes [entity].
  ///
  /// The default does nothing. Implementations typically require the entity's
  /// identifier and may check an optimistic-lock version.
  ///
  /// ### See Also
  /// - [deleteById] when you only have the identifier.
  /// - [deleteAllEntities] for a collection.
  ///
  /// ### Notes
  /// The default executor requires the entity's identifier and, for a
  /// versioned entity, checks the version.
  /// {@endtemplate}
  Future<void> deleteEntity<T, ID>(T entity, Repository<T, ID> repository) async {}

  /// {@template jetleaf_repository_executor_delete_all_by_id}
  /// Deletes every entity whose id is in [ids].
  ///
  /// The default does nothing. Implementations usually issue one statement for
  /// the whole set.
  ///
  /// ### See Also
  /// - [deleteAllEntities] for entity instances.
  /// - [deleteAllInBatch] for a single-statement delete by entity.
  ///
  /// ### Notes
  /// It removes rows by identifier without loading them, so optimistic locking
  /// does not apply. An empty set is a no-op.
  /// {@endtemplate}
  Future<void> deleteAllById<T, ID>(Iterable<ID> ids, Repository<T, ID> repository) async {}

  /// {@template jetleaf_repository_executor_delete_all_entities}
  /// Deletes each entity in [entities].
  ///
  /// The default does nothing. Implementations usually delete them one at a
  /// time; [deleteAllInBatch] is the single-statement variant.
  ///
  /// ### See Also
  /// - [deleteAllInBatch] for a batch delete by identifier.
  /// - [deleteAll] for every entity.
  ///
  /// ### Notes
  /// It deletes one entity at a time, so a failure can leave a partial result.
  /// {@endtemplate}
  Future<void> deleteAllEntities<T, ID>(Iterable<T> entities, Repository<T, ID> repository) async {}

  /// {@template jetleaf_repository_executor_delete_all_in_batch}
  /// Deletes [entities] in a single batch statement.
  ///
  /// The default does nothing. Implementations remove rows by identifier, so
  /// entities without an identifier are typically skipped.
  ///
  /// ### See Also
  /// - [deleteAllEntities] for the entity-by-entity variant.
  /// - [deleteAllById] when you only have identifiers.
  ///
  /// ### Notes
  /// The default executor issues one `DELETE ... WHERE id IN (...)` (or the
  /// document equivalent) and skips entities without an identifier.
  /// {@endtemplate}
  Future<void> deleteAllInBatch<T, ID>(Iterable<T> entities, Repository<T, ID> repository) async {}

  /// {@template jetleaf_repository_executor_delete_all}
  /// Deletes all entities managed by [repository].
  ///
  /// The default does nothing. Implementations should treat this as removing
  /// every row or document, not as deleting a supplied collection.
  ///
  /// **Warning:** this is destructive and cannot be undone.
  ///
  /// ### See Also
  /// - [deleteAllEntities] to delete a known collection.
  /// - [deleteAllById] or [deleteAllInBatch] to delete by identifier.
  ///
  /// ### Notes
  /// The default executor calls the repository's `deleteAllRecords`, which removes every row or document. It is destructive.
  /// {@endtemplate}
  Future<void> deleteAll<T, ID>(Repository<T, ID> repository) async {}

  /// {@template jetleaf_repository_executor_find_all_sorted}
  /// Returns all entities sorted according to [sort].
  ///
  /// ### Parameters
  /// - [sort]: the ordering to apply.
  /// - [repository]: the repository to read from.
  ///
  /// ### Returns
  /// Every entity in the requested order. The default returns an empty
  /// iterable.
  ///
  /// ### Example
  /// ```dart
  /// final byName = await executor.findAllSorted<User, String>(
  ///   Sort.by([SortOrder.asc('name')]),
  ///   users,
  /// );
  /// ```
  ///
  /// ### Notes
  /// A [Sort] is an ordered list of [SortOrder]s; the first is primary. The
  /// result is unbounded - pair it with a limit or use [findPage].
  /// {@endtemplate}
  Future<Iterable<T>> findAllSorted<T, ID>(Sort sort, Repository<T, ID> repository) async => const [];

  /// {@template jetleaf_repository_executor_find_page}
  /// Returns a page of entities according to [pageable].
  ///
  /// ### Parameters
  /// - [pageable]: the zero-based page number, page size and sort.
  /// - [repository]: the repository to read from.
  ///
  /// ### Returns
  /// A page with the requested content and totals. The default returns
  /// [Page.empty].
  ///
  /// ### Example
  /// ```dart
  /// final page = await executor.findPage<User, String>(
  ///   PageRequest.of(0, 20, Sort.by([SortOrder.asc('email')])),
  ///   users,
  /// );
  /// ```
  ///
  /// ### Notes
  /// A [Pageable] carries the zero-based page number, page size and sort. The
  /// default executor runs both the content and count queries so the [Page]
  /// reports totals.
  /// {@endtemplate}
  Future<Page<T>> findPage<T, ID>(Pageable pageable, Repository<T, ID> repository) async => Page.empty();

  // =========================================================================
  // Reactive (streaming) reads
  // =========================================================================

  /// {@template jetleaf_repository_executor_default_stream_batch_size}
  /// The default number of entities one streamed page holds.
  ///
  /// [streamAll], [streamAllById] and [streamAllSorted] use it when their
  /// `batchSize` argument is omitted. It bounds how much one read materializes,
  /// so a stream over a large table never loads the whole table into memory.
  /// {@endtemplate}
  static const int DEFAULT_STREAM_BATCH_SIZE = 256;

  /// {@template jetleaf_repository_executor_stream_all}
  /// Streams every entity of [repository] lazily, one page at a time.
  ///
  /// It backs the reactive `findAll` operation. Rather than materializing the
  /// whole table, it calls [findPage] repeatedly with a growing [PageRequest]
  /// and yields each page's content before reading the next one.
  ///
  /// ### Parameters
  /// - [repository]: the repository to read from.
  /// - [batchSize]: the number of entities per page; must be greater than
  ///   zero.
  ///
  /// ### Returns
  /// A single-subscription stream of entities in storage order. It is empty
  /// when the repository is empty.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [batchSize] is not positive. It is raised
  /// on first listen, before any statement runs.
  ///
  /// ### Behavior
  /// Reading is lazy: the first page is fetched on listen, and each further
  /// page only after the previous one has been consumed and more entities may
  /// exist. Cancelling the subscription stops further reads. An error from
  /// [findPage] is forwarded to the stream, which then ends.
  ///
  /// ### Notes
  /// Termination uses the page metadata: the stream stops on a short page or
  /// when the consumed count reaches [Page.getTotalElements]. A store that
  /// keeps returning full pages past the end can therefore read one page too
  /// many, but it does not loop once the total is known.
  ///
  /// ### See Also
  /// - [streamAllSorted] for an ordered variant.
  /// - [streamAllById] for a bounded set of identifiers.
  /// {@endtemplate}
  Stream<T> streamAll<T, ID>(
    Repository<T, ID> repository, {
    int batchSize = DEFAULT_STREAM_BATCH_SIZE,
  }) => _streamPages(repository, Sort.UNSORTED, batchSize);

  /// {@template jetleaf_repository_executor_stream_all_by_id}
  /// Streams the entities matching [ids], one chunk of identifiers at a time.
  ///
  /// It backs the reactive `findAllById` operation. The identifiers are read
  /// lazily from [ids] and grouped into chunks of [batchSize]; each chunk runs
  /// through [findAllById], and the matching entities are yielded as they
  /// arrive.
  ///
  /// ### Parameters
  /// - [ids]: the identifiers to load. It may be lazy and may repeat values.
  /// - [repository]: the repository to read from.
  /// - [batchSize]: identifiers per lookup; must be greater than zero.
  ///
  /// ### Returns
  /// A stream of matching entities, in storage order per chunk. Missing
  /// identifiers are omitted, and an empty [ids] emits nothing.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [batchSize] is not positive.
  ///
  /// ### Behavior
  /// Chunking keeps each lookup below the driver's bound-parameter limit. A
  /// duplicated identifier is looked up once per occurrence, but the store
  /// returns each stored entity once, as [findAllById] describes.
  ///
  /// ### See Also
  /// - [streamAll] for the unbounded variant.
  /// {@endtemplate}
  Stream<T> streamAllById<T, ID>(
    Iterable<ID> ids,
    Repository<T, ID> repository, {
    int batchSize = DEFAULT_STREAM_BATCH_SIZE,
  }) async* {
    if (batchSize <= 0) {
      throw IllegalArgumentException('batchSize must be greater than zero, got $batchSize');
    }

    final chunk = <ID>[];
    for (final id in ids) {
      chunk.add(id);
      if (chunk.length < batchSize) {
        continue;
      }

      final entities = await findAllById<T, ID>(List<ID>.unmodifiable(chunk), repository);
      chunk.clear();
      for (final entity in entities) {
        yield entity;
      }
    }

    if (chunk.isNotEmpty) {
      final entities = await findAllById<T, ID>(chunk, repository);
      for (final entity in entities) {
        yield entity;
      }
    }
  }

  /// {@template jetleaf_repository_executor_stream_all_sorted}
  /// Streams every entity of [repository] in [sort] order, one page at a time.
  ///
  /// It backs the reactive sorted `findAll` operation. The sort is carried by
  /// every [PageRequest], so the store applies the ordering to each page
  /// instead of the caller sorting a materialized result.
  ///
  /// ### Parameters
  /// - [sort]: the ordering to apply; [Sort.UNSORTED] leaves it to the store.
  /// - [repository]: the repository to read from.
  /// - [batchSize]: the number of entities per page; must be greater than
  ///   zero.
  ///
  /// ### Returns
  /// A single-subscription stream of entities in [sort] order.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [batchSize] is not positive.
  ///
  /// ### Behavior
  /// Laziness, cancellation and termination match [streamAll].
  ///
  /// ### See Also
  /// - [streamAll] for the unordered variant.
  /// {@endtemplate}
  Stream<T> streamAllSorted<T, ID>(
    Sort sort,
    Repository<T, ID> repository, {
    int batchSize = DEFAULT_STREAM_BATCH_SIZE,
  }) => _streamPages(repository, sort, batchSize);

  /// {@template jetleaf_repository_executor_stream_pages}
  /// The shared paged reader behind [streamAll] and [streamAllSorted].
  ///
  /// It validates [batchSize], then walks [repository] page by page with
  /// [sort], yielding every entity of each page. It stops when a page is empty
  /// or shorter than [batchSize], or when the number of entities consumed
  /// reaches the reported page total.
  ///
  /// ### Parameters
  /// - [repository]: the repository to read from.
  /// - [sort]: the ordering applied to every page.
  /// - [batchSize]: entities per page; must be positive.
  ///
  /// ### Returns
  /// The entities in page order.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [batchSize] is not positive.
  /// {@endtemplate}
  Stream<T> _streamPages<T, ID>(
    Repository<T, ID> repository,
    Sort sort,
    int batchSize,
  ) async* {
    if (batchSize <= 0) {
      throw IllegalArgumentException('batchSize must be greater than zero, got $batchSize');
    }

    var pageNumber = 0;
    while (true) {
      final page = await findPage<T, ID>(PageRequest(pageNumber, batchSize, sort), repository);
      final content = page.getContent();
      if (content.isEmpty) {
        return;
      }

      for (final entity in content) {
        yield entity;
      }

      final total = page.getTotalElements();
      final consumed = pageNumber * batchSize + content.length;
      if (content.length < batchSize || (total > 0 && consumed >= total)) {
        return;
      }

      pageNumber++;
    }
  }
}