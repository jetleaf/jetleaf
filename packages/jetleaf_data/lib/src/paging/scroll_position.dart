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
  /// Scrolls **forward**, toward next elements in a list.
  FORWARD,

  /// Scrolls **backward**, toward previous elements in a list.
  BACKWARD;

  /// Returns the **opposite** scroll direction.
  ///
  /// `FORWARD` becomes `BACKWARD` and vice versa. Useful when a position is
  /// reused to walk back over the same data set.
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
  /// Reflective class descriptor for [ScrollPosition].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<ScrollPosition> CLASS = Class<ScrollPosition>(null, PackageNames.DATA);

  /// Returns `true` if this scroll position represents the **initial position**
  /// of the collection or dataset.
  ///
  /// The check is implementation-specific: a keyset position is initial when
  /// it has no keys, and an offset position when it is the `-1` sentinel.
  bool isInitial();

  /// Creates a **key-set scroll position at the initial position**.
  ///
  /// ### Returns
  /// The shared empty forward position.
  static KeysetScrollPosition keySet() => KeysetScrollPosition.initial();

  /// Creates a **key-set scroll position moving forward** from the given [keys].
  ///
  /// ### Parameters
  /// - [keys]: the cursor values of the last seen element, keyed by column or
  ///   field name.
  static KeysetScrollPosition forward(Map<String, Object> keys) => KeysetScrollPosition.of(ScrollDirection.FORWARD, keys);

  /// Creates a **key-set scroll position moving backward** from the given [keys].
  ///
  /// ### Parameters
  /// - [keys]: the cursor values of the last seen element, keyed by column or
  ///   field name.
  static KeysetScrollPosition backward(Map<String, Object> keys) => KeysetScrollPosition.of(ScrollDirection.BACKWARD, keys);

  /// Creates an **offset-based scroll position** at the given [offset].
  ///
  /// ### Parameters
  /// - [offset]: a non-negative index, or `null` for the initial position.
  ///
  /// ### Returns
  /// The initial position when [offset] is null, otherwise an offset position.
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
  /// Reflective class descriptor for [KeysetScrollPosition].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<KeysetScrollPosition> CLASS = Class<KeysetScrollPosition>(null, PackageNames.DATA);

  /// Singleton representing an empty forward scroll position.
  ///
  /// It is the initial position and the result of [of] with empty keys
  /// scrolling forward.
  static final KeysetScrollPosition EMPTY_FORWARD = KeysetScrollPosition(ScrollDirection.FORWARD, {});

  /// Singleton representing an empty backward scroll position.
  ///
  /// Returned by [of] with empty keys scrolling backward.
  static final KeysetScrollPosition EMPTY_BACKWARD = KeysetScrollPosition(ScrollDirection.BACKWARD, {});

  /// The cursor keys representing the current scroll position.
  ///
  /// Each entry is a column or field name and the value of the last seen
  /// element in that order. The map is unmodifiable when created through [of];
  /// the public constructor stores it as given.
  final Map<String, Object> keys;

  /// The direction of the scroll.
  final ScrollDirection direction;

  /// Creates a position with a direction and cursor keys.
  ///
  /// Prefer [of] for the empty-key singletons and for an unmodifiable key map.
  ///
  /// ### Parameters
  /// - [direction]: forward or backward.
  /// - [keys]: the cursor values.
  KeysetScrollPosition(this.direction, this.keys);

  /// Returns the **initial forward scroll position**.
  ///
  /// ### Returns
  /// [EMPTY_FORWARD].
  static KeysetScrollPosition initial() => EMPTY_FORWARD;

  /// Creates a [KeysetScrollPosition] from the given [direction] and [keys].
  ///
  /// ### Parameters
  /// - [direction]: forward or backward.
  /// - [keys]: the cursor values.
  ///
  /// ### Returns
  /// The matching empty singleton when [keys] is empty; otherwise a position
  /// whose key map is an unmodifiable view of [keys].
  static KeysetScrollPosition of(ScrollDirection direction, Map<String, Object> keys) {
    if (keys.isEmpty) {
      return direction == ScrollDirection.FORWARD ? EMPTY_FORWARD : EMPTY_BACKWARD;
    }

    return KeysetScrollPosition(direction, UnmodifiableMapView(keys));
  }

  /// Returns the cursor keys representing the current scroll position.
  ///
  /// ### Returns
  /// The key map, possibly empty.
  Map<String, Object> getKeys() => keys;

  /// Returns the direction of the scroll.
  ///
  /// ### Returns
  /// Forward or backward.
  ScrollDirection getDirection() => direction;

  /// Returns `true` if this position scrolls **forward**.
  ///
  /// ### Returns
  /// `true` when the direction is `FORWARD`.
  bool scrollsForward() => direction == ScrollDirection.FORWARD;

  /// Returns `true` if this position scrolls **backward**.
  ///
  /// ### Returns
  /// `true` when the direction is `BACKWARD`.
  bool scrollsBackward() => direction == ScrollDirection.BACKWARD;

  /// Returns a new scroll position moving **forward**.
  ///
  /// ### Returns
  /// This instance when it already scrolls forward; otherwise a new position
  /// with the same keys and the forward direction.
  KeysetScrollPosition scrollForward() => direction == ScrollDirection.FORWARD
      ? this
      : KeysetScrollPosition(ScrollDirection.FORWARD, keys);

  /// Returns a new scroll position moving **backward**.
  ///
  /// ### Returns
  /// This instance when it already scrolls backward; otherwise a new position
  /// with the same keys and the backward direction.
  KeysetScrollPosition scrollBackward() => direction == ScrollDirection.BACKWARD
      ? this
      : KeysetScrollPosition(ScrollDirection.BACKWARD, keys);

  /// Returns a new [KeysetScrollPosition] with **reversed direction**.
  ///
  /// ### Returns
  /// A new position sharing the keys, with the opposite direction.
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
  /// Reflective class descriptor for [OffsetScrollPosition].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<OffsetScrollPosition> CLASS = Class<OffsetScrollPosition>(null, PackageNames.DATA);

  /// The singleton instance representing the **initial** offset (`-1`).
  ///
  /// The sentinel is used instead of `0` so that "no scroll has happened" is
  /// distinguishable from "scrolled to the first element".
  static final OffsetScrollPosition INITIAL = OffsetScrollPosition(-1);

  /// Internal raw offset value (`-1` represents initial state).
  ///
  /// It is exposed only through [getOffset], which rejects the sentinel.
  final int _offset;

  /// Creates a position with a raw offset.
  ///
  /// The value is not validated; use [of] for a non-negative offset or
  /// [initial] for the sentinel.
  ///
  /// ### Parameters
  /// - [_offset]: the raw offset, or `-1` for the initial state.
  OffsetScrollPosition(this._offset);

  /// Returns the **initial** [OffsetScrollPosition].
  ///
  /// ### Returns
  /// [INITIAL].
  static OffsetScrollPosition initial() => INITIAL;

  /// Creates a new [OffsetScrollPosition] with the given non-negative [offset].
  ///
  /// The non-negative requirement is an `assert`, so it is enforced only in
  /// debug builds.
  ///
  /// ### Parameters
  /// - [offset]: the first element index to return.
  static OffsetScrollPosition of(int offset) {
    assert(offset >= 0, "Offset cannot be negative");
    return OffsetScrollPosition(offset);
  }

  /// Returns the current offset value.
  ///
  /// ### Returns
  /// The non-negative offset.
  ///
  /// ### Throws
  /// An `AssertionError` in debug builds when this is the initial sentinel.
  /// Check [isInitial] first.
  int getOffset() {
    assert(_offset >= 0, "Offset cannot be negative. When using initial, always check isInitial() first.");
    return _offset;
  }

  /// Advances the current offset by the given [advance] amount.
  ///
  /// From the initial position the result is [advance]; otherwise it is the
  /// current offset plus [advance]. A negative result is clamped to `0`, so a
  /// backward scroll never produces a negative offset.
  ///
  /// ### Parameters
  /// - [advance]: the number of elements to move; may be negative.
  ///
  /// ### Returns
  /// A new position, never negative.
  OffsetScrollPosition advanceBy(int advance) {
    final value = isInitial() ? advance : _offset.plus(advance);
    return OffsetScrollPosition(value.isLessThan(0) ? 0 : value);
  }

  @override
  bool isInitial() => this == INITIAL || _offset == -1;

  @override
  List<Object?> equalizedProperties() => [_offset];
}