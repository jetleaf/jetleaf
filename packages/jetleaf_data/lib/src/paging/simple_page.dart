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

import './page.dart';
import './pageable.dart';

/// {@template simple_page}
/// The concrete [Page] implementation: a page of elements plus a total count.
///
/// [SimplePage] stores the page content, the pagination metadata from
/// [Pageable], and the total number of elements across the dataset. It derives
/// total pages and the navigation helpers from them, and is what repositories
/// return for `findPage` and what [Page.empty] builds.
///
/// ### Total reconciliation
/// The constructor does not blindly trust [total]. When the request is paged,
/// the page has content, and the page's `offset + pageSize` exceeds [total],
/// the total is raised to `offset + source.length`. A page therefore never
/// reports a total smaller than the last element it contains. For an unpaged
/// request the supplied total is used unchanged.
///
/// ### Edge cases
/// - An empty page reports one total page, so `hasNext()` is false.
/// - For an unpaged request, [getSize] is the number of content elements.
///
/// ### Usage Example
/// ```dart
/// final pageRequest = PageRequest.ofSize(10);
/// final page = SimplePage(users, pageRequest, 35);
///
/// print(page.getTotalElements()); // 35
/// print(page.getTotalPages());    // 4
/// print(page.hasNext());          // true
/// print(page.getContent());       // list of users
///
/// // Mapping page content to another type
/// final idPage = page.map((user) => user.id);
/// print(idPage.getContent()); // List<int>
/// ```
/// {@endtemplate}
@Generic(SimplePage)
class SimplePage<T> extends Page<T> {
  /// Reflective class descriptor for [SimplePage].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<SimplePage> CLASS = Class<SimplePage>(null, PackageNames.DATA);

  /// The total number of elements in the dataset.
  ///
  /// It is dataset-wide, not the number of elements on this page, and it is
  /// the value reconciled by the constructor. `getTotalElements()` returns it.
  final int total;

  /// Constructs a [SimplePage] with the given [source] elements, [pageable]
  /// metadata, and optional [total] element count.
  ///
  /// ### Parameters
  /// - [source]: the elements on this page.
  /// - [pageable]: the request that produced them.
  /// - [total]: the dataset-wide count; defaults to `0`.
  ///
  /// ### Total reconciliation
  /// The stored total is:
  ///
  /// ```text
  /// (paged && source.isNotEmpty && offset + pageSize > total)
  ///     ? offset + source.length
  ///     : total
  /// ```
  ///
  /// so a non-empty page always extends the total to cover its last element.
  ///
  /// {@macro simple_page}
  SimplePage(super.source, super.pageable, [int total = 0])
      : total = pageable.optional()
          .filter((pg) => source.isNotEmpty)
          .filter((pg) => pg.getOffset().plus(pg.getPageSize()).isGreaterThan(total))
          .map((pg) => pg.getOffset().plus(source.length))
          .orElse(total);

  /// Creates a [SimplePage] over a complete list, marked as unpaged.
  ///
  /// Useful when you already have all the items and do not want pagination:
  /// the total is the list length and the page is [Pageable.unpaged].
  ///
  /// ### Parameters
  /// - [content]: the complete list.
  factory SimplePage.withContent(List<T> content) =>
      SimplePage(content, Pageable.unpaged(), content.length);

  @override
  int getTotalElements() => total;

  @override
  int getTotalPages() => isEmpty() ? 1 : total.divideBy(getSize()).ceil();

  @override
  bool hasNext() => getNumber() + 1 < getTotalPages();

  @override
  Page<U> map<U>(U Function(T item) mapper) => SimplePage(convert(mapper), getPageable(), total);
}