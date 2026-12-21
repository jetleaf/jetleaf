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

import './abstract_page_request.dart';
import './pageable.dart';
import './sort.dart';

/// {@template page_request}
/// Represents a concrete, paged request with page number, page size, and optional [Sort].
///
/// [PageRequest] is a standard implementation of [Pageable] for zero-based
/// pagination in repositories or query builders. It supports:
/// - retrieving offsets,
/// - navigating pages ([getNext], [getPreviousOrFirst], [getFirst]),
/// - modifying sorting ([withDirection], [withSorting]).
///
/// Use static factory methods for convenience:
/// - [of] → page number, page size, direction, and properties
/// - [ofSize] → page size, starting at page 0
///
/// ### Example Usage
/// ```dart
/// final page = PageRequest.of(0, 10, SortDirection.asc, ['name']);
/// print(page.getPageNumber()); // 0
/// print(page.getPageSize());   // 10
/// print(page.getSort());       // Sort([SortOrder(property=name, direction=ASC)])
///
/// final nextPage = page.getNext();
/// print(nextPage.getPageNumber()); // 1
///
/// final customSort = page.withDirection(SortDirection.desc, ['date']);
/// print(customSort.getSort()); // Sort([SortOrder(property=date, direction=DESC)])
/// ```
///
/// ### Design Notes
/// - Immutable value object.
/// - Navigational methods always return new instances.
/// - Equality considers both page properties and sorting.
/// - Integrates with `Limit` and `OffsetScrollPosition` via [Pageable.toLimit]
///   and [Pageable.toScrollPosition].
/// {@endtemplate}
final class PageRequest extends AbstractPageRequest {
  /// {@template paging_page_request_sort_field}
  /// The sort configuration carried by this page request.
  ///
  /// It is never `null`: the constructor falls back to [Sort.UNSORTED]. It is
  /// returned by [getSort], propagated by every navigation method, and included
  /// in equality alongside the page number and size.
  /// {@endtemplate}
  final Sort _sort;

  /// {@template paging_page_request_constructor}
  /// Creates a page request for [pageNumber] with [pageSize] elements per page.
  ///
  /// ### Parameters
  /// - [pageNumber]: the zero-based page index; `0` or greater.
  /// - [pageSize]: the number of elements per page; `1` or greater.
  /// - [sort]: the ordering to apply; defaults to [Sort.UNSORTED] when omitted.
  ///
  /// ### Throws
  /// An [AssertionError] in debug builds when the page number is negative or
  /// the size is below `1`, inherited from [AbstractPageRequest].
  ///
  /// {@macro page_request}
  /// {@endtemplate}
  PageRequest(super.pageNumber, super.pageSize, [Sort? sort]) : _sort = sort ?? Sort.UNSORTED;

  /// {@template paging_page_request_of}
  /// Creates a page request with an explicit sort direction and properties.
  ///
  /// ### Parameters
  /// - [pageNumber]: the zero-based page index.
  /// - [pageSize]: the number of elements per page.
  /// - [direction]: ascending or descending, applied to every property.
  /// - [properties]: the field names to order by, in priority order.
  ///
  /// ### Returns
  /// A [PageRequest] whose sort is built by [Sort.withDirection].
  ///
  /// ### Example
  /// ```dart
  /// final page = PageRequest.of(0, 10, SortDirection.asc, ['name']);
  /// ```
  /// {@endtemplate}
  static PageRequest of(int pageNumber, int pageSize, SortDirection direction, List<String> properties) {
    return PageRequest(pageNumber, pageSize, Sort.withDirection(direction, properties));
  }

  /// {@template paging_page_request_of_size}
  /// Creates a page request for the first page with the given [pageSize].
  ///
  /// ### Parameters
  /// - [pageSize]: the number of elements per page; `1` or greater.
  ///
  /// ### Returns
  /// A [PageRequest] at page `0` with no sorting.
  ///
  /// ### Example
  /// ```dart
  /// final page = PageRequest.ofSize(20);
  /// ```
  /// {@endtemplate}
  static PageRequest ofSize(int pageSize) => PageRequest(0, pageSize);

  @override
  Sort getSort() => _sort;

  @override
  Pageable getNext() => PageRequest(getPageNumber() + 1, getPageSize(), getSort());

  @override
  Pageable getPrevious() => getPageNumber() == 0 ? this : PageRequest(getPageNumber() - 1, getPageSize(), getSort());

  @override
  Pageable getFirst() => PageRequest(0, getPageSize(), getSort());

  @override
  Pageable withPage(int pageNumber) => PageRequest(pageNumber, getPageSize(), getSort());

  /// {@template paging_page_request_with_direction}
  /// Returns a new request for the same page and size with a new sort.
  ///
  /// ### Parameters
  /// - [direction]: ascending or descending, applied to every property.
  /// - [properties]: the field names to order by.
  ///
  /// ### Returns
  /// A new [PageRequest]; this instance is unchanged. The declared return type
  /// is [Pageable], so cast when you need the concrete type.
  ///
  /// ### Example
  /// ```dart
  /// final page = PageRequest.of(0, 10, SortDirection.asc, ['name']);
  /// final newPage = page.withDirection(SortDirection.desc, ['date']);
  /// print(newPage.getSort()); // sort by date descending
  /// ```
  /// {@endtemplate}
  Pageable withDirection(SortDirection direction, List<String> properties) => PageRequest(
    getPageNumber(),
    getPageSize(),
    Sort.withDirection(direction, properties)
  );
 
  /// {@template paging_page_request_with_sorting}
  /// Returns a new request for the same page and size with the given [sort].
  ///
  /// Unlike [withDirection], it accepts a fully built [Sort], including one
  /// with per-property directions or case flags.
  ///
  /// ### Parameters
  /// - [sort]: the ordering to apply.
  ///
  /// ### Returns
  /// A new [PageRequest]; this instance is unchanged.
  ///
  /// ### Example
  /// ```dart
  /// final page = PageRequest.ofSize(20);
  /// final sortedPage = page.withSorting(Sort.by([SortOrder.asc('name')]));
  /// ```
  /// {@endtemplate}
  Pageable withSorting(Sort sort) => PageRequest(getPageNumber(), getPageSize(), sort);

  @override
  List<Object?> equalizedProperties() => [super.equalizedProperties(), _sort];

  @override
  String toString() => 'PageRequest(page: ${getPageNumber()}, size: ${getPageSize()}, sort: $_sort)';
}