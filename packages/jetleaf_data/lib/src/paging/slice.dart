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

import './page_request.dart';
import './pageable.dart';
import './sort.dart';

/// {@template slice}
/// Represents a **slice of a paginated dataset**, containing a subset of items
/// along with metadata about pagination and sorting.
///
/// A [Slice] differs from a full page in that it focuses primarily on the **current
/// subset of data**, rather than the entire collection. It provides:
/// - the current **slice number** and **size**
/// - the actual content as a `List<T>`
/// - **sorting information**
/// - navigational helpers (`hasNext`, `hasPrevious`, `nextPageable`, etc.)
///
/// [Slice] is generic over [T], the type of items contained, and integrates
/// seamlessly with [PageRequest], [Pageable], and [Sort].
///
/// ### Usage Example
/// ```dart
/// Slice<User> slice = ...; // obtained from repository or service
///
/// print(slice.getNumber());          // 0
/// print(slice.getSize());            // 20
/// print(slice.getNumberOfElements()); // 15
/// print(slice.getContent());         // list of users
/// print(slice.hasNext());            // true if another slice exists
///
/// final nextPageable = slice.nextPageable();
/// final previousPageable = slice.previousOrFirstPageable();
///
/// final ids = slice.slice((user) => user.id).getContent(); // mapping elements
/// ```
///
/// ### Design Notes
/// - [Slice] is intended for service or repository layers returning paginated results.
/// - Supports **element transformation** via [slice].  
/// - Navigation methods return new [Pageable] instances pointing to appropriate slices.
/// - Equality and hash code are typically implemented in concrete subclasses.
/// {@endtemplate}
@Generic(Slice)
abstract class Slice<T> extends StandardGenericStream<T> implements GenericStream<T>, EqualsAndHashCode {
  /// {@template paging_slice_constructor}
  /// Creates a slice over the elements of [source].
  ///
  /// ### Parameters
  /// - [source]: the stream supplying this slice's elements; it is wrapped by
  ///   the inherited [StandardGenericStream] machinery.
  ///
  /// ### Notes
  /// Materializing the stream (for example through [getContent]) consumes it,
  /// so concrete subclasses normally read it once and cache the result.
  ///
  /// {@macro slice}
  /// {@endtemplate}
  Slice(super.source);

  /// {@template paging_slice_get_number}
  /// Returns the **zero-based number** of this slice in the dataset.
  ///
  /// Typically used in combination with [getSize] to compute offsets
  /// in queries or API calls.
  ///
  /// ### Returns
  /// The slice index; `0` for the first slice.
  ///
  /// ### Example
  /// ```dart
  /// final currentPage = slice.getNumber();
  /// print("Currently viewing slice number: $currentPage");
  /// ```
  /// {@endtemplate}
  int getNumber();

  /// {@template paging_slice_get_size}
  /// Returns the **maximum number of elements** that can be contained in this
  /// slice.
  ///
  /// This is typically equivalent to the page size configured in the underlying
  /// [Pageable] or [PageRequest]. It differs from [getNumberOfElements], which
  /// counts what is actually present.
  ///
  /// ### Returns
  /// The configured slice size.
  ///
  /// ### Example
  /// ```dart
  /// final pageSize = slice.getSize();
  /// print("Max elements per slice: $pageSize");
  /// ```
  /// {@endtemplate}
  int getSize();

  /// {@template paging_slice_get_number_of_elements}
  /// Returns the **number of elements actually contained** in this slice.
  ///
  /// Can be smaller than [getSize] for the last slice of a dataset.
  ///
  /// ### Returns
  /// The length of [getContent].
  ///
  /// ### Example
  /// ```dart
  /// print("Number of elements in this slice: ${slice.getNumberOfElements()}");
  /// ```
  /// {@endtemplate}
  int getNumberOfElements();

  /// {@template paging_slice_get_content}
  /// Returns the list of items contained in this slice.
  ///
  /// ### Returns
  /// The content; concrete implementations normally return an unmodifiable
  /// list. Modifying it may break internal invariants.
  ///
  /// ### Example
  /// ```dart
  /// final users = slice.getContent();
  /// users.forEach((user) => print(user.username));
  /// ```
  /// {@endtemplate}
  List<T> getContent();

  /// {@template paging_slice_has_content}
  /// Returns `true` if this slice contains **any elements**.
  ///
  /// Useful for short-circuiting operations when a slice may be empty.
  ///
  /// ### Returns
  /// `true` when [getNumberOfElements] is greater than `0`.
  ///
  /// ### Example
  /// ```dart
  /// if (slice.hasContent()) {
  ///   print("Slice contains ${slice.getNumberOfElements()} items");
  /// } else {
  ///   print("Slice is empty");
  /// }
  /// ```
  /// {@endtemplate}
  bool hasContent();

  /// {@template paging_slice_get_sort}
  /// Returns the [Sort] configuration applied to this slice.
  ///
  /// This can be used to generate subsequent queries or maintain consistent
  /// ordering.
  ///
  /// ### Returns
  /// The sort, or [Sort.UNSORTED] when none was applied.
  ///
  /// ### Example
  /// ```dart
  /// final sort = slice.getSort();
  /// print("Sorting applied: $sort");
  /// ```
  /// {@endtemplate}
  Sort getSort();

  /// {@template paging_slice_is_first}
  /// Returns `true` if this slice is the first slice in the dataset.
  ///
  /// ### Returns
  /// `true` when there is no previous slice (number `0`).
  ///
  /// ### Example
  /// ```dart
  /// if (slice.isFirst()) print("Currently at the first slice");
  /// ```
  /// {@endtemplate}
  bool isFirst();

  /// {@template paging_slice_is_last}
  /// Returns `true` if this slice is the last slice in the dataset.
  ///
  /// Determining this may require knowledge of total elements in the dataset,
  /// which a plain slice does not carry; implementations typically derive it
  /// from [hasNext].
  ///
  /// ### Returns
  /// `true` when there is no next slice.
  ///
  /// ### Example
  /// ```dart
  /// if (slice.isLast()) print("Currently at the last slice");
  /// ```
  /// {@endtemplate}
  bool isLast();

  /// {@template paging_slice_has_next}
  /// Returns `true` if there exists a subsequent slice after this one.
  ///
  /// Useful for generating "Next" navigation links or deciding whether
  /// to request more data from the repository.
  ///
  /// ### Returns
  /// `true` when more data may follow.
  ///
  /// ### Example
  /// ```dart
  /// if (slice.hasNext()) fetchNextSlice(slice.nextPageable());
  /// ```
  /// {@endtemplate}
  bool hasNext();

  /// {@template paging_slice_has_previous}
  /// Returns `true` if there exists a preceding slice before this one.
  ///
  /// ### Returns
  /// `true` when the slice number is greater than `0`.
  ///
  /// ### Example
  /// ```dart
  /// if (slice.hasPrevious()) fetchPreviousSlice(slice.previousPageable());
  /// ```
  /// {@endtemplate}
  bool hasPrevious();

  /// {@template paging_slice_get_pageable}
  /// Returns a [Pageable] representing the current slice.
  ///
  /// The default implementation builds a [PageRequest] from [getNumber],
  /// [getSize] and [getSort]. Useful when converting slices to pageable
  /// requests for repository queries.
  ///
  /// ### Returns
  /// A paged request for this slice's position.
  ///
  /// ### Example
  /// ```dart
  /// final currentPageable = slice.getPageable();
  /// print(currentPageable.getPageNumber());
  /// ```
  /// {@endtemplate}
  Pageable getPageable() => PageRequest(getNumber(), getSize(), getSort());

  /// {@template paging_slice_next_pageable}
  /// Returns a [Pageable] representing the next slice.
  ///
  /// ### Returns
  /// The request for the following slice. Calling this when [hasNext] is
  /// `false` may result in an empty slice in the next query.
  ///
  /// ### Example
  /// ```dart
  /// final nextPageable = slice.nextPageable();
  /// ```
  /// {@endtemplate}
  Pageable nextPageable();

  /// {@template paging_slice_previous_pageable}
  /// Returns a [Pageable] representing the previous slice.
  ///
  /// ### Returns
  /// The request for the preceding slice. Calling this when [hasPrevious] is
  /// `false` should return the first slice.
  ///
  /// ### Example
  /// ```dart
  /// final previousPageable = slice.previousPageable();
  /// ```
  /// {@endtemplate}
  Pageable previousPageable();

  /// {@template paging_slice_next_or_last_pageable}
  /// Returns the next [Pageable] if [hasNext] is `true`, otherwise the current
  /// [Pageable].
  ///
  /// Convenient for safe navigation without checking [hasNext].
  ///
  /// ### Returns
  /// [nextPageable] or [getPageable].
  ///
  /// ### Example
  /// ```dart
  /// final nextOrCurrent = slice.nextOrLastPageable();
  /// ```
  /// {@endtemplate}
  Pageable nextOrLastPageable() => hasNext() ? nextPageable() : getPageable();

  /// {@template paging_slice_previous_or_first_pageable}
  /// Returns the previous [Pageable] if [hasPrevious] is `true`, otherwise the
  /// current [Pageable].
  ///
  /// Convenient for safe navigation without checking [hasPrevious].
  ///
  /// ### Returns
  /// [previousPageable] or [getPageable].
  ///
  /// ### Example
  /// ```dart
  /// final previousOrCurrent = slice.previousOrFirstPageable();
  /// ```
  /// {@endtemplate}
  Pageable previousOrFirstPageable() => hasPrevious() ? previousPageable() : getPageable();

  @override
  Slice<U> map<U>(U Function(T item) mapper);
}