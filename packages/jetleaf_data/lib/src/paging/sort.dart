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
  /// Sort values from smallest to largest (A to Z, 0 to 9).
  ///
  /// Rendered as `ASC`.
  ASC,

  /// Sort values from largest to smallest (Z to A, 9 to 0).
  ///
  /// Rendered as `DESC`.
  DESC;

  /// Returns `true` if this direction is ascending.
  ///
  /// ### Returns
  /// `true` for [ASC], `false` for [DESC].
  bool isAscending() => equals(ASC);

  /// Returns `true` if this direction is descending.
  ///
  /// ### Returns
  /// `true` for [DESC], `false` for [ASC].
  bool isDescending() => equals(DESC);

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
  /// Reflective class descriptor for [SortOrder].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<SortOrder> CLASS = Class<SortOrder>(null, PackageNames.DATA);

  /// The default direction used when none is provided: ascending.
  ///
  /// It is the fallback of the constructor and of [reverse] when the current
  /// direction is descending.
  static final SortDirection DEFAULT_DIRECTION = SortDirection.ASC;

  /// The sorting direction (ascending or descending).
  final SortDirection direction;

  /// The property (field) name to be sorted by.
  ///
  /// It is a Dart property name, which the dialect later resolves to a column
  /// or document field.
  final String property;

  /// Whether sorting should be case-insensitive.
  ///
  /// It is a hint the dialect may honor for text columns.
  final bool ignoreCase;

  /// Creates a sorting instruction.
  ///
  /// ### Parameters
  /// - [property]: the field to sort by; must not be empty.
  /// - [direction]: ascending by default.
  /// - [ignoreCase]: `false` by default.
  ///
  /// {@macro sort_order}
  SortOrder(this.property, {SortDirection? direction, bool? ignoreCase})
    : direction = direction ?? DEFAULT_DIRECTION,
      ignoreCase = ignoreCase ?? false,
      assert(property.isNotEmpty, "Property cannot be empty");

  /// Creates a new ascending order for the given [property].
  ///
  /// Same as [asc]; the shorter name reads better in fluent code.
  static SortOrder by(String property) => SortOrder(property);

  /// Creates an ascending sort order for [property].
  static SortOrder asc(String property) => SortOrder(property, direction: DEFAULT_DIRECTION);

  /// Creates a descending sort order for [property].
  static SortOrder desc(String property) => SortOrder(property, direction: SortDirection.DESC);

  /// Returns the sorting direction.
  ///
  /// ### Returns
  /// The direction supplied at construction or the default.
  SortDirection getDirection() => direction;

  /// Returns the property (field) name to sort by.
  ///
  /// ### Returns
  /// The property supplied at construction.
  String getProperty() => property;

  /// Returns whether sorting is case-insensitive.
  ///
  /// ### Returns
  /// The flag supplied at construction, `false` by default.
  bool isIgnoreCase() => ignoreCase;

  /// Returns `true` if this order sorts in ascending direction.
  ///
  /// ### Returns
  /// Whether [direction] is `ASC`.
  bool isAscending() => direction.isAscending();

  /// Returns `true` if this order sorts in descending direction.
  ///
  /// ### Returns
  /// Whether [direction] is `DESC`.
  bool isDescending() => direction.isDescending();

  /// Returns a copy of this order with the given [direction].
  ///
  /// ### Parameters
  /// - [direction]: the new direction.
  ///
  /// ### Returns
  /// A new order; this instance is unchanged.
  SortOrder withDirection(SortDirection direction) => copyWith(direction: direction);

  /// Reverses the sort direction.
  ///
  /// An ascending order becomes [SortDirection.DESC]; a descending one becomes
  /// [DEFAULT_DIRECTION] (ascending).
  ///
  /// ### Returns
  /// A new order with the opposite direction.
  SortOrder reverse() => withDirection(direction.isAscending() ? SortDirection.DESC : DEFAULT_DIRECTION);

  /// Returns a copy of this order with the given [property].
  ///
  /// ### Parameters
  /// - [property]: the new property name; must not be empty.
  SortOrder withProperty(String property) => copyWith(property: property);

  /// Returns a copy of this order with case-insensitive sorting enabled.
  ///
  /// There is no counterpart to disable it again; use [copyWith] with
  /// `ignoreCase: false`.
  SortOrder withIgnoreCase() => copyWith(ignoreCase: true);

  /// Creates a new [Sort] using this order's direction and [properties].
  ///
  /// This order's [ignoreCase] flag is not carried over - only the direction
  /// is applied to each property.
  ///
  /// ### Parameters
  /// - [properties]: the property names to sort by; must not be empty.
  ///
  /// ### Returns
  /// A [Sort] with one ascending or descending order per property.
  Sort withProperties(List<String> properties) => Sort.withDirection(direction, properties);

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
  /// Reflective class descriptor for [Sort].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<Sort> CLASS = Class<Sort>(null, PackageNames.DATA);

  /// A singleton representing the absence of sorting.
  ///
  /// [by] returns it for an empty list, and [isSorted] is false for it. Do not
  /// treat it as distinct from any other empty sort: equality is by orders.
  static final Sort UNSORTED = Sort(const []);

  /// Creates a sort from a stream of [SortOrder]s.
  ///
  /// ### Parameters
  /// - [source]: the orders, in priority order.
  ///
  /// {@macro sort}
  Sort(super.source);

  /// Creates a [Sort] using property names and a shared [direction].
  ///
  /// ### Parameters
  /// - [direction]: applied to every property.
  /// - [properties]: at least one property name (an `assert`, so debug-only).
  Sort.withDirection(SortDirection direction, List<String> properties)
    : assert(properties.isNotEmpty, "You must provide atleast, one property"),
      super(properties.map((property) => SortOrder(property, direction: direction)));

  /// Creates a new [Sort] from [orders].
  ///
  /// ### Parameters
  /// - [orders]: the orders, in priority order.
  ///
  /// ### Returns
  /// [UNSORTED] when [orders] is empty, otherwise a sort over a copy of it.
  static Sort by(List<SortOrder> orders) => orders.isEmpty ? UNSORTED : Sort(orders);

  /// Applies [direction] to every existing order.
  ///
  /// Returns [UNSORTED] when there are no orders.
  Sort _withDirection(SortDirection direction) {
    final orders = toList();
    final newList = <SortOrder>[];

    for (final order in orders) {
      newList.add(order.withDirection(direction));
    }

    return Sort.by(newList);
  }

  /// Returns a copy of this [Sort] with all orders set to **descending**.
  ///
  /// ### Returns
  /// A new sort, or [UNSORTED] when this one is empty.
  Sort descending() => _withDirection(SortDirection.DESC);

  /// Returns a copy of this [Sort] with all orders set to **ascending**.
  ///
  /// ### Returns
  /// A new sort, or [UNSORTED] when this one is empty.
  Sort ascending() => _withDirection(SortDirection.ASC);

  /// Returns `true` if this sort contains at least one [SortOrder].
  ///
  /// ### Returns
  /// The opposite of [isEmpty].
  bool isSorted() => toList().isNotEmpty;

  /// Returns `true` if this sort contains no orders.
  ///
  /// ### Returns
  /// `true` for [UNSORTED] and for any sort built from an empty list.
  bool isEmpty() => toList().isEmpty;

  /// Combines this sort with another [sort].
  ///
  /// ### Parameters
  /// - [sort]: appended after this sort's orders.
  ///
  /// ### Returns
  /// A new sort containing both lists in order. Duplicates are kept. If both
  /// are empty, the result is [UNSORTED].
  Sort and(Sort sort) {
    final current = toList();
    for (final order in sort.toList()) {
      current.add(order);
    }

    return Sort.by(current);
  }

  /// Produces a new [Sort] where each [SortOrder] has its direction reversed.
  ///
  /// ### Parameters
  /// - [sort]: the sort to reverse; defaults to this one.
  ///
  /// ### Returns
  /// A new sort with every order reversed, or [UNSORTED] when the target is
  /// empty.
  Sort reverse([Sort? sort]) {
    final target = sort ?? this;
    final reversed = <SortOrder>[];
    for (final order in target.toList()) {
      reversed.add(order.reverse());
    }

    return Sort.by(reversed);
  }

  /// Retrieves the [SortOrder] associated with the given [property].
  ///
  /// Matching is exact and case-sensitive, and the first match wins.
  ///
  /// ### Returns
  /// The matching order, or `null` if none exists.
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