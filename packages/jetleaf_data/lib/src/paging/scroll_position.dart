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

/// {@template scroll_direction}
/// Represents the direction of a **scrolling action**, such as navigating
/// through paginated results, lists, or timeline-like structures.
///
/// ### Directions
/// - **[ScrollDirection.FORWARD]** → Moves toward later/next items
/// - **[ScrollDirection.BACKWARD]** → Moves toward earlier/previous items
/// {@endtemplate}
enum ScrollDirection {
  /// {@template paging_scroll_direction_forward}
  /// Scrolls **forward**, toward later elements in a list.
  ///
  /// It is the default direction of the initial keyset position and of
  /// [reverse] when the current direction is backward.
  /// {@endtemplate}
  FORWARD,

  /// {@template paging_scroll_direction_backward}
  /// Scrolls **backward**, toward earlier elements in a list.
  ///
  /// It is used when walking back over a data set that was already read.
  /// {@endtemplate}
  BACKWARD;

  /// {@template paging_scroll_direction_reverse}
  /// Returns the opposite scroll direction.
  ///
  /// `FORWARD` becomes `BACKWARD` and vice versa. Useful when a position is
  /// reused to walk back over the same data set.
  ///
  /// ### Returns
  /// The other enum value; never the same one.
  /// {@endtemplate}
  ScrollDirection reverse() => this == FORWARD ? BACKWARD : FORWARD;
}

/// {@template scroll_position}
/// Represents a **position in a scrollable or paginated collection**.
///
/// This abstract interface provides a common abstraction for different types
/// of scrolling strategies, including:
/// - **Key-set based scrolling** ([KeysetScrollPosition])
/// - **Offset-based scrolling** ([OffsetScrollPosition])
/// {@endtemplate}
abstract interface class ScrollPosition with EqualsAndHashCode {
  /// {@template paging_scroll_position_class}
  /// Reflective class descriptor for [ScrollPosition].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// ### Notes
  /// It identifies the interface, not a concrete strategy; keyset and offset
  /// positions both resolve to it through their `implements` clause.
  /// {@endtemplate}
  static final Class<ScrollPosition> CLASS = Class<ScrollPosition>(null, PackageNames.DATA);

  /// {@template paging_scroll_position_is_initial}
  /// Returns `true` if this scroll position is the **initial position**.
  ///
  /// The check is implementation-specific: a keyset position is initial when
  /// it has no keys, and an offset position when it is the `-1` sentinel.
  ///
  /// ### Returns
  /// `true` when no scrolling has happened yet.
  /// {@endtemplate}
  bool isInitial();

  /// {@template paging_scroll_position_keyset}
  /// Creates a **key-set scroll position at the initial position**.
  ///
  /// ### Returns
  /// The shared empty forward position.
  /// {@endtemplate}
  static KeysetScrollPosition keySet() => KeysetScrollPosition.initial();

  /// {@template paging_scroll_position_forward}
  /// Creates a **key-set scroll position moving forward** from [keys].
  ///
  /// ### Parameters
  /// - [keys]: the cursor values of the last seen element, keyed by column or
  ///   field name.
  ///
  /// ### Returns
  /// A forward position; the empty forward singleton when [keys] is empty.
  /// {@endtemplate}
  static KeysetScrollPosition forward(Map<String, Object> keys) => KeysetScrollPosition.of(ScrollDirection.FORWARD, keys);

  /// {@template paging_scroll_position_backward}
  /// Creates a **key-set scroll position moving backward** from [keys].
  ///
  /// ### Parameters
  /// - [keys]: the cursor values of the last seen element, keyed by column or
  ///   field name.
  ///
  /// ### Returns
  /// A backward position; the empty backward singleton when [keys] is empty.
  /// {@endtemplate}
  static KeysetScrollPosition backward(Map<String, Object> keys) => KeysetScrollPosition.of(ScrollDirection.BACKWARD, keys);

  /// {@template paging_scroll_position_offset}
  /// Creates an **offset-based scroll position** at [offset].
  ///
  /// ### Parameters
  /// - [offset]: a non-negative index, or `null` for the initial position.
  ///
  /// ### Returns
  /// The initial position when [offset] is null, otherwise an offset position.
  /// A non-null offset must be non-negative; the check is an assert.
  /// {@endtemplate}
  static OffsetScrollPosition offSet([int? offset]) {
    if (offset == null) {
      return OffsetScrollPosition.initial();
    }

    return OffsetScrollPosition.of(offset);
  }
}

/// {@template key_set_scroll_position}
/// Represents a **key-set (cursor-based) scroll position** in a collection.
///
/// Each instance contains:
/// - a map of `keys` representing the current cursor position
/// - a `direction` indicating whether the scroll is **forward** or **backward**
///
/// This class is used in **cursor-based pagination** or any context where
/// navigating a dataset relies on the last known key values rather than an offset.
/// {@endtemplate}
final class KeysetScrollPosition with EqualsAndHashCode implements ScrollPosition {
  /// {@template paging_keyset_scroll_position_class}
  /// Reflective class descriptor for [KeysetScrollPosition].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<KeysetScrollPosition> CLASS = Class<KeysetScrollPosition>(null, PackageNames.DATA);

  /// {@template paging_keyset_scroll_position_empty_forward}
  /// Singleton representing an empty forward scroll position.
  ///
  /// It is the initial position and the result of [of] with empty keys
  /// scrolling forward. Because it is shared, compare positions by equality,
  /// not identity.
  /// {@endtemplate}
  static final KeysetScrollPosition EMPTY_FORWARD = KeysetScrollPosition(ScrollDirection.FORWARD, {});

  /// {@template paging_keyset_scroll_position_empty_backward}
  /// Singleton representing an empty backward scroll position.
  ///
  /// Returned by [of] with empty keys scrolling backward.
  /// {@endtemplate}
  static final KeysetScrollPosition EMPTY_BACKWARD = KeysetScrollPosition(ScrollDirection.BACKWARD, {});

  /// {@template paging_keyset_scroll_position_keys}
  /// The cursor keys representing the current scroll position.
  ///
  /// Each entry is a column or field name and the value of the last seen
  /// element in that order. The map is unmodifiable when created through [of];
  /// the public constructor stores it as given.
  ///
  /// ### Notes
  /// An empty map means the initial position ([isInitial] is `true`).
  /// {@endtemplate}
  final Map<String, Object> keys;

  /// {@template paging_keyset_scroll_position_direction}
  /// The direction of the scroll.
  ///
  /// It decides whether the next query walks forward or backward; it is
  /// exposed by [getDirection] and flipped by [reverse].
  /// {@endtemplate}
  final ScrollDirection direction;

  /// {@template paging_keyset_scroll_position_constructor}
  /// Creates a position with a direction and cursor keys.
  ///
  /// ### Parameters
  /// - [direction]: forward or backward.
  /// - [keys]: the cursor values, stored as given (not copied or wrapped).
  ///
  /// ### Notes
  /// Prefer [of]: it returns the empty singletons and an unmodifiable key map.
  ///
  /// {@macro key_set_scroll_position}
  /// {@endtemplate}
  KeysetScrollPosition(this.direction, this.keys);

  /// {@template paging_keyset_scroll_position_initial}
  /// Returns the **initial forward scroll position**.
  ///
  /// ### Returns
  /// [EMPTY_FORWARD], the shared empty forward instance.
  /// {@endtemplate}
  static KeysetScrollPosition initial() => EMPTY_FORWARD;

  /// {@template paging_keyset_scroll_position_of}
  /// Creates a [KeysetScrollPosition] from [direction] and [keys].
  ///
  /// ### Parameters
  /// - [direction]: forward or backward.
  /// - [keys]: the cursor values.
  ///
  /// ### Returns
  /// The matching empty singleton when [keys] is empty; otherwise a position
  /// whose key map is an unmodifiable view of [keys].
  ///
  /// ### Notes
  /// The view reflects later changes to the backing map, so pass a map you do
  /// not intend to mutate.
  /// {@endtemplate}
  static KeysetScrollPosition of(ScrollDirection direction, Map<String, Object> keys) {
    if (keys.isEmpty) {
      return direction == ScrollDirection.FORWARD ? EMPTY_FORWARD : EMPTY_BACKWARD;
    }

    return KeysetScrollPosition(direction, UnmodifiableMapView(keys));
  }

  /// {@template paging_keyset_scroll_position_get_keys}
  /// Returns the cursor keys representing the current scroll position.
  ///
  /// ### Returns
  /// The key map, possibly empty.
  /// {@endtemplate}
  Map<String, Object> getKeys() => keys;

  /// {@template paging_keyset_scroll_position_get_direction}
  /// Returns the direction of the scroll.
  ///
  /// ### Returns
  /// Forward or backward.
  /// {@endtemplate}
  ScrollDirection getDirection() => direction;

  /// {@template paging_keyset_scroll_position_scrolls_forward}
  /// Returns `true` if this position scrolls **forward**.
  ///
  /// ### Returns
  /// `true` when the direction is `FORWARD`.
  /// {@endtemplate}
  bool scrollsForward() => direction == ScrollDirection.FORWARD;

  /// {@template paging_keyset_scroll_position_scrolls_backward}
  /// Returns `true` if this position scrolls **backward**.
  ///
  /// ### Returns
  /// `true` when the direction is `BACKWARD`.
  /// {@endtemplate}
  bool scrollsBackward() => direction == ScrollDirection.BACKWARD;

  /// {@template paging_keyset_scroll_position_scroll_forward}
  /// Returns a new scroll position moving **forward**.
  ///
  /// ### Returns
  /// This instance when it already scrolls forward; otherwise a new position
  /// with the same keys and the forward direction.
  /// {@endtemplate}
  KeysetScrollPosition scrollForward() => direction == ScrollDirection.FORWARD
      ? this
      : KeysetScrollPosition(ScrollDirection.FORWARD, keys);

  /// {@template paging_keyset_scroll_position_scroll_backward}
  /// Returns a new scroll position moving **backward**.
  ///
  /// ### Returns
  /// This instance when it already scrolls backward; otherwise a new position
  /// with the same keys and the backward direction.
  /// {@endtemplate}
  KeysetScrollPosition scrollBackward() => direction == ScrollDirection.BACKWARD
      ? this
      : KeysetScrollPosition(ScrollDirection.BACKWARD, keys);

  /// {@template paging_keyset_scroll_position_reverse}
  /// Returns a new [KeysetScrollPosition] with the **direction reversed**.
  ///
  /// ### Returns
  /// A new position sharing the keys, with the opposite direction.
  /// {@endtemplate}
  KeysetScrollPosition reverse() => KeysetScrollPosition(direction.reverse(), keys);

  @override
  bool isInitial() => keys.isEmpty;

  @override
  List<Object?> equalizedProperties() => [direction, keys];
}

/// {@template offset_scroll_position}
/// Represents an **offset-based scroll position**, commonly used for
/// index-based pagination (e.g., SQL `LIMIT/OFFSET`, list slicing,
/// sequential pagination).
///
/// An offset of `-1` indicates the **initial position**, meaning no scroll
/// has yet occurred.
/// {@endtemplate}
final class OffsetScrollPosition with EqualsAndHashCode implements ScrollPosition {
  /// {@template paging_offset_scroll_position_class}
  /// Reflective class descriptor for [OffsetScrollPosition].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<OffsetScrollPosition> CLASS = Class<OffsetScrollPosition>(null, PackageNames.DATA);

  /// {@template paging_offset_scroll_position_initial}
  /// The singleton instance representing the **initial** offset (`-1`).
  ///
  /// The sentinel is used instead of `0` so that "no scroll has happened" is
  /// distinguishable from "scrolled to the first element". It is returned by
  /// [initial] and recognized by [isInitial].
  /// {@endtemplate}
  static final OffsetScrollPosition INITIAL = OffsetScrollPosition(-1);

  /// {@template paging_offset_scroll_position_offset_field}
  /// Internal raw offset value (`-1` represents the initial state).
  ///
  /// It is exposed only through [getOffset], which rejects the sentinel, and
  /// it is the single component of this position's equality state.
  /// {@endtemplate}
  final int _offset;

  /// {@template paging_offset_scroll_position_constructor}
  /// Creates a position with a raw offset.
  ///
  /// ### Parameters
  /// - [_offset]: the raw offset, or `-1` for the initial state.
  ///
  /// ### Notes
  /// The value is not validated; use [of] for a non-negative offset or
  /// [initial] for the sentinel.
  ///
  /// {@macro offset_scroll_position}
  /// {@endtemplate}
  OffsetScrollPosition(this._offset);

  /// {@template paging_offset_scroll_position_initial_method}
  /// Returns the **initial** [OffsetScrollPosition].
  ///
  /// ### Returns
  /// [INITIAL], the shared `-1` sentinel.
  /// {@endtemplate}
  static OffsetScrollPosition initial() => INITIAL;

  /// {@template paging_offset_scroll_position_of}
  /// Creates a new [OffsetScrollPosition] with the given non-negative [offset].
  ///
  /// ### Parameters
  /// - [offset]: the first element index to return.
  ///
  /// ### Returns
  /// A position whose [getOffset] is [offset].
  ///
  /// ### Notes
  /// The non-negative requirement is an `assert`, so it is enforced only in
  /// debug builds; release builds accept a negative value.
  /// {@endtemplate}
  static OffsetScrollPosition of(int offset) {
    assert(offset >= 0, "Offset cannot be negative");
    return OffsetScrollPosition(offset);
  }

  /// {@template paging_offset_scroll_position_get_offset}
  /// Returns the current offset value.
  ///
  /// ### Returns
  /// The non-negative offset.
  ///
  /// ### Throws
  /// An `AssertionError` in debug builds when this is the initial sentinel.
  /// Check [isInitial] first.
  /// {@endtemplate}
  int getOffset() {
    assert(_offset >= 0, "Offset cannot be negative. When using initial, always check isInitial() first.");
    return _offset;
  }

  /// {@template paging_offset_scroll_position_advance_by}
  /// Advances the current offset by [advance] elements.
  ///
  /// From the initial position the result is [advance]; otherwise it is the
  /// current offset plus [advance]. A negative result is clamped to `0`, so a
  /// backward scroll never produces a negative offset.
  ///
  /// ### Parameters
  /// - [advance]: the number of elements to move; may be negative.
  ///
  /// ### Returns
  /// A new position, never negative. The initial sentinel is not preserved:
  /// advancing from it yields a concrete offset.
  /// {@endtemplate}
  OffsetScrollPosition advanceBy(int advance) {
    final value = isInitial() ? advance : _offset.plus(advance);
    return OffsetScrollPosition(value.isLessThan(0) ? 0 : value);
  }

  @override
  bool isInitial() => this == INITIAL || _offset == -1;

  @override
  List<Object?> equalizedProperties() => [_offset];
}