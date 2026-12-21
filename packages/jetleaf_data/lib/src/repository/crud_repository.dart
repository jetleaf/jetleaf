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

import 'package:jetleaf_core/lang.dart';

import '../../repository.dart';

/// {@template jetleaf_crud_repository}
/// The base CRUD repository contract: create, read, update and delete
/// operations for entities of type [T] identified by [ID].
///
/// [CrudRepository] extends [Repository] and declares nothing but ordinary
/// persistence methods. Multi-entity reads return an [Iterable]; extend
/// [ListCrudRepository] when you want [List]s. Extend this class to declare an
/// application repository:
///
/// ```dart
/// @Repository()
/// abstract class UserRepository extends CrudRepository<User, String> {}
///
/// final user = await userRepository.findById('user-1');
/// ```
///
/// You can also write a concrete repository and call the query entry points
/// yourself:
///
/// ```dart
/// @Repository()
/// class UserRepository extends CrudRepository<User, String> {
///   Future<User?> findByEmail(String email) async => query();
/// }
/// ```
///
/// ### Type parameters
/// | Parameter | Meaning |
/// | --- | --- |
/// | `T` | The entity type the repository manages. |
/// | `ID` | The type of the entity's identifier. |
///
/// ### Delegation
/// Every operation is forwarded to the [RepositoryExecutor] returned by
/// [getExecutor]. When no executor is attached, reads return neutral values
/// (`null`, `false`, `0`, an empty iterable) and writes do nothing, except
/// [save] and [saveAll], which return their input.
///
/// ### Related contracts
/// - [Repository] for the query entry points (`query()`, `queryList()`).
/// - [ListCrudRepository] for list-returning variants.
/// {@endtemplate}
@Generic(CrudRepository)
abstract class CrudRepository<T, ID> extends Repository<T, ID> {
  /// {@template jetleaf_crud_repository_class}
  /// The reflective [Class] handle representing the `CrudRepository` interface.
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [CrudRepository]
  /// {@endtemplate}
  static final Class<CrudRepository> CLASS = Class<CrudRepository>(null, PackageNames.DATA);

  /// {@template jetleaf_crud_repository_find_by_id}
  /// Finds an entity by its [id].
  ///
  /// ### Parameters
  /// - [id]: the identifier, in the repository's id type. It is converted to
  ///   the id column's Dart type before the lookup.
  ///
  /// ### Returns
  /// The matching entity, or `null` when no row has that identifier. The
  /// result is also `null` when no executor is attached.
  ///
  /// ### Errors
  /// The SQL implementation throws [EntityMappingException] when the entity
  /// has no `@Id` column.
  ///
  /// ### Example
  /// ```dart
  /// final user = await users.findById('user-1');
  /// if (user == null) {
  ///   // no such user
  /// }
  /// ```
  /// {@endtemplate}
  Future<T?> findById(ID id) async => getExecutor()?.findById(id, this);

  /// {@template jetleaf_crud_repository_find_by_property}
  /// Finds a single entity by a given [property].
  ///
  /// ### Parameters
  /// - [property]: a Dart property name, not a column name.
  /// - [ignoreCase]: whether text comparison ignores case.
  /// - [value]: the value to match. When omitted (`null`), the query matches
  ///   the first entity whose property is **not null**; it does not search for
  ///   `null`.
  ///
  /// ### Returns
  /// The first matching entity, or `null`. An unknown property returns `null`
  /// rather than throwing, and the result is `null` without an executor.
  ///
  /// ### Behavior
  /// The query is limited to one row. Use a derived query when you need every
  /// match.
  ///
  /// ### Example
  /// ```dart
  /// final ada = await users.findByProperty('email', false, 'ada@example.com');
  /// ```
  /// {@endtemplate}
  Future<T?> findByProperty(String property, [
    bool ignoreCase = false,
    Object? value,
  ]) async => getExecutor()?.findByProperty(property, ignoreCase, this, value);

  /// {@template jetleaf_crud_repository_exists_by_id}
  /// Checks if an entity with the given [id] exists.
  ///
  /// ### Parameters
  /// - [id]: the identifier, converted to the identifier column's Dart type.
  ///
  /// ### Returns
  /// `true` when a matching entity exists, otherwise `false`. The result is
  /// also `false` when no executor is attached, so `false` does not prove the
  /// row is absent.
  ///
  /// ### Behavior
  /// The SQL implementation resolves this as `findById(id) != null`, so it
  /// loads the whole row and runs the row mapper instead of issuing a
  /// `COUNT(*)`. That is fine for a single primary-key probe; for a bulk check,
  /// use a derived `existsBy…` query.
  ///
  /// ### Example
  /// ```dart
  /// if (await users.existsById('user-1')) {
  ///   // the user is present
  /// }
  /// ```
  /// {@endtemplate}
  Future<bool> existsById(ID id) async => await getExecutor()?.existsById(id, this) ?? false;

  /// {@template jetleaf_crud_repository_find_all}
  /// Retrieves every entity in the repository.
  ///
  /// ### Returns
  /// An [Iterable] in storage order. No `ORDER BY` is applied, so do not rely
  /// on insertion order or any other ordering. [ListCrudRepository] overrides
  /// the return type to [List].
  ///
  /// The result is empty when there are no rows, and also when no executor is
  /// attached.
  ///
  /// ### Behavior
  /// The query is unbounded. On a large table, use paging or a derived query
  /// with a limit instead of loading everything.
  ///
  /// ### Example
  /// ```dart
  /// final all = await users.findAll();
  /// ```
  /// {@endtemplate}
  Future<Iterable<T>> findAll() async => await getExecutor()?.findAll(this) ?? const [];

  /// {@template jetleaf_crud_repository_find_all_by_id}
  /// Retrieves every entity whose identifier is in [ids].
  ///
  /// ### Parameters
  /// - [ids]: the identifiers to load.
  ///
  /// ### Returns
  /// An iterable of matching entities, in storage order. It:
  ///
  /// - omits identifiers that do not exist,
  /// - is not in the order of [ids],
  /// - contains each stored entity once, even when [ids] repeats a value.
  ///
  /// ### Behavior
  /// Runs one lookup for the whole set (SQL `WHERE id IN (...)`, a document
  /// `$in` filter). An empty [ids] returns an empty result without running a
  /// statement. A very large set can exceed the driver's bound-parameter limit,
  /// so split it into chunks.
  ///
  /// Returns an empty iterable when no executor is attached.
  /// {@endtemplate}
  Future<Iterable<T>> findAllById(Iterable<ID> ids) async => await getExecutor()?.findAllById(ids, this) ?? const [];

  /// {@template jl_crud_get_count}
  /// Returns the total number of entities in the repository.
  ///
  /// ### Returns
  /// The row or document count. It is `0` for an empty repository, and also
  /// when no executor is attached, so `0` does not prove the repository is
  /// empty.
  ///
  /// ### Behavior
  /// Runs a count query over the whole table or collection. It takes no
  /// predicate; for a filtered count, use a derived `countBy…` method.
  ///
  /// ### Example
  /// ```dart
  /// final total = await users.getCount();
  /// ```
  /// {@endtemplate}
  Future<int> getCount() async => await getExecutor()?.getCount(this) ?? 0;

  /// Alias of [getCount].
  ///
  /// {@macro jl_crud_get_count}
  Future<int> count() async => getCount();

  /// {@template jetleaf_crud_repository_save}
  /// Saves a single [entity] and returns the saved instance.
  ///
  /// ### Parameters
  /// - [entity]: the entity to persist. Its identifier decides the operation:
  ///
  /// | Identifier | Operation |
  /// | --- | --- |
  /// | `null` | Insert. A database-generated id is read back; a `uuid` or `snowflake` id is assigned first. |
  /// | set | Update by id. |
  ///
  /// ### Returns
  /// The saved entity, which may carry generated fields (an assigned id, an
  /// updated version). The generic parameter [S] keeps the caller's concrete
  /// type.
  ///
  /// ### Behavior
  /// Before writing, the auditing annotations are applied: `@CreatedDate`
  /// only when it is null on insert, `@LastModifiedDate` on every save, and
  /// `@CreatedBy`/`@LastModifiedBy` from the registered `AuditorAware`.
  /// `@DataVersion` is incremented on update.
  ///
  /// A manually assigned id is treated as an existing row and updated, even
  /// if it was never inserted.
  ///
  /// ### Errors
  /// A stale versioned update throws [OptimisticLockException].
  ///
  /// ### Example
  /// ```dart
  /// final saved = await users.save(user);
  /// print(saved.id); // assigned by the insert
  /// ```
  ///
  /// Without an executor the entity is returned unchanged and nothing is
  /// persisted, so the return value does not prove a write happened.
  /// {@endtemplate}
  Future<S> save<S extends T>(S entity) async => await getExecutor()?.save<T, ID, S>(entity, this) ?? entity;

  /// {@template jetleaf_crud_repository_save_all}
  /// Saves every entity in [entities], in order.
  ///
  /// ### Parameters
  /// - [entities]: the entities to persist. The same entity appearing twice is
  ///   saved twice; the second save may update the first.
  ///
  /// ### Returns
  /// The saved entities in the same order. An empty input returns an empty
  /// result. [ListCrudRepository] overrides the return type to [List].
  ///
  /// ### Behavior
  /// Each entity goes through [save]. It is **not** one atomic batch: if one
  /// save throws, the earlier ones remain saved. Wrap the call in a
  /// transaction when the whole set must succeed or fail together.
  ///
  /// Without an executor the result is empty even when [entities] is not, and
  /// nothing is persisted.
  /// {@endtemplate}
  Future<Iterable<S>> saveAll<S extends T>(Iterable<S> entities) async => await getExecutor()?.saveAll<T, ID, S>(entities, this) ?? const [];

  /// {@template jetleaf_crud_repository_delete_by_id}
  /// Deletes the entity with the given [id].
  ///
  /// ### Parameters
  /// - [id]: the identifier of the entity to remove.
  ///
  /// ### Behavior
  /// The SQL implementation loads the entity first and then deletes it, so it
  /// costs a select plus a delete, and a versioned entity is protected by its
  /// `@DataVersion`. An id that does not exist is a no-op.
  ///
  /// To remove several ids at once without loading them, use [deleteAllById].
  /// Without an executor nothing happens.
  /// {@endtemplate}
  Future<void> deleteById(ID id) async => await getExecutor()?.deleteById(id, this);

  /// {@template jetleaf_crud_repository_delete}
  /// Deletes the given [entity].
  ///
  /// ### Parameters
  /// - [entity]: the entity to remove. It must carry its identifier.
  ///
  /// ### Errors
  /// Throws [EntityMappingException] when the entity has no identifier. For a
  /// versioned entity the delete includes the version in its predicate, and a
  /// stale `@DataVersion` throws [OptimisticLockException].
  ///
  /// ### Behavior
  /// If the row is already gone and the entity has no version, the call
  /// succeeds silently. Associations are not cascaded: relationship metadata
  /// does not drive persistence, so delete related rows explicitly.
  /// {@endtemplate}
  Future<void> delete(T entity) async => await getExecutor()?.deleteEntity(entity, this);

  /// {@template jetleaf_crud_repository_delete_all_by_id}
  /// Deletes every entity whose identifier is in [ids].
  ///
  /// ### Parameters
  /// - [ids]: the identifiers to remove.
  ///
  /// ### Behavior
  /// Runs one batch statement for the whole set (SQL `DELETE ... WHERE id IN
  /// (...)`, a document delete with `$in`) instead of loading and deleting each
  /// entity. Because nothing is loaded, optimistic locking does not apply.
  ///
  /// Empty [ids] is a no-op, identifiers that do not exist are ignored, and a
  /// very large set should be split into chunks for the driver's
  /// bound-parameter limit.
  /// {@endtemplate}
  Future<void> deleteAllById(Iterable<ID> ids) async => await getExecutor()?.deleteAllById(ids, this);

  /// {@template jetleaf_crud_repository_delete_all_by_entities}
  /// Deletes each entity in [entities], one at a time.
  ///
  /// ### Parameters
  /// - [entities]: the entities to delete. Every one must carry its identifier.
  ///
  /// ### Errors
  /// A versioned entity can throw [OptimisticLockException]. A failure stops
  /// the loop, leaving the earlier entities deleted.
  ///
  /// ### Behavior
  /// For a large collection whose entities have identifiers, prefer
  /// `JetleafRepository.deleteAllInBatch`, which issues a single statement.
  /// {@endtemplate}
  Future<void> deleteAllByEntities(Iterable<T> entities) async => await getExecutor()?.deleteAllEntities(entities, this);

  /// {@template jetleaf_crud_repository_delete_all}
  /// Deletes the given [entities], or every entity when omitted.
  ///
  /// ### Parameters
  /// - [entities]: optional. With it, the call behaves exactly like
  ///   [deleteAllByEntities]: each entity is deleted individually, and a
  ///   failure can leave a partial result.
  ///
  /// ### Behavior
  /// Without [entities], it removes **every row or document** in the
  /// repository: `DELETE FROM <table>`, or a document delete with an empty
  /// filter.
  ///
  /// **Warning:** the no-argument form is destructive and cannot be undone.
  /// Scope it carefully, and use a derived delete query or
  /// [deleteAllByEntities] when you mean "some".
  ///
  /// The call is not wrapped in a transaction; add one if the deletes must be
  /// all-or-nothing.
  /// {@endtemplate}
  Future<void> deleteAll([Iterable<T>? entities]) async {
    if (entities != null) {
      await deleteAllByEntities(entities);
      return;
    }
    await getExecutor()?.deleteAll(this);
  }
}

/// {@template jetleaf_list_crud_repository}
/// A [CrudRepository] whose multi-entity operations return [List]s.
///
/// Use it when you need an indexable collection instead of a general
/// [Iterable]. Each override materializes the parent result with `List.from`,
/// so the elements are copied into a new list.
///
/// ```dart
/// @Repository()
/// abstract class UserRepository extends ListCrudRepository<User, String> {}
///
/// final all = await userRepository.findAll(); // List<User>
/// ```
///
/// ### Type parameters
/// | Parameter | Meaning |
/// | --- | --- |
/// | `T` | The entity type the repository manages. |
/// | `ID` | The type of the entity's identifier. |
/// {@endtemplate}
@Generic(ListCrudRepository)
abstract class ListCrudRepository<T, ID> extends CrudRepository<T, ID> {
  /// {@template jetleaf_list_crud_repository_class}
  /// The reflective [Class] handle representing the `ListCrudRepository` interface.
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [ListCrudRepository]
  /// {@endtemplate}
  static final Class<ListCrudRepository> CLASS = Class<ListCrudRepository>(null, PackageNames.DATA);

  @override
  Future<List<T>> findAll() async => List.from(await super.findAll());

  @override
  Future<List<T>> findAllById(Iterable<ID> ids) async => List.from(await super.findAllById(ids));

  @override
  Future<List<S>> saveAll<S extends T>(Iterable<S> entities) async => List.from(await super.saveAll(entities));
}