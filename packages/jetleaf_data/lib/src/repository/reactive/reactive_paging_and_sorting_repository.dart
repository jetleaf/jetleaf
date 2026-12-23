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
import 'reactive_crud_repository.dart';

/// {@template jetleaf_reactive_paging_and_sorting_repository}
/// A [ReactiveCrudRepository] that adds sorted and paginated streams.
///
/// It is the non-blocking counterpart of [PagingAndSortRepository]:
/// - [findAll] optionally takes a [Sort] and streams every entity in that
///   order;
/// - [findPage] returns one slice plus the totals needed for navigation.
///
/// Both are delegated to the [ReactiveRepositoryExecutor] returned by
/// [ReactiveCrudRepository.getReactiveExecutor], and both fall back to neutral
/// values when no executor is attached.
///
/// ### Type parameters
/// | Parameter | Meaning |
/// | --- | --- |
/// | `T` | The entity type the repository manages. |
/// | `ID` | The type of the entity's identifier. |
///
/// ### Usage Example
/// ```dart
/// await for (final user in users.findAll(Sort.by([SortOrder.asc('email')]))) {
///   print(user.email);
/// }
///
/// final page = await users.findPage(PageRequest(0, 20));
/// print(page.getTotalElements());
/// ```
///
/// ### See Also
/// - [ReactiveCrudRepository]
/// - [Pageable] and [Page]
/// {@endtemplate}
@Generic(ReactivePagingAndSortingRepository)
abstract class ReactivePagingAndSortingRepository<T, ID> extends ReactiveCrudRepository<T, ID> {
  /// {@template jetleaf_reactive_paging_and_sorting_repository_class}
  /// The reflective [Class] handle representing the
  /// `ReactivePagingAndSortingRepository` interface.
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [ReactivePagingAndSortingRepository]
  /// {@endtemplate}
  static final Class<ReactivePagingAndSortingRepository> CLASS = Class<ReactivePagingAndSortingRepository>(null, PackageNames.DATA);

  @override
  Stream<T> findAll([Sort? sort]) {
    if (sort == null || !sort.isSorted()) {
      return super.findAll();
    }

    return getReactiveExecutor()?.findAllSorted(sort, this) ?? Stream<T>.empty();
  }

  /// {@template jetleaf_reactive_paging_and_sorting_repository_find_page}
  /// Returns one page of entities described by [pageable].
  ///
  /// ### Parameters
  /// - [pageable]: a zero-based page number, page size and sort. Use
  ///   [Pageable.unpaged] to request every row.
  ///
  /// ### Returns
  /// A future completing with a [Page] that exposes the content and the
  /// dataset-wide totals. It is [Page.empty] when no executor is attached.
  ///
  /// ### Behavior
  /// The content query and the matching count query both run, so the page
  /// reports accurate navigation values. A [Pageable] with a sort orders the
  /// content; the count ignores it.
  ///
  /// ### Example
  /// ```dart
  /// final first = await users.findPage(PageRequest(0, 20));
  /// final second = await users.findPage(first.nextPageable());
  /// ```
  ///
  /// ### See Also
  /// - [findAll] for unbounded streaming reads.
  /// {@endtemplate}
  Future<Page<T>> findPage(Pageable pageable) async =>
      await getReactiveExecutor()?.findPage(pageable, this) ?? Page.empty(pageable);
}
