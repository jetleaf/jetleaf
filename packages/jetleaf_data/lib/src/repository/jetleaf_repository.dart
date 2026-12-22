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

import '../paging/page.dart';
import '../paging/pageable.dart';
import '../paging/sort.dart';
import '../query/example/example.dart';
import './crud_repository.dart';
import './paging_and_sort_repository.dart';

/// {@template jetleaf_jetleaf_repository}
/// The complete repository contract: list-returning CRUD, paging and sorting,
/// batch deletion and store synchronization.
///
/// [JetleafRepository] combines [ListCrudRepository] (create, read, update and
/// delete operations that return [List]s) with [ListPagingAndSortRepository]
/// (sorted and paginated reads). Extend it to declare an application
/// repository:
///
/// ```dart
/// @Repository()
/// abstract class UserRepository extends JetleafRepository<User, String> {
///   Future<User?> findByEmail(String email);
///   Future<List<User>> findByAgeGreaterThanEqualAndActiveTrue(int age);
/// }
/// ```
///
/// Or as a concrete class, calling the query entry points yourself:
///
/// ```dart
/// @Repository()
/// class UserRepository extends JetleafRepository<User, String> {
///   Future<User?> findByEmail(String email) async => query();
///   Future<List<User>> findByAgeGreaterThanEqualAndActiveTrue(int age) async => queryList();
/// }
/// ```
///
/// Both forms dispatch through the same query engine: the runtime proxy parses
/// the method name, or reads an explicit `@Query`, and the executor runs it.
/// Use the abstract form when a method is only a query, and the concrete form
/// when it needs Dart logic around the call. See [Repository] for the query
/// entry points (`query()`, `queryList()`, `querySet()`).
///
/// ### Type parameters
/// | Parameter | Meaning |
/// | --- | --- |
/// | `T` | The entity type the repository manages. |
/// | `ID` | The type of the entity's identifier. |
///
/// ### Delegation
/// Every operation is forwarded to the [RepositoryExecutor] returned by
/// [getExecutor]. The executor decides whether the call is a CRUD operation, a
/// query derived from the method name, or a declared statement. When no
/// executor is attached, the methods return neutral results instead of
/// throwing: an empty list, an empty [Page], or the entity passed in.
///
/// ### Related contracts
/// - [CrudRepository] and [ListCrudRepository] for CRUD operations.
/// - [PagingAndSortRepository] and [ListPagingAndSortRepository] for paging.
/// - [Pageable], [Page] and [Sort] for the request and result types.
/// {@endtemplate}
@Generic(JetleafRepository)
abstract class JetleafRepository<T, ID> extends ListCrudRepository<T, ID> implements ListPagingAndSortRepository<T, ID> {
  /// {@template jetleaf_jetleaf_repository_class}
  /// Reflective handle for the `JetleafRepository` contract.
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [JetleafRepository]
  /// {@endtemplate}
  static final Class<JetleafRepository> CLASS = Class<JetleafRepository>(null, PackageNames.DATA);

  @override
  Future<List<T>> findAllSorted(Sort sort) async => List<T>.from(await getExecutor()?.findAllSorted(sort, this) ?? const []);

  @override
  Future<Page<T>> findPage(Pageable pageable) async => await getExecutor()?.findPage(pageable, this) ?? Page.empty();

  /// {@template jetleaf_jetleaf_repository_find_all_by_example}
  /// Finds every entity matching [example].
  ///
  /// The example carries a probe entity and an [ExampleMatcher] controlling
  /// which properties participate and how strings are compared. Only
  /// properties that are non-null on the probe (and not excluded by the
  /// matcher) become predicates; the others are ignored. It returns an empty
  /// list when no executor is attached.
  ///
  /// ### Parameters
  /// - [example]: the probe and matcher.
  ///
  /// ### Returns
  /// The matching entities, in the executor's result order.
  ///
  /// ### See Also
  /// - [Example] and [ExampleMatcher] for building the probe.
  /// {@endtemplate}
  Future<List<T>> findAllByExample(Example<T> example) async =>
      List<T>.from(await getExecutor()?.findByExample(example, this) ?? const []);

  /// {@template jetleaf_jetleaf_repository_fetch_collections}
  /// Hydrates the requested to-many relationships on [entities].
  ///
  /// Plain reads leave lazy collections empty. This runs the follow-up batched
  /// queries for each path (`tags`, `lines`, `customer.orders`, ...) and fills
  /// the collections in place. Without paths it hydrates the entity's eager
  /// collections.
  ///
  /// ### Parameters
  /// - [entities]: the already-loaded owners.
  /// - [paths]: dotted relationship paths to load; empty means eager
  ///   collections only.
  ///
  /// ### Behavior
  /// Entities are passed to the executor as a fixed-length list. Without an
  /// attached executor the call does nothing, so collections stay unhydrated.
  /// {@endtemplate}
  Future<void> fetchCollections(Iterable<T> entities, {List<String> paths = const []}) async =>
      await getExecutor()?.fetchCollections(entities.toList(growable: false), paths, this);

  /// {@template jetleaf_jetleaf_repository_flush}
  /// Writes any pending changes to the underlying store.
  ///
  /// A repository executor may buffer writes: statements prepared while an
  /// operation runs are sent to the store later. `flush()` asks it to send them
  /// now. The call is forwarded to [RepositoryExecutor.flush] with this
  /// repository as the target.
  ///
  /// ### When to call it
  /// - A later read in the same unit of work must observe earlier writes.
  /// - You are about to end a transaction and want the writes sent before it
  ///   commits.
  /// - A test asserts on stored state immediately after a save.
  ///
  /// ### Behavior
  /// It is safe to call when there is nothing to write. Stores that do not
  /// buffer writes, including the default [SimpleJetleafRepository], currently
  /// implement it as a no-op, so it guarantees only that pending work, if any,
  /// has been handed to the store. Without an attached executor the call does
  /// nothing.
  ///
  /// ### See Also
  /// - [saveAndFlush] and [saveAllAndFlush], which save and then flush.
  /// {@endtemplate}
  Future<void> flush() async => await getExecutor()?.flush<T, ID>(this);

  /// {@template jetleaf_jetleaf_repository_save_and_flush}
  /// Saves [entity] and flushes the store before returning.
  ///
  /// ### Parameters
  /// - [entity]: the entity to save. Auditing annotations (`@CreatedDate`,
  ///   `@LastModifiedDate`, `@CreatedBy`, `@LastModifiedBy`, `@DataVersion`)
  ///   are applied, and the operation inserts or updates depending on whether
  ///   the identifier is set.
  ///
  /// ### Returns
  /// The saved instance as reported by the executor. The generic parameter
  /// [S] keeps the caller's concrete entity type.
  ///
  /// ### Behavior
  /// Equivalent to `await save(entity)` followed by `await flush()`,
  /// performed by the executor as one operation.
  ///
  /// Without an attached executor the entity is returned unchanged and
  /// nothing is persisted, so the return value does not prove a write
  /// happened.
  ///
  /// ### Example
  /// ```dart
  /// final saved = await users.saveAndFlush(user);
  /// ```
  /// {@endtemplate}
  Future<S> saveAndFlush<S extends T>(S entity) async => await getExecutor()?.saveAndFlush<T, ID, S>(entity, this) ?? entity;

  /// {@template jetleaf_jetleaf_repository_save_all_and_flush}
  /// Saves every entity in [entities] and flushes once at the end.
  ///
  /// ### Parameters
  /// - [entities]: the entities to save, processed in iteration order.
  ///
  /// ### Returns
  /// The saved instances as a [List] in the original order. An empty
  /// [entities] produces an empty list.
  ///
  /// ### Behavior
  /// Each entity goes through the same path as [save] (auditing, insert or
  /// update by identifier), and the store is flushed once after the last one.
  ///
  /// Without an attached executor the result is also an empty list, even when
  /// [entities] is not empty, so do not treat the result as an echo of the
  /// input in that case.
  /// {@endtemplate}
  Future<List<S>> saveAllAndFlush<S extends T>(Iterable<S> entities) async => await getExecutor()?.saveAllAndFlush<T, ID, S>(entities, this) ?? const [];

  /// {@template jl_delete_all_in_batch}
  /// Deletes [entities] in one batch statement.
  ///
  /// ### Parameters
  /// - [entities]: the entities to delete. Their identifiers are collected,
  ///   and entities without one are skipped.
  ///
  /// ### Returns
  /// Nothing. If no identifier remains, no statement runs.
  ///
  /// ### Behavior
  /// The executor removes all matching rows at once:
  ///
  /// - SQL: `DELETE FROM <table> WHERE <id> IN (?, ...)`, with `$n`
  ///   placeholders for dialects that use them.
  /// - Document stores: a delete with an `{<id>: {$in: [...]}}` filter.
  ///
  /// Use it instead of [CrudRepository.deleteAllByEntities], which deletes one
  /// entity at a time, when you have many entities and their identifiers.
  /// Nothing is loaded first: rows are removed by identifier, so in-memory
  /// changes to the entities are not written.
  ///
  /// For very large collections, split the input into chunks so the statement
  /// stays within the driver's bound-parameter limit.
  /// {@endtemplate}
  Future<void> deleteAllInBatch(Iterable<T> entities) async => await getExecutor()?.deleteAllInBatch<T, ID>(entities, this);

  /// Alias of [deleteAllInBatch].
  ///
  /// {@macro jl_delete_all_in_batch}
  Future<void> deleteInBatch(Iterable<T> entities) async => deleteAllInBatch(entities);
}