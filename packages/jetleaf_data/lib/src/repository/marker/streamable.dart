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

import 'dart:async';

import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_streamable}
/// An **immutable wrapper over [Iterable]** with fluent transformation
/// methods and value semantics.
///
/// [Streamable] wraps an iterable: a
/// small, reusable container that can be returned from repository methods
/// without exposing the backing collection. Every transformation returns a
/// new [Streamable]; the wrapped elements are never mutated.
///
/// Unlike [Iterable], the accessors are **methods** (`length()`,
/// `isEmpty()`, `first()`) to match JetLeaf's method-style getter convention.
/// The wrapper does not implement [Iterable] itself, so it can define those
/// methods without clashing with the getters of the same name; call
/// [iterator] or [stream] when you need the underlying iteration protocol.
///
/// ### Contract and invariants
/// - Instances are immutable and their contents are unmodifiable.
/// - Equality and [hashCode] are value based: two instances are equal when
///   they contain equal elements in the same order.
/// - [first] and [single] throw [StateError] on empty (or, for [single],
///   multi-element) content, exactly like their [Iterable] counterparts.
/// - [get] throws [RangeError] for an out-of-range index.
///
/// ### Usage Example
/// ```dart
/// final numbers = Streamable.of([1, 2, 3, 4]);
///
/// final doubled = numbers
///     .filter((value) => value.isEven)
///     .map((value) => value * 2);
///
/// print(doubled.toList()); // [4, 8]
/// print(doubled.length()); // 2
/// print(numbers.and(Streamable.of([5])).toList()); // [1, 2, 3, 4, 5]
/// ```
///
/// ### See Also
/// - [Window]
/// - [GenericStream]
/// {@endtemplate}
@Generic(Streamable)
abstract interface class Streamable<T> {
  /// {@template jetleaf_streamable_class}
  /// Reflective [Class] handle for [Streamable].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [Streamable]
  /// {@endtemplate}
  static final Class<Streamable> CLASS = Class<Streamable>(null, PackageNames.DATA);

  /// {@template jetleaf_streamable_of}
  /// Creates a [Streamable] over [values].
  ///
  /// The values are copied into an unmodifiable list, so later changes to
  /// [values] do not affect the returned instance.
  ///
  /// ### Parameters
  /// - [values]: the elements to wrap.
  ///
  /// ### Returns
  /// An immutable [Streamable] containing the elements of [values] in
  /// iteration order.
  ///
  /// ### Example
  /// ```dart
  /// final streamable = Streamable.of([1, 2, 3]);
  /// print(streamable.toList()); // [1, 2, 3]
  /// ```
  /// {@endtemplate}
  factory Streamable.of(Iterable<T> values) = DefaultStreamable<T>;

  /// {@template jetleaf_streamable_empty}
  /// Creates an empty [Streamable].
  ///
  /// ### Returns
  /// A [Streamable] with no elements. Transformations keep it empty; use
  /// [and] to concatenate elements from another streamable.
  ///
  /// ### Example
  /// ```dart
  /// final empty = Streamable<int>.empty();
  /// print(empty.isEmpty()); // true
  /// print(empty.length());  // 0
  /// ```
  /// {@endtemplate}
  factory Streamable.empty() = DefaultStreamable<T>.empty;

  /// {@template jetleaf_streamable_filter}
  /// Returns a [Streamable] containing the elements that match [predicate].
  ///
  /// The predicate is evaluated lazily per element when the result is
  /// materialized, and the original instance is left unchanged.
  ///
  /// ### Parameters
  /// - [predicate]: the test applied to each element.
  ///
  /// ### Returns
  /// A new [Streamable] with the matching elements, in encounter order.
  ///
  /// ### Example
  /// ```dart
  /// final evens = Streamable.of([1, 2, 3, 4]).filter((value) => value.isEven);
  /// print(evens.toList()); // [2, 4]
  /// ```
  /// {@endtemplate}
  Streamable<T> filter(bool Function(T value) predicate);

  /// {@template jetleaf_streamable_map}
  /// Returns a [Streamable] with [mapper] applied to every element.
  ///
  /// ### Parameters
  /// - [mapper]: the transformation applied to each element.
  ///
  /// ### Returns
  /// A new [Streamable] of the mapped type [R], in encounter order.
  ///
  /// ### Example
  /// ```dart
  /// final lengths = Streamable.of(['a', 'bb']).map((value) => value.length);
  /// print(lengths.toList()); // [1, 2]
  /// ```
  /// {@endtemplate}
  Streamable<R> map<R>(R Function(T value) mapper);

  /// {@template jetleaf_streamable_flat_map}
  /// Returns a [Streamable] with the elements produced by [mapper] flattened
  /// into one sequence.
  ///
  /// Each element is replaced by every element of the iterable returned for
  /// it, preserving encounter order.
  ///
  /// ### Parameters
  /// - [mapper]: produces the replacement elements for one element.
  ///
  /// ### Returns
  /// A new [Streamable] of type [R].
  ///
  /// ### Example
  /// ```dart
  /// final digits = Streamable.of([12, 34])
  ///     .flatMap((value) => value.toString().split(''));
  /// print(digits.toList()); // ['1', '2', '3', '4']
  /// ```
  /// {@endtemplate}
  Streamable<R> flatMap<R>(Iterable<R> Function(T value) mapper);

  /// {@template jetleaf_streamable_to_list}
  /// Materializes the elements into an unmodifiable [List].
  ///
  /// ### Returns
  /// An unmodifiable list in encounter order. It is safe to read but throws
  /// [UnsupportedError] on mutation.
  ///
  /// ### Example
  /// ```dart
  /// final list = Streamable.of([1, 2, 3]).toList();
  /// print(list); // [1, 2, 3]
  /// ```
  /// {@endtemplate}
  List<T> toList();

  /// {@template jetleaf_streamable_to_set}
  /// Materializes the elements into an unmodifiable [Set].
  ///
  /// Duplicate elements are removed according to [Object.==] and
  /// [Object.hashCode], and encounter order is preserved by the default
  /// implementation.
  ///
  /// ### Returns
  /// An unmodifiable set of the elements.
  ///
  /// ### Example
  /// ```dart
  /// final set = Streamable.of([1, 2, 2, 3]).toSet();
  /// print(set); // {1, 2, 3}
  /// ```
  /// {@endtemplate}
  Set<T> toSet();

  /// {@template jetleaf_streamable_stream}
  /// Returns a [Stream] over the elements.
  ///
  /// The stream is single-subscription and replays the wrapped elements in
  /// encounter order.
  ///
  /// ### Returns
  /// A new [Stream] each time it is called.
  ///
  /// ### Example
  /// ```dart
  /// await Streamable.of([1, 2, 3]).stream().forEach(print);
  /// ```
  /// {@endtemplate}
  Stream<T> stream();

  /// {@template jetleaf_streamable_iterator}
  /// Returns an [Iterator] over the elements.
  ///
  /// ### Returns
  /// A fresh iterator positioned before the first element.
  ///
  /// ### Example
  /// ```dart
  /// final iterator = Streamable.of([1, 2]).iterator();
  /// while (iterator.moveNext()) {
  ///   print(iterator.current);
  /// }
  /// ```
  /// {@endtemplate}
  Iterator<T> iterator();

  /// {@template jetleaf_streamable_length}
  /// Returns the number of elements.
  ///
  /// ### Returns
  /// The element count, `0` for an empty instance.
  ///
  /// ### Example
  /// ```dart
  /// print(Streamable.of([1, 2, 3]).length()); // 3
  /// ```
  /// {@endtemplate}
  int length();

  /// {@template jetleaf_streamable_is_empty}
  /// Returns `true` when there are no elements.
  ///
  /// ### Returns
  /// The opposite of [isNotEmpty].
  ///
  /// ### Example
  /// ```dart
  /// print(Streamable<int>.empty().isEmpty()); // true
  /// ```
  /// {@endtemplate}
  bool isEmpty();

  /// {@template jetleaf_streamable_is_not_empty}
  /// Returns `true` when there is at least one element.
  ///
  /// ### Returns
  /// The opposite of [isEmpty].
  ///
  /// ### Example
  /// ```dart
  /// print(Streamable.of([1]).isNotEmpty()); // true
  /// ```
  /// {@endtemplate}
  bool isNotEmpty();

  /// {@template jetleaf_streamable_get}
  /// Returns the element at [index].
  ///
  /// ### Parameters
  /// - [index]: a zero-based position.
  ///
  /// ### Returns
  /// The element at [index].
  ///
  /// ### Throws
  /// [RangeError] when [index] is negative or not less than [length].
  ///
  /// ### Example
  /// ```dart
  /// print(Streamable.of(['a', 'b']).get(1)); // b
  /// ```
  /// {@endtemplate}
  T get(int index);

  /// {@template jetleaf_streamable_first}
  /// Returns the first element.
  ///
  /// ### Returns
  /// The element at index `0`.
  ///
  /// ### Throws
  /// [StateError] when the instance is empty.
  ///
  /// ### Example
  /// ```dart
  /// print(Streamable.of([1, 2]).first()); // 1
  /// ```
  /// {@endtemplate}
  T first();

  /// {@template jetleaf_streamable_single}
  /// Returns the only element.
  ///
  /// ### Returns
  /// The sole element.
  ///
  /// ### Throws
  /// [StateError] when the instance is empty or has more than one element.
  ///
  /// ### Example
  /// ```dart
  /// print(Streamable.of([42]).single()); // 42
  /// ```
  /// {@endtemplate}
  T single();

  /// {@template jetleaf_streamable_and}
  /// Returns a [Streamable] with the elements of this instance followed by
  /// the elements of [other].
  ///
  /// ### Parameters
  /// - [other]: the elements to append.
  ///
  /// ### Returns
  /// A new concatenated [Streamable]; neither operand is modified.
  ///
  /// ### Example
  /// ```dart
  /// final combined = Streamable.of([1, 2]).and(Streamable.of([3]));
  /// print(combined.toList()); // [1, 2, 3]
  /// ```
  /// {@endtemplate}
  Streamable<T> and(Streamable<T> other);

  /// {@template jetleaf_streamable_concat}
  /// Concatenates two [Streamable] instances.
  ///
  /// ### Parameters
  /// - [first]: the leading elements.
  /// - [second]: the trailing elements.
  ///
  /// ### Returns
  /// A new [Streamable] containing [first] followed by [second].
  ///
  /// ### Example
  /// ```dart
  /// final combined = Streamable.concat(Streamable.of([1]), Streamable.of([2]));
  /// print(combined.toList()); // [1, 2]
  /// ```
  /// {@endtemplate}
  static Streamable<T> concat<T>(Streamable<T> first, Streamable<T> second) => first.and(second);
}

/// {@template jetleaf_default_streamable}
/// Default immutable [Streamable] implementation backed by an unmodifiable
/// [List].
///
/// The list is copied on construction, which gives the instance both
/// immutability and stable value equality.
/// {@endtemplate}
final class DefaultStreamable<T> with EqualsAndHashCode implements Streamable<T> {
  /// {@template jetleaf_default_streamable_class}
  /// Reflective [Class] handle for [DefaultStreamable].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [Streamable]
  /// {@endtemplate}
  static final Class<DefaultStreamable> CLASS = Class<DefaultStreamable>(null, PackageNames.DATA);

  /// {@template jetleaf_default_streamable_values}
  /// The immutable element storage.
  ///
  /// A copy of the constructor input held as an unmodifiable [List]. Every
  /// accessor and transformation reads this list, and [toList] returns it
  /// directly, so callers cannot mutate the streamable through the result.
  /// {@endtemplate}
  final List<T> _values;

  /// {@template jetleaf_default_streamable_constructor}
  /// Creates a streamable over [values].
  ///
  /// The iterable is copied into an unmodifiable list immediately, so the
  /// instance owns its elements and later changes to [values] do not affect it.
  /// This is the default implementation behind [Streamable.of].
  ///
  /// ### Parameters
  /// - [values]: the elements to wrap, in iteration order.
  ///
  /// ### See Also
  /// - [DefaultStreamable.empty] for an empty instance.
  /// {@endtemplate}
  DefaultStreamable(Iterable<T> values) : _values = List<T>.unmodifiable(values);

  /// {@template jetleaf_default_streamable_empty}
  /// Creates an empty [DefaultStreamable].
  ///
  /// The result wraps an unmodifiable empty list, so it has no elements to
  /// iterate. It is the default implementation behind [Streamable.empty].
  /// {@endtemplate}
  DefaultStreamable.empty() : _values = List<T>.unmodifiable(const []);

  @override
  Streamable<T> filter(bool Function(T value) predicate) => DefaultStreamable(_values.where(predicate));

  @override
  Streamable<R> map<R>(R Function(T value) mapper) => DefaultStreamable(_values.map(mapper));

  @override
  Streamable<R> flatMap<R>(Iterable<R> Function(T value) mapper) => DefaultStreamable(_values.expand(mapper));

  @override
  List<T> toList() => _values;

  @override
  Set<T> toSet() => Set<T>.unmodifiable(_values);

  @override
  Stream<T> stream() => Stream<T>.fromIterable(_values);

  @override
  Iterator<T> iterator() => _values.iterator;

  @override
  int length() => _values.length;

  @override
  bool isEmpty() => _values.isEmpty;

  @override
  bool isNotEmpty() => _values.isNotEmpty;

  @override
  T get(int index) => _values[index];

  @override
  T first() => _values.first;

  @override
  T single() => _values.single;

  @override
  Streamable<T> and(Streamable<T> other) => DefaultStreamable([..._values, ...other.toList()]);

  @override
  List<Object?> equalizedProperties() => [_values];
}
