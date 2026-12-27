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
import '../../paging/pageable.dart';
import '../../paging/sort.dart';
import '../../../repository.dart';

/// {@template jetleaf_reactive_repository_executor}
/// The strategy contract that performs reactive repository operations.
///
/// It is the asynchronous counterpart of [RepositoryExecutor]: single results
/// are [Future]s, while multi results are [Stream]s that can be consumed
/// incrementally and cancelled. A reactive repository delegates to one of
/// these; [DefaultReactiveRepositoryExecutor] adapts an ordinary
/// [RepositoryExecutor] and reads streams in pages.
///
/// This abstract class supplies no-op defaults for every operation, so a
/// subclass overrides only what its store supports:
///
/// | Method family | Default result |
/// | --- | --- |
/// | Single reads ([findById]) | `null` |
/// | [existsById] | `false` |
/// | [getCount] | `0` |
/// | Multi reads ([findAll], [findAllById], [findAllSorted]) | An empty stream |
/// | [save] | The entity, unchanged |
/// | [saveAll] | An empty stream |
/// | Every delete | Nothing |
/// | [findPage] | [Page.empty] |
///
/// ### Implementation contract
/// - Every method receives the [Repository] it acts on. Do not cache one
///   repository inside the executor; one executor serves many.
/// - Streams are single-subscription and lazy. Emit each entity as soon as it
///   is available instead of materializing the whole result first.
/// - Cancelling a stream subscription must stop further reads.
/// - Absent data is not an error: emit nothing, return `null`, `false` or `0`
///   instead of throwing.
/// - Report failures as a `DataAccessException` subtype, forwarded through the
///   returned [Future] or as a stream error.
///
/// ### Type parameters
/// `T` is the entity type, `ID` the identifier type, and `S` a subtype of `T`
/// preserved by the save methods.
///
/// ### See Also
/// - [DefaultReactiveRepositoryExecutor], the adapter over a
///   [RepositoryExecutor].
/// - [ReactiveCrudRepository], which consumes this contract.
/// {@endtemplate}
abstract class ReactiveRepositoryExecutor {
  /// {@template jetleaf_reactive_repository_executor_constructor}
  /// Creates a stateless executor.
  ///
  /// Implementations that hold no mutable state should stay
  /// `const`-constructible so they can be registered as pods cheaply.
  ///
  /// {@macro jetleaf_reactive_repository_executor}
  /// {@endtemplate}
  const ReactiveRepositoryExecutor();

  /// {@template jetleaf_reactive_repository_executor_class}
  /// Holds the [Class] metadata for the [ReactiveRepositoryExecutor] type.
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<ReactiveRepositoryExecutor> CLASS = Class<ReactiveRepositoryExecutor>(null, PackageNames.DATA);

  /// {@template jetleaf_reactive_repository_executor_get_delegate}
  /// Returns the ordinary executor this reactive executor reads and writes
  /// through, or `null` when it has none.
  ///
  /// A reactive repository still needs the classic executor for connection,
  /// dialect and transaction resolution. Exposing it lets the repository
  /// attach it to [Repository.executor] so both the reactive and the classic
  /// entry points share one execution path.
  /// {@endtemplate}
  RepositoryExecutor? getDelegate() => null;

  /// {@template jetleaf_reactive_repository_executor_find_by_id}
  /// Finds one entity by [id].
  ///
  /// ### Parameters
  /// - [id]: the identifier, in the repository's id type.
  /// - [repository]: the repository to read from.
  ///
  /// ### Returns
  /// The matching entity, or `null` when none exists. The default returns
  /// `null`.
  /// {@endtemplate}
  Future<T?> findById<T, ID>(ID id, Repository<T, ID> repository) async => null;

  /// {@template jetleaf_reactive_repository_executor_exists_by_id}
  /// Checks whether an entity with [id] exists.
  ///
  /// ### Returns
  /// `true` when a matching entity exists. The default returns `false`.
  /// {@endtemplate}
  Future<bool> existsById<T, ID>(ID id, Repository<T, ID> repository) async => false;

  /// {@template jetleaf_reactive_repository_executor_get_count}
  /// Returns the total number of entities in [repository].
  ///
  /// ### Returns
  /// The row or document count. The default returns `0`, which is
  /// indistinguishable from an empty repository.
  /// {@endtemplate}
  Future<int> getCount<T, ID>(Repository<T, ID> repository) async => 0;

  /// {@template jetleaf_reactive_repository_executor_find_all}
  /// Streams every entity of [repository].
  ///
  /// ### Returns
  /// A lazy stream in storage order, empty when the repository is empty. The
  /// default returns an empty stream.
  ///
  /// ### Behavior
  /// Implementations should read incrementally - through a cursor when the
  /// client supports one, otherwise in pages - and yield entities as they
  /// arrive, so a consumer can cancel early without loading the whole result.
  /// {@endtemplate}
  Stream<T> findAll<T, ID>(Repository<T, ID> repository) => Stream<T>.empty();

  /// {@template jetleaf_reactive_repository_executor_find_all_by_id}
  /// Streams the entities matching [ids].
  ///
  /// ### Parameters
  /// - [ids]: the identifiers to load; missing ids are omitted.
  /// - [repository]: the repository to read from.
  ///
  /// ### Returns
  /// A lazy stream of matching entities. The default returns an empty stream.
  ///
  /// ### Behavior
  /// Implementations typically look the identifiers up in chunks to stay
  /// below the driver's bound-parameter limit.
  /// {@endtemplate}
  Stream<T> findAllById<T, ID>(Iterable<ID> ids, Repository<T, ID> repository) => Stream<T>.empty();

  /// {@template jetleaf_reactive_repository_executor_find_all_sorted}
  /// Streams every entity of [repository] in [sort] order.
  ///
  /// ### Returns
  /// A lazy stream in the requested order. The default returns an empty
  /// stream.
  /// {@endtemplate}
  Stream<T> findAllSorted<T, ID>(Sort sort, Repository<T, ID> repository) => Stream<T>.empty();

  /// {@template jetleaf_reactive_repository_executor_save}
  /// Saves [entity] to [repository].
  ///
  /// ### Returns
  /// The saved entity. The default returns [entity] unchanged **without
  /// persisting it**, so the result does not prove a write happened.
  ///
  /// ### Type parameters
  /// [S] keeps the caller's concrete entity type.
  /// {@endtemplate}
  Future<S> save<T, ID, S extends T>(S entity, Repository<T, ID> repository) async => entity;

  /// {@template jetleaf_reactive_repository_executor_save_all}
  /// Saves [entities] and streams the saved instances.
  ///
  /// ### Returns
  /// A lazy stream of saved entities in iteration order. The default returns
  /// an empty stream and persists nothing.
  ///
  /// ### Behavior
  /// Saving is not necessarily atomic; wrap it in a transaction when the whole
  /// set must succeed or fail together. A stream consumer may cancel after
  /// the entities it needs, leaving the rest unsaved.
  /// {@endtemplate}
  Stream<S> saveAll<T, ID, S extends T>(Iterable<S> entities, Repository<T, ID> repository) => Stream<S>.empty();

  /// {@template jetleaf_reactive_repository_executor_delete_by_id}
  /// Deletes the entity with [id].
  ///
  /// The default does nothing. An unknown id is a no-op rather than an error.
  /// {@endtemplate}
  Future<void> deleteById<T, ID>(ID id, Repository<T, ID> repository) async {}

  /// {@template jetleaf_reactive_repository_executor_delete_entity}
  /// Deletes [entity].
  ///
  /// The default does nothing. Implementations typically require the entity's
  /// identifier and may check an optimistic-lock version.
  /// {@endtemplate}
  Future<void> deleteEntity<T, ID>(T entity, Repository<T, ID> repository) async {}

  /// {@template jetleaf_reactive_repository_executor_delete_all_by_id}
  /// Deletes every entity whose id is in [ids].
  ///
  /// The default does nothing. An empty set is a no-op, and no entities are
  /// loaded, so optimistic locking does not apply.
  /// {@endtemplate}
  Future<void> deleteAllById<T, ID>(Iterable<ID> ids, Repository<T, ID> repository) async {}

  /// {@template jetleaf_reactive_repository_executor_delete_all_entities}
  /// Deletes each entity in [entities].
  ///
  /// The default does nothing. A failure can leave a partial result because
  /// entities are removed one at a time.
  /// {@endtemplate}
  Future<void> deleteAllEntities<T, ID>(Iterable<T> entities, Repository<T, ID> repository) async {}

  /// {@template jetleaf_reactive_repository_executor_delete_all}
  /// Deletes every entity managed by [repository].
  ///
  /// **Warning:** this is destructive and cannot be undone.
  ///
  /// The default does nothing.
  /// {@endtemplate}
  Future<void> deleteAll<T, ID>(Repository<T, ID> repository) async {}

  /// {@template jetleaf_reactive_repository_executor_find_page}
  /// Returns one page of entities according to [pageable].
  ///
  /// ### Returns
  /// A page with the requested content and totals. The default returns
  /// [Page.empty].
  /// {@endtemplate}
  Future<Page<T>> findPage<T, ID>(Pageable pageable, Repository<T, ID> repository) async => Page.empty();
}
