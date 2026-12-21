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

/// {@template sort_direction}
/// The direction in which results are sorted.
///
/// Used by [SortOrder], and therefore by [Sort] and repository paging
/// requests. The two values map to SQL `ASC`/`DESC`.
///
/// ### See Also
/// - [SortOrder]
/// - [Sort]
/// {@endtemplate}
enum SortDirection {
  /// {@template paging_sort_direction_asc}
  /// Sort values from smallest to largest (A to Z, 0 to 9).
  ///
  /// Rendered as `ASC` in SQL and is the default direction of [SortOrder].
  /// {@endtemplate}
  ASC,

  /// {@template paging_sort_direction_desc}
  /// Sort values from largest to smallest (Z to A, 9 to 0).
  ///
  /// Rendered as `DESC` in SQL.
  /// {@endtemplate}
  DESC;

  /// {@template paging_sort_direction_is_ascending}
  /// Returns `true` if this direction is ascending.
  ///
  /// ### Returns
  /// `true` for [ASC], `false` for [DESC].
  /// {@endtemplate}
  bool isAscending() => equals(ASC);

  /// {@template paging_sort_direction_is_descending}
  /// Returns `true` if this direction is descending.
  ///
  /// ### Returns
  /// `true` for [DESC], `false` for [ASC].
  /// {@endtemplate}
  bool isDescending() => equals(DESC);

  /// {@template paging_sort_direction_from_string}
  /// Parses a string into a [SortDirection].
  ///
  /// ### Parameters
  /// - [value]: `asc` or `desc`, in any case.
  ///
  /// ### Returns
  /// The matching direction.
  ///
  /// ### Throws
  /// [IllegalStateException] for any other value.
  /// {@endtemplate}
  static SortDirection fromString(String value) {
    return switch (value.toUpperCase()) {
      "ASC" => ASC,
      "DESC" => DESC,
      _ => throw IllegalStateException("Unknown value passed. Value must either be 'desc' or 'asc'."),
    };
  }
}

/// {@template sort_order}
/// One sorting instruction: a property, a direction and a case flag.
///
/// It is the element of [Sort] and the unit a SQL `ORDER BY` item or a document
/// sort entry is built from.
///
/// ### Contract and invariants
/// - The property is non-empty. This is an `assert`, so it is enforced only in
///   debug builds.
/// - The direction defaults to [DEFAULT_DIRECTION] and is never null.
/// - `ignoreCase` defaults to `false`.
/// - Orders are immutable: every modifier returns a new instance.
///
/// ### Usage Example
/// ```dart
/// // Basic ascending order
/// final order = SortOrder('username');
///
/// // Descending order
/// final descending = SortOrder.desc('createdAt');
///
/// // Case-insensitive ordering
/// final insensitive = SortOrder('email', ignoreCase: true);
/// ```
/// {@endtemplate}
final class SortOrder with EqualsAndHashCode {
  /// {@template paging_sort_order_class}
  /// Reflective class descriptor for [SortOrder].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<SortOrder> CLASS = Class<SortOrder>(null, PackageNames.DATA);

  /// {@template paging_sort_order_default_direction}
  /// The default direction used when none is provided: ascending.
  ///
  /// It is the fallback of the constructor and of [reverse] when the current
  /// direction is descending.
  /// {@endtemplate}
  static final SortDirection DEFAULT_DIRECTION = SortDirection.ASC;

  /// {@template paging_sort_order_direction}
  /// The sorting direction (ascending or descending).
  ///
  /// It is never `null`; the constructor substitutes [DEFAULT_DIRECTION]. It is
  /// exposed by [getDirection] and tested by [isAscending] and [isDescending].
  /// {@endtemplate}
  final SortDirection direction;

  /// {@template paging_sort_order_property}
  /// The property (field) name to be sorted by.
  ///
  /// It is a Dart property name, which the dialect later resolves to a column
  /// or document field. It is non-empty (asserted in debug builds) and is
  /// exposed by [getProperty].
  /// {@endtemplate}
  final String property;

  /// {@template paging_sort_order_ignore_case}
  /// Whether sorting should be case-insensitive.
  ///
  /// It is a hint the dialect may honor for text columns. It defaults to
  /// `false` and is exposed by [isIgnoreCase].
  /// {@endtemplate}
  final bool ignoreCase;

  /// {@template paging_sort_order_constructor}
  /// Creates a sorting instruction.
  ///
  /// ### Parameters
  /// - [property]: the field to sort by; must not be empty.
  /// - [direction]: ascending by default.
  /// - [ignoreCase]: `false` by default.
  ///
  /// ### Throws
  /// An [AssertionError] in debug builds when [property] is empty.
  ///
  /// {@macro sort_order}
  /// {@endtemplate}
  SortOrder(this.property, {SortDirection? direction, bool? ignoreCase})
    : direction = direction ?? DEFAULT_DIRECTION,
      ignoreCase = ignoreCase ?? false,
      assert(property.isNotEmpty, "Property cannot be empty");

  /// {@template paging_sort_order_by}
  /// Creates a new ascending order for [property].
  ///
  /// Same as [asc]; the shorter name reads better in fluent code.
  ///
  /// ### Parameters
  /// - [property]: the field to sort by.
  ///
  /// ### Returns
  /// An ascending [SortOrder].
  /// {@endtemplate}
  static SortOrder by(String property) => SortOrder(property);

  /// {@template paging_sort_order_asc}
  /// Creates an ascending sort order for [property].
  ///
  /// ### Parameters
  /// - [property]: the field to sort by.
  ///
  /// ### Returns
  /// An order using [DEFAULT_DIRECTION] (`ASC`).
  /// {@endtemplate}
  static SortOrder asc(String property) => SortOrder(property, direction: DEFAULT_DIRECTION);

  /// {@template paging_sort_order_desc}
  /// Creates a descending sort order for [property].
  ///
  /// ### Parameters
  /// - [property]: the field to sort by.
  ///
  /// ### Returns
  /// An order using [SortDirection.DESC].
  /// {@endtemplate}
  static SortOrder desc(String property) => SortOrder(property, direction: SortDirection.DESC);

  /// {@template paging_sort_order_get_direction}
  /// Returns the sorting direction.
  ///
  /// ### Returns
  /// The direction supplied at construction or the default.
  /// {@endtemplate}
  SortDirection getDirection() => direction;

  /// {@template paging_sort_order_get_property}
  /// Returns the property (field) name to sort by.
  ///
  /// ### Returns
  /// The property supplied at construction.
  /// {@endtemplate}
  String getProperty() => property;

  /// {@template paging_sort_order_is_ignore_case}
  /// Returns whether sorting is case-insensitive.
  ///
  /// ### Returns
  /// The flag supplied at construction, `false` by default.
  /// {@endtemplate}
  bool isIgnoreCase() => ignoreCase;

  /// {@template paging_sort_order_is_ascending}
  /// Returns `true` if this order sorts in ascending direction.
  ///
  /// ### Returns
  /// Whether [direction] is `ASC`.
  /// {@endtemplate}
  bool isAscending() => direction.isAscending();

  /// {@template paging_sort_order_is_descending}
  /// Returns `true` if this order sorts in descending direction.
  ///
  /// ### Returns
  /// Whether [direction] is `DESC`.
  /// {@endtemplate}
  bool isDescending() => direction.isDescending();

  /// {@template paging_sort_order_with_direction}
  /// Returns a copy of this order with [direction].
  ///
  /// ### Parameters
  /// - [direction]: the new direction.
  ///
  /// ### Returns
  /// A new order; this instance is unchanged.
  /// {@endtemplate}
  SortOrder withDirection(SortDirection direction) => copyWith(direction: direction);

  /// {@template paging_sort_order_reverse}
  /// Reverses the sort direction.
  ///
  /// An ascending order becomes [SortDirection.DESC]; a descending one becomes
  /// [DEFAULT_DIRECTION] (ascending).
  ///
  /// ### Returns
  /// A new order with the opposite direction.
  /// {@endtemplate}
  SortOrder reverse() => withDirection(direction.isAscending() ? SortDirection.DESC : DEFAULT_DIRECTION);

  /// {@template paging_sort_order_with_property}
  /// Returns a copy of this order with [property].
  ///
  /// ### Parameters
  /// - [property]: the new property name; must not be empty.
  ///
  /// ### Returns
  /// A new order; this instance is unchanged.
  /// {@endtemplate}
  SortOrder withProperty(String property) => copyWith(property: property);

  /// {@template paging_sort_order_with_ignore_case}
  /// Returns a copy of this order with case-insensitive sorting enabled.
  ///
  /// ### Returns
  /// A new order with `ignoreCase` set to `true`.
  ///
  /// ### Notes
  /// There is no counterpart to disable it again; use [copyWith] with
  /// `ignoreCase: false`.
  /// {@endtemplate}
  SortOrder withIgnoreCase() => copyWith(ignoreCase: true);

  /// {@template paging_sort_order_with_properties}
  /// Creates a new [Sort] using this order's direction and [properties].
  ///
  /// ### Parameters
  /// - [properties]: the property names to sort by; must not be empty.
  ///
  /// ### Returns
  /// A [Sort] with one ascending or descending order per property.
  ///
  /// ### Notes
  /// This order's [ignoreCase] flag is not carried over - only the direction
  /// is applied to each property.
  /// {@endtemplate}
  Sort withProperties(List<String> properties) => Sort.withDirection(direction, properties);

  /// {@template paging_sort_order_copy_with}
  /// Creates a new [SortOrder] with the optionally overridden values.
  ///
  /// ### Parameters
  /// - [direction]: replaces the current direction when non-null.
  /// - [property]: replaces the current property when non-null.
  /// - [ignoreCase]: replaces the current flag when non-null.
  ///
  /// ### Returns
  /// A new order. Because `null` means "keep", you cannot clear
  /// [ignoreCase] to `null`, but you can pass `false`.
  /// {@endtemplate}
  SortOrder copyWith({SortDirection? direction, String? property, bool? ignoreCase}) {
    return SortOrder(
      property ?? this.property,
      direction: direction ?? this.direction,
      ignoreCase: ignoreCase ?? this.ignoreCase,
    );
  }

  @override
  List<Object?> equalizedProperties() => [direction, property, ignoreCase];

  @override
  String toString() => "SortOrder(property: $property, direction: $direction, ignoreCase: $ignoreCase)";
}

/// {@template sort}
/// An ordered list of sorting instructions, each a [SortOrder].
///
/// The order of the list is significant: the first [SortOrder] is the primary
/// key, the second breaks its ties, and so on. A [Sort] is attached to paging
/// requests and query criteria, where the dialect renders it as an `ORDER BY`
/// clause or a document sort document.
///
/// ### Contract and invariants
/// - An empty sort means "no ordering", represented by [UNSORTED].
/// - Modifiers ([and], [reverse], [ascending], [descending]) return new
///   instances; they do not mutate this one.
/// - [and] concatenates and keeps duplicates.
/// - Equality is based on the contained orders.
///
/// ### Usage Example
/// ```dart
/// final s1 = Sort.by([SortOrder.asc('username')]);
/// final s2 = Sort.withDirection(SortDirection.DESC, ['createdAt', 'id']);
/// final merged = s1.and(s2);
/// ```
/// {@endtemplate}
final class Sort extends StandardGenericStream<SortOrder> with EqualsAndHashCode implements GenericStream<SortOrder> {
  /// {@template paging_sort_class}
  /// Reflective class descriptor for [Sort].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<Sort> CLASS = Class<Sort>(null, PackageNames.DATA);

  /// {@template paging_sort_unsorted}
  /// A singleton representing the absence of sorting.
  ///
  /// [by] returns it for an empty list, and [isSorted] is false for it. Do not
  /// treat it as distinct from any other empty sort: equality is by orders.
  /// {@endtemplate}
  static final Sort UNSORTED = Sort(const []);

  /// {@template paging_sort_constructor}
  /// Creates a sort from a stream of [SortOrder]s.
  ///
  /// ### Parameters
  /// - [source]: the orders, in priority order; the first is the primary key.
  ///
  /// ### Notes
  /// The stream is consumed by operations such as [toList]; prefer [by] when
  /// you already have a list.
  ///
  /// {@macro sort}
  /// {@endtemplate}
  Sort(super.source);

  /// {@template paging_sort_with_direction}
  /// Creates a [Sort] using property names and a shared [direction].
  ///
  /// ### Parameters
  /// - [direction]: applied to every property.
  /// - [properties]: at least one property name (an `assert`, so debug-only).
  ///
  /// ### Throws
  /// An [AssertionError] in debug builds when [properties] is empty.
  /// {@endtemplate}
  Sort.withDirection(SortDirection direction, List<String> properties)
    : assert(properties.isNotEmpty, "You must provide atleast, one property"),
      super(properties.map((property) => SortOrder(property, direction: direction)));

  /// {@template paging_sort_by}
  /// Creates a new [Sort] from [orders].
  ///
  /// ### Parameters
  /// - [orders]: the orders, in priority order.
  ///
  /// ### Returns
  /// [UNSORTED] when [orders] is empty, otherwise a sort over a copy of it.
  /// {@endtemplate}
  static Sort by(List<SortOrder> orders) => orders.isEmpty ? UNSORTED : Sort(orders);

  /// {@template paging_sort_with_direction_internal}
  /// Applies [direction] to every existing order.
  ///
  /// Private helper shared by [descending] and [ascending]. It materializes the
  /// orders, rebuilds each with the new direction, and delegates to [by].
  ///
  /// ### Parameters
  /// - [direction]: the direction to force on every order.
  ///
  /// ### Returns
  /// A new sort, or [UNSORTED] when there are no orders.
  /// {@endtemplate}
  Sort _withDirection(SortDirection direction) {
    final orders = toList();
    final newList = <SortOrder>[];

    for (final order in orders) {
      newList.add(order.withDirection(direction));
    }

    return Sort.by(newList);
  }

  /// {@template paging_sort_descending}
  /// Returns a copy of this [Sort] with all orders set to **descending**.
  ///
  /// ### Returns
  /// A new sort, or [UNSORTED] when this one is empty.
  /// {@endtemplate}
  Sort descending() => _withDirection(SortDirection.DESC);

  /// {@template paging_sort_ascending}
  /// Returns a copy of this [Sort] with all orders set to **ascending**.
  ///
  /// ### Returns
  /// A new sort, or [UNSORTED] when this one is empty.
  /// {@endtemplate}
  Sort ascending() => _withDirection(SortDirection.ASC);

  /// {@template paging_sort_is_sorted}
  /// Returns `true` if this sort contains at least one [SortOrder].
  ///
  /// ### Returns
  /// The opposite of [isEmpty].
  /// {@endtemplate}
  bool isSorted() => toList().isNotEmpty;

  /// {@template paging_sort_is_empty}
  /// Returns `true` if this sort contains no orders.
  ///
  /// ### Returns
  /// `true` for [UNSORTED] and for any sort built from an empty list.
  /// {@endtemplate}
  bool isEmpty() => toList().isEmpty;

  /// {@template paging_sort_and}
  /// Combines this sort with another [sort].
  ///
  /// ### Parameters
  /// - [sort]: appended after this sort's orders.
  ///
  /// ### Returns
  /// A new sort containing both lists in order. Duplicates are kept. If both
  /// are empty, the result is [UNSORTED].
  /// {@endtemplate}
  Sort and(Sort sort) {
    final current = toList();
    for (final order in sort.toList()) {
      current.add(order);
    }

    return Sort.by(current);
  }

  /// {@template paging_sort_reverse}
  /// Produces a new [Sort] where each [SortOrder] has its direction reversed.
  ///
  /// ### Parameters
  /// - [sort]: the sort to reverse; defaults to this one.
  ///
  /// ### Returns
  /// A new sort with every order reversed, or [UNSORTED] when the target is
  /// empty.
  /// {@endtemplate}
  Sort reverse([Sort? sort]) {
    final target = sort ?? this;
    final reversed = <SortOrder>[];
    for (final order in target.toList()) {
      reversed.add(order.reverse());
    }

    return Sort.by(reversed);
  }

  /// {@template paging_sort_get_for}
  /// Retrieves the [SortOrder] associated with [property].
  ///
  /// Matching is exact and case-sensitive, and the first match wins.
  ///
  /// ### Parameters
  /// - [property]: the field name to look up.
  ///
  /// ### Returns
  /// The matching order, or `null` if none exists.
  /// {@endtemplate}
  SortOrder? getFor(String property) => toList().find((order) => order.getProperty().equals(property));

  @override
  List<Object?> equalizedProperties() => [toList()];

  @override
  String toString() {
    if (isEmpty()) {
      return "Sort(UNSORTED)";
    }
    return "Sort(${toList()})";
  }
}