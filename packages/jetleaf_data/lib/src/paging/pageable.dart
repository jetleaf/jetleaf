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

import './limit.dart';
import './page_request.dart';
import './scroll_position.dart';
import './sort.dart';
import './unpaged.dart';

/// {@template pageable}
/// Represents a pagination request describing which slice of data should be
/// retrieved from a paged resource.
///
/// A [Pageable] defines:
/// - the **page number** (zero-based),
/// - the **page size** (number of items per page),
/// - an associated [Sort] definition,
/// - navigation capabilities such as [getNext], [getPreviousOrFirst], and [getFirst].
///
/// Two concrete implementations typically exist:
/// - [PageRequest] — A fully defined, paginated request.
/// - [Unpaged] — A sentinel representing “no pagination”.
///
/// This abstraction unifies pagination logic across repositories, query
/// builders, and web controllers.
///
/// ### Usage Example
/// ```dart
/// final pageable = PageRequest.of(0, 20, SortDirection.ASC, ['username']);
///
/// print(pageable.getPageNumber()); // 0
/// print(pageable.getPageSize());   // 20
/// print(pageable.getSort());       // Sort([SortOrder(property=username, ...)])
///
/// final next = pageable.getNext();
/// print(next.getPageNumber());     // 1
/// ```
///
/// ### Unpaged Example
/// ```dart
/// final unpaged = Pageable.unpaged();
/// print(unpaged.isUnpaged()); // true
/// print(unpaged.getSort());   // Sort.UNSORTED
/// ```
///
/// ### Contract and invariants
/// - [isPaged] and [isUnpaged] are always opposites.
/// - [getPageNumber], [getPageSize] and [getOffset] throw
///   [IllegalStateException] on an unpaged request, so check [isPaged] before
///   calling them. [toLimit] is the safe conversion for both states.
/// - [getSort] never returns `null`; it may be [Sort.UNSORTED].
/// - All page numbers are zero-based.
///
/// ### Design Notes
/// - Unpaged instances represent unlimited queries (converted via [toLimit]).
/// - Navigation methods return new instances; unpaged instances return
///   themselves.
/// - `toScrollPosition` maps the page offset directly; page 0 yields the
///   initial position.
///
/// ### Example Behaviors
/// | Condition            | Value               |
/// |----------------------|---------------------|
/// | `Pageable.unpaged()` | `isPaged == false`  |
/// | `PageRequest(...)`   | `isPaged == true`   |
/// | unpaged → `toLimit`  | `Limit.unlimited()` |
/// | paged → `toLimit`    | `Limit.of(pageSize)`|
///
/// ### See Also
/// - [Sort]
/// - [SortOrder]
/// - [Limit]
/// - [OffsetScrollPosition]
/// - [PageRequest]
/// - [Unpaged]
/// {@endtemplate}
abstract class Pageable with EqualsAndHashCode {
  /// {@template paging_pageable_unpaged}
  /// Creates an unpaged request, optionally carrying a [sort].
  ///
  /// An unpaged request means "no page boundaries": the whole result set is
  /// requested, and page-specific getters throw. A sort may still be applied.
  ///
  /// ### Parameters
  /// - [sort]: the ordering to keep; defaults to [Sort.UNSORTED].
  ///
  /// ### Returns
  /// An [Unpaged] request. If [sort] is not sorted, the shared unsorted
  /// instance is returned instead of a new one.
  ///
  /// ### Example
  /// ```dart
  /// final pageable = Pageable.unpaged();
  /// final sortedUnpaged = Pageable.unpaged(Sort.by([SortOrder.asc('name')]));
  /// ```
  /// {@endtemplate}
  static Pageable unpaged([Sort? sort]) => Unpaged.sorted(sort ?? Sort.UNSORTED);

  /// {@template paging_pageable_of_size}
  /// Creates a paged request with the given [pageSize], starting at page `0`.
  ///
  /// ### Parameters
  /// - [pageSize]: the number of elements per page; `1` or greater.
  ///
  /// ### Returns
  /// A [PageRequest] for the first page with no sort.
  ///
  /// ### Example
  /// ```dart
  /// final pageable = Pageable.ofSize(50);
  /// print(pageable.getPageSize()); // 50
  /// ```
  /// {@endtemplate}
  static Pageable ofSize(int pageSize) => PageRequest(0, pageSize);

  /// {@template paging_pageable_is_paged}
  /// Indicates whether this instance represents a paged request.
  ///
  /// It is the guard to check before calling [getPageNumber], [getPageSize]
  /// or [getOffset], which throw for an unpaged request.
  ///
  /// ### Returns
  /// `true` by default. [Unpaged] overrides it to return `false`.
  /// {@endtemplate}
  bool isPaged() => true;

  /// {@template paging_pageable_is_unpaged}
  /// Indicates whether this instance represents an unpaged request.
  ///
  /// ### Returns
  /// The negation of [isPaged]; the two are always opposites.
  /// {@endtemplate}
  bool isUnpaged() => !isPaged();

  /// {@template paging_pageable_get_page_number}
  /// Returns the zero-based page number.
  ///
  /// ### Returns
  /// The index of the requested page, starting at `0`.
  ///
  /// ### Throws
  /// [IllegalStateException] for an unpaged request; check [isPaged] first.
  /// {@endtemplate}
  int getPageNumber();

  /// {@template paging_pageable_get_page_size}
  /// Returns the page size (number of elements per page).
  ///
  /// ### Returns
  /// The requested maximum number of elements on one page.
  ///
  /// ### Throws
  /// [IllegalStateException] for an unpaged request; check [isPaged] first.
  /// {@endtemplate}
  int getPageSize();

  /// {@template paging_pageable_get_offset}
  /// Returns the offset of the first element on the page.
  ///
  /// For a paged request this is `pageNumber * pageSize`, the number of
  /// elements to skip before the page's content. It is the bridge between
  /// page-based and offset-based APIs.
  ///
  /// ### Returns
  /// The zero-based index of the first element, `0` for the first page.
  ///
  /// ### Throws
  /// [IllegalStateException] for an unpaged request, which has no page
  /// boundaries.
  /// {@endtemplate}
  int getOffset();

  /// {@template paging_pageable_get_sort}
  /// Returns the sort configuration applied to this pagination request.
  ///
  /// ### Returns
  /// The [Sort] for the request, or [Sort.UNSORTED] when none was given. It is
  /// never `null`.
  /// {@endtemplate}
  Sort getSort();

  /// {@template paging_pageable_get_sort_or}
  /// Returns the sort defined on this instance, or [sort] when it is unsorted.
  ///
  /// Useful when a caller accepts an optional sort: pass the default here
  /// instead of branching on [Sort.isSorted] yourself.
  ///
  /// ### Parameters
  /// - [sort]: the fallback ordering, used only when this request has none.
  ///
  /// ### Returns
  /// This request's sort when sorted, otherwise [sort].
  ///
  /// ### Example
  /// ```dart
  /// final fallback = Sort.by([SortOrder.asc('id')]);
  /// final actual = pageable.getSortOr(fallback);
  /// ```
  /// {@endtemplate}
  Sort getSortOr(Sort sort) => getSort().isSorted() ? getSort() : sort;

  /// {@template paging_pageable_get_next}
  /// Returns a [Pageable] pointing to the next page in the sequence.
  ///
  /// ### Returns
  /// A new request for the next page, keeping size and sort. An unpaged
  /// request returns itself.
  ///
  /// ### Example
  /// ```dart
  /// final nextPage = currentPage.getNext();
  /// ```
  /// {@endtemplate}
  Pageable getNext();

  /// {@template paging_pageable_get_previous_or_first}
  /// Returns the previous page if one exists, or the first page otherwise.
  ///
  /// This navigates backwards safely without throwing at page `0`. An unpaged
  /// request returns itself.
  ///
  /// ### Returns
  /// The previous page, the first page, or the unpaged request itself.
  ///
  /// ### Example
  /// ```dart
  /// final previous = currentPage.getPreviousOrFirst();
  /// ```
  /// {@endtemplate}
  Pageable getPreviousOrFirst();

  /// {@template paging_pageable_get_first}
  /// Returns a [Pageable] pointing to the first page (page `0`).
  ///
  /// The page size and sort are preserved by paged implementations; an
  /// unpaged request returns itself.
  ///
  /// ### Example
  /// ```dart
  /// final firstPage = currentPage.getFirst();
  /// ```
  /// {@endtemplate}
  Pageable getFirst();

  /// {@template paging_pageable_with_page}
  /// Returns a new [Pageable] with the given [pageNumber].
  ///
  /// Use this to jump to an arbitrary page in the sequence. The page size and
  /// sort are preserved.
  ///
  /// ### Parameters
  /// - [pageNumber]: the zero-based target page.
  ///
  /// ### Returns
  /// A request for [pageNumber], or this instance when it is already that page
  /// in some implementations.
  ///
  /// ### Throws
  /// [IllegalStateException] on an unpaged request when [pageNumber] is not
  /// `0`.
  ///
  /// ### Example
  /// ```dart
  /// final page5 = currentPage.withPage(5);
  /// ```
  /// {@endtemplate}
  Pageable withPage(int pageNumber);

  /// {@template paging_pageable_has_previous}
  /// Returns `true` if this pagination request has a previous page available.
  ///
  /// ### Returns
  /// `true` when the page number is greater than `0`; `false` for page `0`
  /// and for an unpaged request.
  ///
  /// ### Example
  /// ```dart
  /// if (currentPage.hasPrevious()) {
  ///   final previous = currentPage.getPreviousOrFirst();
  /// }
  /// ```
  /// {@endtemplate}
  bool hasPrevious();

  /// {@template paging_pageable_optional}
  /// Returns this request as an [Optional] when it is paged.
  ///
  /// Use it to branch without touching the throwing getters: an empty optional
  /// means unpaged, a present one means page boundaries are available.
  ///
  /// ### Returns
  /// `Optional.of(this)` when [isPaged], otherwise `Optional.empty()`.
  ///
  /// ### Example
  /// ```dart
  /// final opt = currentPage.optional();
  /// opt.ifPresent((p) => print(p.getPageNumber()));
  /// ```
  /// {@endtemplate}
  Optional<Pageable> optional() => isUnpaged() ? Optional.empty() : Optional.of(this);

  /// {@template paging_pageable_to_limit}
  /// Converts this pagination request into a [Limit].
  ///
  /// - Unpaged becomes `Limit.unlimited()`.
  /// - Paged becomes `Limit.of(getPageSize())`.
  ///
  /// Unlike [getPageSize], it is safe for both states because it checks
  /// [isUnpaged] first. Use it when a query API speaks limits rather than pages.
  ///
  /// ### Returns
  /// The matching limit.
  ///
  /// ### Example
  /// ```dart
  /// final limit = pageable.toLimit();
  /// ```
  /// {@endtemplate}
  Limit toLimit() {
    if (isUnpaged()) {
			return Limit.unlimited();
		}

		return Limit.of(getPageSize());
  }

  /// {@template paging_pageable_to_scroll_position}
  /// Converts this pagination request into an [OffsetScrollPosition].
  ///
  /// - Unpaged throws [UnsupportedOperationException].
  /// - Paged produces a position at the page's [getOffset] when it is
  ///   positive, otherwise the initial position.
  ///
  /// The page offset is used directly: an offset position addresses the first
  /// element to return, which is the element the page offset points at. Page
  /// `0` has offset `0`, so it maps to the initial position (the `-1`
  /// sentinel) rather than a concrete zero.
  ///
  /// ### Returns
  /// The scroll position for this page, or the initial position for page `0`.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when the request is unpaged.
  ///
  /// ### Example
  /// ```dart
  /// final pos = pageable.toScrollPosition();
  /// ```
  /// {@endtemplate}
  OffsetScrollPosition toScrollPosition() {
    if (isUnpaged()) {
			throw UnsupportedOperationException("Cannot create OffsetScrollPosition from an unpaged instance");
		}

    // An offset scroll position addresses the first element to return, so the
    // page offset maps directly; page 0 uses the initial position.
		return getOffset() > 0 ? ScrollPosition.offSet(getOffset()) : ScrollPosition.offSet();
  }
}