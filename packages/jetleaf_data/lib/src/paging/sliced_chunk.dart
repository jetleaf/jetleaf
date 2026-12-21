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

import 'dart:collection';

import 'package:jetleaf_core/lang.dart';

import './pageable.dart';
import './slice.dart';
import './sort.dart';

/// {@template sliced_chunk}
/// Concrete implementation of [Slice<T>] backed by a [Pageable] and a stream of elements.
///
/// [SlicedChunk] represents a **chunk of data** corresponding to a single slice/page.
/// It decorates a [GenericStream] of elements with pagination metadata and sorting
/// information from a [Pageable].
///
/// Unlike [Slice], which is purely abstract, [SlicedChunk] provides default
/// implementations for most navigation and content-related methods.
///
/// ### Usage Example
/// ```dart
/// final pageRequest = PageRequest.of(0, 10, SortDirection.asc, ['name']);
/// final chunk = SlicedChunk(usersStream, pageRequest);
///
/// print(chunk.getNumber());           // 0
/// print(chunk.getSize());             // 10
/// print(chunk.getNumberOfElements()); // actual number of users in the stream
/// print(chunk.hasContent());          // true if stream is not empty
/// print(chunk.getContent());          // immutable list of users
/// print(chunk.getSort());             // Sort applied to this chunk
/// ```
/// {@endtemplate}
@Generic(SlicedChunk)
abstract class SlicedChunk<T> extends Slice<T> {
  /// {@template paging_sliced_chunk_pageable_field}
  /// The underlying pageable object containing page number, size, and sort.
  ///
  /// It is the single source of this chunk's metadata: position, size, sort and
  /// navigation are all derived from it, and it is the only component of the
  /// chunk's equality state.
  /// {@endtemplate}
  final Pageable _pageable;

  /// {@template paging_sliced_chunk_constructor}
  /// Creates a slice over [source] with the metadata from [_pageable].
  ///
  /// ### Parameters
  /// - [source]: the stream of elements representing the chunk content.
  /// - [_pageable]: provides pagination metadata and sorting.
  ///
  /// ### Notes
  /// The stream is materialized lazily by the accessing methods, so the same
  /// chunk should not wrap a single-subscription stream that is read twice.
  ///
  /// {@macro sliced_chunk}
  /// {@endtemplate}
  SlicedChunk(super.source, this._pageable);

  @override
  int getNumber() => _pageable.isPaged() ? _pageable.getPageNumber() : 0;

  @override
  int getSize() => _pageable.isPaged() ? _pageable.getPageSize() : toList().length;

  @override
  int getNumberOfElements() => toList().length;

  @override
  bool hasPrevious() => getNumber() > 0;

  @override
  bool isFirst() => !hasPrevious();

  @override
  bool isLast() => !hasNext();

  @override
  bool hasContent() => toList().isNotEmpty;

  @override
  List<T> getContent() => UnmodifiableListView(toList());

  @override
  Sort getSort() => _pageable.getSort();

  @override
  Pageable getPageable() => _pageable;

  @override
  Pageable nextPageable() => hasNext() ? _pageable.getNext() : Pageable.unpaged();

  @override
  Pageable previousPageable() => hasPrevious() ? _pageable.getPreviousOrFirst() : Pageable.unpaged();

  /// {@template paging_sliced_chunk_is_empty}
  /// Returns `true` if this chunk contains no elements.
  ///
  /// It checks [getNumberOfElements], the actual content length, not
  /// [getSize], which is the requested page size for a paged request. An
  /// empty page of size 10 is therefore empty.
  ///
  /// ### Returns
  /// `true` when there is no content.
  ///
  /// ### Example
  /// ```dart
  /// if (page.isEmpty()) {
  ///   print('No items on this page');
  /// }
  /// ```
  /// {@endtemplate}
  bool isEmpty() => getNumberOfElements() == 0;

  /// {@template paging_sliced_chunk_is_not_empty}
  /// Returns `true` if this page contains one or more elements.
  ///
  /// This is the inverse of [isEmpty].
  ///
  /// ### Returns
  /// `true` when the size is greater than zero.
  ///
  /// ### Example
  /// ```dart
  /// if (page.isNotEmpty()) {
  ///   print('There are items on this page');
  /// }
  /// ```
  /// {@endtemplate}
  bool isNotEmpty() => !isEmpty();

  /// {@template paging_sliced_chunk_convert}
  /// Converts each element in this chunk using [converter].
  ///
  /// This is the primitive that [Slice] mapping builds on; it materializes the
  /// chunk once and maps the resulting list. It must not call `map`, because
  /// `SimplePage.map` is itself implemented in terms of `convert`.
  ///
  /// ### Parameters
  /// - [converter]: turns an element of type [T] into one of type [U].
  ///
  /// ### Returns
  /// A fixed-length `List<U>` of the transformed elements.
  ///
  /// ### Example
  /// ```dart
  /// final ids = chunk.convert((user) => user.id);
  /// ```
  /// {@endtemplate}
  List<U> convert<U>(U Function(T item) converter) => toList().map(converter).toList(growable: false);

  @override
  List<Object?> equalizedProperties() => [_pageable];
}

/// {@template paging_simple_slice}
/// Minimal [SlicedChunk] for callers that know their content and whether more
/// data exists, without a dataset-wide count.
///
/// A [Page] needs a total element count to answer [Page.getTotalPages] and
/// [SlicedChunk.hasNext]; a slice only needs to know whether the next page
/// exists. Repository query methods returning a slice use this when they fetch
/// one extra row to detect that next page.
///
/// ### See Also
/// - [SlicedChunk]
/// - [SimplePage]
/// {@endtemplate}
final class SimpleSlice<T> extends SlicedChunk<T> {
  /// {@template paging_simple_slice_has_next}
  /// Whether a following slice exists.
  /// {@endtemplate}
  final bool _hasNext;

  /// {@template paging_simple_slice_constructor}
  /// Creates a slice from [source] content and [pageable] metadata.
  ///
  /// ### Parameters
  /// - [source]: the elements of this slice.
  /// - [pageable]: the request that produced them.
  /// - [hasNext]: whether a following slice exists.
  /// {@endtemplate}
  SimpleSlice(super.source, super._pageable, {required bool hasNext})
      : _hasNext = hasNext;

  @override
  bool hasNext() => _hasNext;

  @override
  Slice<U> map<U>(U Function(T item) mapper) =>
      SimpleSlice<U>(convert(mapper), getPageable(), hasNext: _hasNext);
}