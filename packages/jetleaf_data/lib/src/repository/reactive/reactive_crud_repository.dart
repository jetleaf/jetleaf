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

import '../../../repository.dart';
import 'default_reactive_repository_executor.dart';
import 'reactive_repository_executor.dart';

/// {@template jetleaf_reactive_crud_repository}
/// The reactive CRUD repository contract: asynchronous single results and
/// streaming multi results for entities of type [T] identified by [ID].
///
/// It is the non-blocking counterpart of [CrudRepository]. Single-entity
/// operations return a [Future]; operations over several entities return a
/// [Stream] that is consumed lazily and can be cancelled. Declare an
/// application repository by extending it:
///
/// ```dart
/// @Repository()
/// abstract class UserRepository extends ReactiveCrudRepository<User, String> {}
///
/// final user = await userRepository.findById('user-1');
/// await for (final active in userRepository.findAll()) {
///   print(active.email);
/// }
/// ```
///
/// ### Delegation
/// Every operation is forwarded to the [ReactiveRepositoryExecutor] returned
/// by [getReactiveExecutor]. That executor adapts the ordinary
/// [RepositoryExecutor] attached to the repository: single results are
/// forwarded as futures, and multi results are streamed in pages rather than
/// materialized. When no executor is attached, reads return neutral values
/// (`null`, `false`, `0`, an empty stream) and writes do nothing, except
/// [save], which returns its input.
///
/// ### Stream contract
/// - A stream is single-subscription and cold: it starts reading on listen.
/// - Entities are emitted as each page arrives.
/// - Cancelling the subscription stops further reads.
/// - A store error is emitted as a stream error and ends the stream.
///
/// ### Type parameters
/// | Parameter | Meaning |
/// | --- | --- |
/// | `T` | The entity type the repository manages. |
/// | `ID` | The type of the entity's identifier. |
///
/// ### See Also
/// - [ReactivePagingAndSortingRepository] for sorted and paged reads.
/// - [ReactiveRepositoryExecutor] for the execution contract.
/// - [CrudRepository] for the blocking variant.
/// {@endtemplate}
@Generic(ReactiveCrudRepository)
abstract class ReactiveCrudRepository<T, ID> extends Repository<T, ID> {
  /// {@template jetleaf_reactive_crud_repository_class}
  /// The reflective [Class] handle representing the `ReactiveCrudRepository`
  /// interface.
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [ReactiveCrudRepository]
  /// {@endtemplate}
  static final Class<ReactiveCrudRepository> CLASS = Class<ReactiveCrudRepository>(null, PackageNames.DATA);

  /// {@template jetleaf_reactive_crud_repository_get_reactive_executor}
  /// Returns the [ReactiveRepositoryExecutor] that performs the operations, or
  /// `null` when the repository has no executor.
  ///
  /// The ordinary [RepositoryExecutor] attached through [setExecutor] is
  /// reused when it already implements [ReactiveRepositoryExecutor].
  /// Otherwise it is wrapped in a [DefaultReactiveRepositoryExecutor], which
  /// reads streams in pages. A concrete repository may override this to supply
  /// a purpose-built executor.
  ///
  /// ### Returns
  /// The executor, or `null` when none is attached.
  /// {@endtemplate}
  ReactiveRepositoryExecutor? getReactiveExecutor() {
    final executor = getExecutor();
    if (executor == null) {
      return null;
    }

    if (executor is ReactiveRepositoryExecutor) {
      return executor as ReactiveRepositoryExecutor;
    }

    return DefaultReactiveRepositoryExecutor(executor);
  }

  /// {@template jetleaf_reactive_crud_repository_find_by_id}
  /// Finds an entity by its [id].
  ///
  /// ### Parameters
  /// - [id]: the identifier, in the repository's id type.
  ///
  /// ### Returns
  /// A future completing with the matching entity, or `null` when no entity
  /// has that identifier. It is also `null` when no executor is attached.
  ///
  /// ### Example
  /// ```dart
  /// final user = await users.findById('user-1');
  /// ```
  /// {@endtemplate}
  Future<T?> findById(ID id) async => getReactiveExecutor()?.findById(id, this);

  /// {@template jetleaf_reactive_crud_repository_exists_by_id}
  /// Checks whether an entity with [id] exists.
  ///
  /// ### Returns
  /// A future completing with `true` when a matching entity exists. It is
  /// `false` when no executor is attached, so `false` does not prove absence.
  ///
  /// ### Example
  /// ```dart
  /// if (await users.existsById('user-1')) {
  ///   // present
  /// }
  /// ```
  /// {@endtemplate}
  Future<bool> existsById(ID id) async => await getReactiveExecutor()?.existsById(id, this) ?? false;

  /// {@template jetleaf_reactive_crud_repository_count}
  /// Counts every entity in the repository.
  ///
  /// ### Returns
  /// A future completing with the row or document count. It is `0` for an
  /// empty repository and also when no executor is attached.
  ///
  /// ### Behavior
  /// It counts the whole repository, not a predicate. Use a derived
  /// `countBy…` query for a filtered count.
  ///
  /// ### Example
  /// ```dart
  /// final total = await users.count();
  /// ```
  /// {@endtemplate}
  Future<int> count() async => await getReactiveExecutor()?.getCount(this) ?? 0;

  /// {@template jetleaf_reactive_crud_repository_find_all}
  /// Streams every entity in the repository.
  ///
  /// ### Returns
  /// A lazy stream in storage order, empty when the repository is empty or
  /// when no executor is attached.
  ///
  /// ### Behavior
  /// The stream is backed by incremental reads: the executor uses a cursor when
  /// the client supports one and paged reads otherwise, so it never
  /// materializes the whole table. Cancelling the subscription stops reading.
  ///
  /// ### Example
  /// ```dart
  /// await for (final user in users.findAll()) {
  ///   print(user.email);
  /// }
  /// ```
  ///
  /// ### See Also
  /// - [ReactivePagingAndSortingRepository.findAll], which accepts a [Sort].
  /// {@endtemplate}
  Stream<T> findAll() => getReactiveExecutor()?.findAll(this) ?? Stream<T>.empty();

  /// {@template jetleaf_reactive_crud_repository_find_all_by_id}
  /// Streams every entity whose identifier is in [ids].
  ///
  /// ### Parameters
  /// - [ids]: the identifiers to load. It may be lazy; identifiers are looked
  ///   up in chunks.
  ///
  /// ### Returns
  /// A lazy stream of matching entities. Missing identifiers are omitted, and
  /// the order follows the store, not [ids]. It is empty when no executor is
  /// attached.
  ///
  /// ### Example
  /// ```dart
  /// await for (final user in users.findAllById(['user-1', 'user-2'])) {
  ///   print(user.email);
  /// }
  /// ```
  /// {@endtemplate}
  Stream<T> findAllById(Iterable<ID> ids) => getReactiveExecutor()?.findAllById(ids, this) ?? Stream<T>.empty();

  /// {@template jetleaf_reactive_crud_repository_save}
  /// Saves [entity] and returns the saved instance.
  ///
  /// ### Parameters
  /// - [entity]: the entity to persist. A `null` identifier inserts; a set one
  ///   updates by identifier.
  ///
  /// ### Returns
  /// A future completing with the saved entity, which may carry generated
  /// fields such as an assigned id or an incremented version. Without an
  /// executor the entity is returned unchanged and nothing is persisted.
  ///
  /// ### Throws
  /// A `DataAccessException` subtype when the write fails, for example
  /// `OptimisticLockException` for a stale versioned update.
  ///
  /// ### Example
  /// ```dart
  /// final saved = await users.save(user);
  /// print(saved.id);
  /// ```
  /// {@endtemplate}
  Future<S> save<S extends T>(S entity) async => await getReactiveExecutor()?.save<T, ID, S>(entity, this) ?? entity;

  /// {@template jetleaf_reactive_crud_repository_save_all}
  /// Saves [entities] and streams each saved instance.
  ///
  /// ### Parameters
  /// - [entities]: the entities to persist, consumed lazily.
  ///
  /// ### Returns
  /// A lazy stream of saved entities in iteration order. It is empty when no
  /// executor is attached.
  ///
  /// ### Behavior
  /// Each entity is saved when the stream reaches it. Cancelling early leaves
  /// the remaining entities unsaved, and a failure can leave earlier ones
  /// saved: wrap the call in a transaction when the set must be all-or-nothing.
  ///
  /// ### Example
  /// ```dart
  /// await for (final saved in users.saveAll([ada, grace])) {
  ///   print(saved.id);
  /// }
  /// ```
  /// {@endtemplate}
  Stream<S> saveAll<S extends T>(Iterable<S> entities) =>
      getReactiveExecutor()?.saveAll(entities, this) ?? Stream<S>.empty();

  /// {@template jetleaf_reactive_crud_repository_delete}
  /// Deletes [entity].
  ///
  /// ### Parameters
  /// - [entity]: the entity to remove. It must carry its identifier.
  ///
  /// ### Throws
  /// A `DataAccessException` subtype when the delete fails, for example
  /// `EntityMappingException` for a missing identifier or
  /// `OptimisticLockException` for a stale version.
  ///
  /// ### Behavior
  /// Without an executor nothing happens.
  /// {@endtemplate}
  Future<void> delete(T entity) async => await getReactiveExecutor()?.deleteEntity(entity, this);

  /// {@template jetleaf_reactive_crud_repository_delete_by_id}
  /// Deletes the entity with [id].
  ///
  /// ### Behavior
  /// An unknown identifier is a no-op. Without an executor nothing happens.
  ///
  /// ### See Also
  /// - [deleteAllById] to remove several identifiers without loading them.
  /// {@endtemplate}
  Future<void> deleteById(ID id) async => await getReactiveExecutor()?.deleteById(id, this);

  /// {@template jetleaf_reactive_crud_repository_delete_all_by_id}
  /// Deletes every entity whose identifier is in [ids].
  ///
  /// ### Behavior
  /// Removes rows by identifier without loading them, so optimistic locking
  /// does not apply. An empty set is a no-op. Without an executor nothing
  /// happens.
  /// {@endtemplate}
  Future<void> deleteAllById(Iterable<ID> ids) async => await getReactiveExecutor()?.deleteAllById(ids, this);

  /// {@template jetleaf_reactive_crud_repository_delete_all}
  /// Deletes [entities], or every entity when [entities] is omitted.
  ///
  /// ### Parameters
  /// - [entities]: optional. With it, each entity is deleted individually and
  ///   a failure can leave a partial result.
  ///
  /// ### Behavior
  /// Without [entities], **every** row or document in the repository is
  /// removed. That form is destructive and cannot be undone.
  ///
  /// ### Example
  /// ```dart
  /// await users.deleteAll([ada, grace]); // only these two
  /// await users.deleteAll();             // everything
  /// ```
  ///
  /// {@endtemplate}
  Future<void> deleteAll([Iterable<T>? entities]) async {
    if (entities != null) {
      await getReactiveExecutor()?.deleteAllEntities(entities, this);
      return;
    }

    await getReactiveExecutor()?.deleteAll(this);
  }
}
