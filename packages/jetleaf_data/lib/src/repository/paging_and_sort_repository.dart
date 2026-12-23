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

import '../paging/page.dart';
import '../paging/pageable.dart';
import '../paging/sort.dart';
import '../../repository.dart';

/// {@template jetleaf_paging_and_sorting_repository}
/// A [Repository] that adds sorted and paginated reads to the CRUD contract.
///
/// Sorting and paging bound a result set without writing a query:
/// - [findAllSorted] returns every entity in a requested order.
/// - [findPage] returns one slice of the result plus the totals needed to
///   render navigation.
///
/// Both operations are delegated to the [RepositoryExecutor] returned by
/// [getExecutor], which renders the sort and page for the active dialect and
/// maps the rows back to [T].
///
/// ### Type parameters
/// | Parameter | Meaning |
/// | --- | --- |
/// | `T` | The entity type the repository manages. |
/// | `ID` | The type of the entity's identifier. |
///
/// ### Usage Example
/// ```dart
/// final page = await userRepository.findPage(
///   PageRequest.of(0, 20, Sort.by([SortOrder.asc('email')])),
/// );
///
/// print(page.getContent());       // the users on this page
/// print(page.getTotalElements()); // all matching users
/// ```
///
/// ### Contract and invariants
/// - Page numbers are zero-based.
/// - [findPage] returns content and totals; [findAllSorted] returns content
///   only.
/// - With no executor attached, both return neutral values (an empty iterable
///   or an empty [Page]) instead of throwing.
///
/// ### Related types
/// - [Pageable] describes the page number, size and sort.
/// - [Page] carries the content and the totals.
/// - [Sort] and `SortOrder` describe the ordering.
///
/// ### See Also
/// - [ListPagingAndSortRepository]
/// - [Repository]
/// {@endtemplate}
@Generic(PagingAndSortRepository)
abstract class PagingAndSortRepository<T, ID> extends Repository<T, ID> {
  /// {@template jetleaf_paging_and_sorting_repository_class}
  /// The reflective [Class] handle representing the `PagingAndSortRepository` interface.
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [PagingAndSortRepository]
  /// {@endtemplate}
  static final Class<PagingAndSortRepository> CLASS = Class<PagingAndSortRepository>(null, PackageNames.DATA);

  /// {@template jetleaf_paging_and_sorting_repository_find_all_sorted}
  /// Returns every entity in the repository ordered by [sort].
  ///
  /// ### Parameters
  /// - [sort]: the ordering to apply, built from `SortOrder`s. An empty
  ///   [sort] leaves the order to the store.
  ///
  /// ### Returns
  /// An [Iterable] of entities, empty when the repository has no rows.
  ///
  /// ### Behavior
  /// - The result is unbounded: every row is loaded. Use [findPage] for a
  ///   large table.
  /// - Ties are ordered by the store, so do not rely on a stable order beyond
  ///   the requested keys.
  /// - With no executor attached the result is an empty iterable.
  /// - [ListPagingAndSortRepository] overrides this method to return a
  ///   [List].
  ///
  /// ### Example
  /// ```dart
  /// final byName = await users.findAllSorted(
  ///   Sort.by([SortOrder.asc('name')]),
  /// );
  /// ```
  ///
  /// ### See Also
  /// - [findPage] for bounded reads.
  /// - [Sort] for composing the ordering.
  /// {@endtemplate}
  Future<Iterable<T>> findAllSorted(Sort sort) async => await getExecutor()?.findAllSorted(sort, this) ?? const [];

  /// {@template jetleaf_paging_and_sorting_repository_find_page}
  /// Returns one page of entities described by [pageable].
  ///
  /// The executor runs the content query for the requested page and the
  /// matching count query, so the [Page] reports both the rows and the totals.
  ///
  /// ### Parameters
  /// - [pageable]: a zero-based page number, page size and sort. Use
  ///   `Pageable.unpaged()` to request every row.
  ///
  /// ### Returns
  /// A [Page] exposing [Page.getContent], [Page.getTotalElements],
  /// [Page.getTotalPages], [Page.getNumber] and [Page.getSize]. With no
  /// executor attached the result is [Page.empty].
  ///
  /// ### Example
  /// ```dart
  /// final firstPage = await users.findPage(
  ///   PageRequest.of(0, 20, Sort.by([SortOrder.desc('createdAt')])),
  /// );
  ///
  /// final secondPage = await users.findPage(PageRequest.of(1, 20));
  /// ```
  ///
  /// ### See Also
  /// - [findAllSorted] for unbounded sorted reads.
  /// - [Pageable] and [Page] for the request and result types.
  /// {@endtemplate}
  Future<Page<T>> findPage(Pageable pageable) async => await getExecutor()?.findPage(pageable, this) ?? Page.empty();
}

/// {@template jetleaf_list_paging_and_sort_repository}
/// A [PagingAndSortRepository] whose sorted reads return [List]s.
///
/// The only difference from the parent is [findAllSorted]'s return type,
/// which is materialized with `List.from`. [findPage] is inherited unchanged
/// and still returns a [Page].
///
/// ### Usage Example
/// ```dart
/// @Repository()
/// abstract class UserRepository extends ListPagingAndSortRepository<User, String> {}
///
/// final ordered = await userRepository.findAllSorted(Sort.by([SortOrder.asc('name')])); // List<User>
/// ```
///
/// ### Type parameters
/// | Parameter | Meaning |
/// | --- | --- |
/// | `T` | The entity type the repository manages. |
/// | `ID` | The type of the entity's identifier. |
///
/// ### Contract and invariants
/// - Only `findAllSorted` is narrowed; the paging contract is unchanged.
/// - The result is a new list; mutating it does not change the repository.
/// - With no executor attached the result is an empty list.
///
/// ### See Also
/// - [PagingAndSortRepository]
/// - [Page]
/// {@endtemplate}
@Generic(ListPagingAndSortRepository)
abstract class ListPagingAndSortRepository<T, ID> extends PagingAndSortRepository<T, ID> {
  /// {@template jetleaf_list_paging_and_sorting_repository_class}
  /// The reflective [Class] handle representing the `ListPagingAndSortRepository` interface.
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [ListPagingAndSortRepository]
  /// {@endtemplate}
  static final Class<ListPagingAndSortRepository> CLASS = Class<ListPagingAndSortRepository>(null, PackageNames.DATA);

  @override
  Future<List<T>> findAllSorted(Sort sort) async => List.from(await super.findAllSorted(sort));
}