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

import './pageable.dart';

/// {@template abstract_page_request}
/// Base class for paged requests that define **page number** and **page size**.
///
/// This class provides common logic for all paginated requests, including:
/// - computing offsets
/// - checking for previous pages
/// - equality and hash code support
///
/// Concrete implementations should extend this class and implement [getPrevious].
///
/// ### Usage Example
/// ```dart
/// final request = MyPageRequest(0, 20);
///
/// print(request.getPageNumber()); // 0
/// print(request.getPageSize());   // 20
/// print(request.getOffset());     // 0
/// print(request.hasPrevious());   // false
/// ```
///
/// ### Design Notes
/// - `_pageNumber` is zero-based.  
/// - `_pageSize` must be at least 1.  
/// - Equality is based on `_pageNumber` and `_pageSize`.  
/// - Supports converting page requests into offset-based scroll positions
///   via [Pageable.toScrollPosition] and limits via [Pageable.toLimit].
/// {@endtemplate}
abstract class AbstractPageRequest extends Pageable {
  /// {@template paging_abstract_page_request_page_number}
  /// The zero-based index of the requested page.
  ///
  /// A request is an immutable value object: this field is set once at
  /// construction and never mutated, so navigation ([getPreviousOrFirst]) and
  /// conversions return new instances instead of changing it. It is read by
  /// [getPageNumber], [getOffset] and [hasPrevious], and it participates in
  /// equality through [equalizedProperties].
  ///
  /// ### Notes
  /// - Page numbers start at `0`; the constructor rejects a negative value.
  /// - It is `0` for the first page, so an offset of `0` is `page 0, size n`.
  /// {@endtemplate}
  final int _pageNumber;

  /// {@template paging_abstract_page_request_page_size}
  /// The maximum number of elements in one page.
  ///
  /// It is the stride of the pagination: [getOffset] multiplies it by the page
  /// number, so page `2` with size `20` starts at element `40`. It is exposed
  /// by [getPageSize] and preserved by [getPreviousOrFirst].
  ///
  /// ### Notes
  /// - It must be at least `1`; the constructor asserts it in debug builds.
  /// - It is a maximum, not a guarantee: the last page may hold fewer elements.
  /// {@endtemplate}
  final int _pageSize;

  /// {@template paging_abstract_page_request_constructor}
  /// Creates a paged request for [_pageNumber] with [_pageSize] elements per page.
  ///
  /// ### Parameters
  /// - [_pageNumber]: the zero-based page index; must be `0` or greater.
  /// - [_pageSize]: the number of elements per page; must be `1` or greater.
  ///
  /// ### Throws
  /// An [AssertionError] in debug builds when [_pageNumber] is negative or
  /// [_pageSize] is below `1`. Release builds skip the checks, so callers that
  /// accept external input should validate before constructing.
  ///
  /// {@macro abstract_page_request}
  /// {@endtemplate}
  AbstractPageRequest(this._pageNumber, this._pageSize)
    : assert(_pageNumber >= 0, "Page number must not be less than 0"),
      assert(_pageSize >= 1, "Page size must not be less than 1");

  @override
  int getPageNumber() => _pageNumber;

  @override
  int getPageSize() => _pageSize;

  @override
  int getOffset() => _pageNumber.multiplyBy(_pageSize);

  @override
  bool hasPrevious() => _pageNumber > 0;

  @override
  Pageable getPreviousOrFirst() => hasPrevious() ? getPrevious() : getFirst();

  /// {@template paging_abstract_page_request_get_previous}
  /// Returns the request for the page immediately before this one.
  ///
  /// This is the backward-navigation primitive. It is abstract here because
  /// building the previous request depends on the concrete type: a subclass
  /// decides whether to keep a sort, clamp at the first page, or return itself.
  ///
  /// ### Returns
  /// A [Pageable] for the preceding page, normally with the same page size and
  /// sort as this request. `PageRequest` returns this instance when already on
  /// page `0`, so the result is never below the first page.
  ///
  /// ### Notes
  /// - Subclasses must implement it.
  /// - Prefer [getPreviousOrFirst] when you only need a valid request: it
  ///   handles the first-page case for you.
  ///
  /// ### Example
  /// ```dart
  /// final currentPage = PageRequest(2, 20);
  /// final previousPage = currentPage.getPrevious();
  /// print(previousPage.getPageNumber()); // 1
  /// ```
  ///
  /// ### See Also
  /// - [getPreviousOrFirst] - the previous page, or the first page if none.
  /// - [getFirst] - the first page in the sequence.
  /// {@endtemplate}
  Pageable getPrevious();

  @override
  List<Object?> equalizedProperties() => [_pageNumber, _pageSize];
}