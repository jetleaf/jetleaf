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
import './simple_page.dart';
import './sliced_chunk.dart';

/// {@template page}
/// A full page of a paginated result set.
///
/// A [Page] extends [SlicedChunk] (itself a [Slice]) and adds the dataset-wide
/// totals:
/// - [getTotalPages]: how many pages the whole result spans;
/// - [getTotalElements]: how many elements the whole result contains.
///
/// The inherited API gives the page's own content and position: [getContent],
/// [getNumber], [getSize], [getNumberOfElements], [getSort], [getPageable],
/// [hasNext], [hasPrevious], [isFirst] and [isLast].
///
/// ### Contract and invariants
/// - The totals describe the **whole dataset** matching the query, not this
///   page's content. `getTotalElements()` is not `getContent().length` unless
///   there is a single page.
/// - The content list is unmodifiable.
/// - For an unpaged request, [getSize] reports the number of content elements,
///   not a page size.
///
/// ### Usage Example
/// ```dart
/// final page = await repository.findPage(PageRequest.ofSize(20));
///
/// print(page.getNumber());        // current page number
/// print(page.getSize());          // page size
/// print(page.getTotalPages());    // total pages
/// print(page.getTotalElements()); // total elements
/// print(page.getContent());       // elements on this page
/// print(page.hasNext());          // true if there is a next page
/// ```
/// {@endtemplate}
@Generic(Page)
abstract class Page<T> extends SlicedChunk<T> {
  /// {@template paging_page_class}
  /// Reflective class descriptor for [Page].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// ### Notes
  /// It is the generic handle: the element type is not part of it, so
  /// `Page<int>` and `Page<String>` share `Page.CLASS`.
  /// {@endtemplate}
  static final Class<Page> CLASS = Class<Page>(null, PackageNames.DATA);

  /// {@template paging_page_constructor}
  /// Creates a page from [source] elements and [pageable] metadata.
  ///
  /// ### Parameters
  /// - [source]: the elements on this page.
  /// - [pageable]: the request that produced them (page number, size, sort).
  ///
  /// The content is materialized from the source; see [SlicedChunk] for how
  /// the position and navigation values are derived.
  ///
  /// {@macro page}
  /// {@endtemplate}
  Page(super.source, super.pageable);

  /// {@template paging_page_empty}
  /// Returns an empty page.
  ///
  /// Useful as a null-object result when a query matches nothing, so callers
  /// can keep using the page API without a null check.
  ///
  /// ### Parameters
  /// - [pageable]: optional metadata; defaults to [Pageable.unpaged].
  ///
  /// ### Returns
  /// A [SimplePage] with no content and zero total elements. Note that the
  /// concrete implementation reports **one** total page for an empty page,
  /// because it special-cases emptiness, so `hasNext()` is false.
  /// {@endtemplate}
  static Page<T> empty<T>([Pageable? pageable]) => SimplePage([], pageable ?? Pageable.unpaged());

  /// {@template paging_page_get_total_pages}
  /// Returns the total number of pages in the dataset.
  ///
  /// ### Returns
  /// A page count covering every matching element, derived from
  /// [getTotalElements] and the page size. It is `1` for an empty result in the
  /// default implementation, because an empty page is treated as one page.
  ///
  /// ### Notes
  /// The count describes the whole dataset, not the pages already visited; it
  /// is what navigation uses to decide whether a next page exists.
  /// {@endtemplate}
  int getTotalPages();

  /// {@template paging_page_get_total_elements}
  /// Returns the total number of elements across all pages.
  ///
  /// ### Returns
  /// The size of the whole result set, not just this page. It differs from
  /// [getNumberOfElements] whenever more than one page exists.
  /// {@endtemplate}
  int getTotalElements();

  @override
  Page<U> map<U>(U Function(T item) mapper);
}