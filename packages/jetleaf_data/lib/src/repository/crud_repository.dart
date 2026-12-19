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
  /// The reflective [Class] handle representing the `CrudRepository` interface.
  static final Class<CrudRepository> CLASS = Class<CrudRepository>(null, PackageNames.DATA);

  /// Finds an entity by its [id].
  ///
  /// Returns the matching entity, or `null` when no row has that identifier.
  /// The identifier is converted to the id column's type before the lookup.
  /// The SQL implementation throws [EntityMappingException] when the entity
  /// has no `@Id` column, and returns `null` without an executor.
  ///
  /// ```dart
  /// final user = await users.findById('user-1');
  /// if (user == null) {
  ///   // no such user
  /// }
  /// ```
  Future<T?> findById(ID id) async => getExecutor()?.findById(id, this);

  /// Finds a single entity by a given [property], optionally ignoring case.
  ///
  /// [property] is a Dart property name, not a column name. [ignoreCase]
  /// applies to text comparisons. [value] is optional:
  ///
  /// - With a value, the first entity whose property equals it is returned.
  /// - Without one (`value == null`), the first entity whose property is
  ///   **not null** is returned. It does not search for `null`.
  /// - An unknown property returns `null` rather than throwing.
  ///
  /// The query is limited to one row, so use a derived query when you need
  /// every match. Returns `null` without an executor.
  Future<T?> findByProperty(String property, [
    bool ignoreCase = false,
    Object? value,
  ]) async => getExecutor()?.findByProperty(property, ignoreCase, this, value);

  /// Checks if an entity with the given [id] exists.
  ///
  /// [id] is converted to the identifier column's Dart type before the lookup.
  ///
  /// The SQL implementation resolves this as `findById(id) != null`, so it
  /// loads the whole row and runs the row mapper instead of issuing a
  /// `COUNT(*)`. That is fine for a single primary-key probe; for a bulk check,
  /// use a derived `existsBy…` query.
  ///
  /// Returns `false` when no entity matches, and also when no executor is
  /// attached, so `false` does not prove the row is absent.
  ///
  /// ```dart
  /// if (await users.existsById('user-1')) {
  ///   // the user is present
  /// }
  /// ```
  Future<bool> existsById(ID id) async => await getExecutor()?.existsById(id, this) ?? false;

  /// Retrieves every entity in the repository.
  ///
  /// Returns an [Iterable] in storage order: no `ORDER BY` is applied, so do
  /// not rely on insertion order or any other ordering. [ListCrudRepository]
  /// overrides the return type to [List].
  ///
  /// The query is unbounded. On a large table, use paging or a derived query
  /// with a limit instead of loading everything.
  ///
  /// Returns an empty iterable when there are no rows, and also when no
  /// executor is attached.
  ///
  /// ```dart
  /// final all = await users.findAll();
  /// ```
  Future<Iterable<T>> findAll() async => await getExecutor()?.findAll(this) ?? const [];

  /// Retrieves every entity whose identifier is in [ids].
  ///
  /// Runs one lookup for the whole set (SQL `WHERE id IN (...)`, a document
  /// `$in` filter). The result:
  ///
  /// - omits identifiers that do not exist,
  /// - is in storage order, not the order of [ids],
  /// - contains each stored entity once, even when [ids] repeats a value.
  ///
  /// An empty [ids] returns an empty result without running a statement. A
  /// very large set can exceed the driver's bound-parameter limit, so split it
  /// into chunks.
  ///
  /// Returns an empty iterable when no executor is attached.
  Future<Iterable<T>> findAllById(Iterable<ID> ids) async => await getExecutor()?.findAllById(ids, this) ?? const [];

  /// {@template jl_crud_get_count}
  /// Returns the total number of entities in the repository.
  ///
  /// Runs a count query over the whole table or collection. It takes no
  /// predicate; for a filtered count, use a derived `countBy…` method.
  ///
  /// Returns `0` for an empty repository, and also when no executor is
  /// attached, so `0` does not prove the repository is empty.
  ///
  /// ```dart
  /// final total = await users.getCount();
  /// ```
  /// {@endtemplate}
  Future<int> getCount() async => await getExecutor()?.getCount(this) ?? 0;

  /// Alias of [getCount].
  ///
  /// {@macro jl_crud_get_count}
  Future<int> count() async => getCount();

  /// Saves a single [entity] and returns the saved instance.
  ///
  /// The identifier decides the operation:
  ///
  /// | Identifier | Operation |
  /// | --- | --- |
  /// | `null` | Insert. A database-generated id is read back; a `uuid` or `snowflake` id is assigned first. |
  /// | set | Update by id. |
  ///
  /// Before writing, the auditing annotations are applied: `@CreatedDate` only when it is null on insert, `@LastModifiedDate` on every save, and `@CreatedBy`/`@LastModifiedBy` from the registered `AuditorAware`. `@DataVersion` is incremented on update.
  ///
  /// The generic parameter [S] keeps the caller's concrete entity type:
  ///
  /// ```dart
  /// final saved = await users.save(user);
  /// print(saved.id); // assigned by the insert
  /// ```
  ///
  /// A manually assigned id is treated as an existing row and updated, even if it was never inserted. A stale versioned update throws [OptimisticLockException].
  ///
  /// Without an executor the entity is returned unchanged and nothing is persisted, so the return value does not prove a write happened.
  Future<S> save<S extends T>(S entity) async => await getExecutor()?.save<T, ID, S>(entity, this) ?? entity;

  /// Saves every entity in [entities], in order.
  ///
  /// Each entity goes through [save], and the results are returned in the same
  /// order. It is **not** one atomic batch: if one save throws, the earlier
  /// ones remain saved. Wrap the call in a transaction when the whole set must
  /// succeed or fail together.
  ///
  /// The same entity appearing twice is saved twice; the second save may update
  /// the first. An empty input returns an empty result. [ListCrudRepository]
  /// overrides the return type to [List].
  ///
  /// Without an executor the result is empty even when [entities] is not, and
  /// nothing is persisted.
  Future<Iterable<S>> saveAll<S extends T>(Iterable<S> entities) async => await getExecutor()?.saveAll<T, ID, S>(entities, this) ?? const [];

  /// Deletes the entity with the given [id].
  ///
  /// The SQL implementation loads the entity first and then deletes it, so it
  /// costs a select plus a delete, and a versioned entity is protected by its
  /// `@DataVersion`. An id that does not exist is a no-op.
  ///
  /// To remove several ids at once without loading them, use [deleteAllById].
  /// Without an executor nothing happens.
  Future<void> deleteById(ID id) async => await getExecutor()?.deleteById(id, this);

  /// Deletes the given [entity].
  ///
  /// The entity must carry its identifier, or [EntityMappingException] is
  /// thrown. For a versioned entity the delete includes the version in its
  /// predicate, and a stale `@DataVersion` throws [OptimisticLockException].
  /// If the row is already gone and the entity has no version, the call
  /// succeeds silently.
  ///
  /// Associations are not cascaded: relationship metadata does not drive
  /// persistence, so delete related rows explicitly.
  Future<void> delete(T entity) async => await getExecutor()?.deleteEntity(entity, this);

  /// Deletes every entity whose identifier is in [ids].
  ///
  /// Runs one batch statement for the whole set (SQL `DELETE ... WHERE id IN
  /// (...)`, a document delete with `$in`) instead of loading and deleting each
  /// entity. Because nothing is loaded, optimistic locking does not apply.
  ///
  /// Empty [ids] is a no-op, identifiers that do not exist are ignored, and a
  /// very large set should be split into chunks for the driver's
  /// bound-parameter limit.
  Future<void> deleteAllById(Iterable<ID> ids) async => await getExecutor()?.deleteAllById(ids, this);

  /// Deletes each entity in [entities], one at a time.
  ///
  /// Every entity must carry its identifier, and a versioned entity can throw
  /// [OptimisticLockException]. A failure stops the loop, leaving the earlier
  /// entities deleted.
  ///
  /// For a large collection whose entities have identifiers, prefer
  /// `JetleafRepository.deleteAllInBatch`, which issues a single statement.
  Future<void> deleteAllByEntities(Iterable<T> entities) async => await getExecutor()?.deleteAllEntities(entities, this);

  /// Deletes the given [entities], or every entity when omitted.
  ///
  /// - With [entities], it behaves exactly like [deleteAllByEntities]: each
  ///   entity is deleted individually, and a failure can leave a partial result.
  /// - Without, it removes **every row or document** in the repository:
  ///   `DELETE FROM <table>`, or a document delete with an empty filter. That
  ///   is destructive and cannot be undone, so scope it carefully, and use a
  ///   derived delete query or [deleteAllByEntities] when you mean "some".
  ///
  /// The call is not wrapped in a transaction; add one if the deletes must be
  /// all-or-nothing.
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
  /// The reflective [Class] handle representing the `ListCrudRepository` interface.
  static final Class<ListCrudRepository> CLASS = Class<ListCrudRepository>(null, PackageNames.DATA);

  @override
  Future<List<T>> findAll() async => List.from(await super.findAll());

  @override
  Future<List<T>> findAllById(Iterable<ID> ids) async => List.from(await super.findAllById(ids));

  @override
  Future<List<S>> saveAll<S extends T>(Iterable<S> entities) async => List.from(await super.saveAll(entities));
}