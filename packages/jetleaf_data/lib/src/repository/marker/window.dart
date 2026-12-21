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

import './streamable.dart';

/// {@template jetleaf_window}
/// A **paged window of results** plus the position it starts at and whether
/// more results follow.
///
/// [Window] represents one window of a scroll: a scroll
/// result that carries its own content, its offset in the overall result
/// sequence, and a flag telling the caller whether another window can be
/// requested. Repositories return it for keyset or offset scrolling where a
/// total element count is not available.
///
/// ### Contract and invariants
/// - [getContent] is an immutable [Streamable]; it is empty exactly when
///   [isEmpty] is `true`.
/// - [getPosition] is the zero-based offset of the first element of this
///   window in the full result sequence.
/// - [hasNext] describes the dataset, not the content length: a full window
///   can still be the last one.
/// - [map] transforms the content and keeps the position and the [hasNext]
///   flag unchanged.
///
/// ### Usage Example
/// ```dart
/// Window<User> window = await userRepository.findWindow(0, 20);
///
/// print(window.getPosition());      // 0
/// print(window.isEmpty());          // false when users exist
/// print(window.getContent().toList());
///
/// while (window.hasNext()) {
///   window = await userRepository.findWindow(
///     window.getPosition() + window.getContent().length(),
///     20,
///   );
/// }
/// ```
///
/// ### See Also
/// - [Streamable]
/// - [Pageable]
/// {@endtemplate}
@Generic(Window)
abstract interface class Window<T> {
  /// {@template jetleaf_window_class}
  /// Reflective [Class] handle for [Window].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [Window]
  /// {@endtemplate}
  static final Class<Window> CLASS = Class<Window>(null, PackageNames.DATA);

  /// {@template jetleaf_window_from}
  /// Creates a [Window] from [content] and its position in the result
  /// sequence.
  ///
  /// ### Parameters
  /// - [content]: the elements in this window.
  /// - [position]: the zero-based offset of the first element; defaults to
  ///   `0`.
  /// - [hasNext]: whether more elements follow; defaults to `false`.
  ///
  /// ### Returns
  /// A [DefaultWindow] wrapping an immutable copy of [content].
  ///
  /// ### Example
  /// ```dart
  /// final window = Window.from([1, 2, 3], position: 10, hasNext: true);
  /// print(window.getPosition()); // 10
  /// ```
  /// {@endtemplate}
  factory Window.from(Iterable<T> content, {int position, bool hasNext}) = DefaultWindow<T>;

  /// {@template jetleaf_window_get_content}
  /// Returns the elements of this window.
  ///
  /// ### Returns
  /// An immutable [Streamable] over the window content.
  /// {@endtemplate}
  Streamable<T> getContent();

  /// {@template jetleaf_window_get_position}
  /// Returns the offset of this window in the full result sequence.
  ///
  /// ### Returns
  /// The zero-based position of the first element, used as the offset for
  /// requesting the next window.
  /// {@endtemplate}
  int getPosition();

  /// {@template jetleaf_window_has_next}
  /// Returns `true` when another window can be requested.
  ///
  /// ### Returns
  /// Whether the dataset contains more elements after this window.
  /// {@endtemplate}
  bool hasNext();

  /// {@template jetleaf_window_map}
  /// Returns a new [Window] with [mapper] applied to every element.
  ///
  /// The position and the [hasNext] flag are preserved.
  ///
  /// ### Parameters
  /// - [mapper]: the transformation applied to each element.
  ///
  /// ### Returns
  /// A [Window] of the mapped type [R].
  ///
  /// ### Example
  /// ```dart
  /// final ids = window.map((user) => user.id);
  /// ```
  /// {@endtemplate}
  Window<R> map<R>(R Function(T value) mapper);

  /// {@template jetleaf_window_is_empty}
  /// Returns `true` when this window has no elements.
  ///
  /// ### Returns
  /// The opposite of `getContent().isNotEmpty()`.
  /// {@endtemplate}
  bool isEmpty();

  /// {@template jetleaf_window_iterator}
  /// Returns an [Iterator] over the window content.
  ///
  /// ### Returns
  /// A fresh iterator positioned before the first element.
  /// {@endtemplate}
  Iterator<T> iterator();

  /// {@template jetleaf_window_stream}
  /// Returns a [Stream] over the window content.
  ///
  /// ### Returns
  /// A new single-subscription stream in encounter order.
  /// {@endtemplate}
  Stream<T> stream();

  /// {@template jetleaf_window_size}
  /// Returns the number of elements in this window.
  ///
  /// ### Returns
  /// The content length, which may be smaller than the requested window size
  /// for the last window.
  /// {@endtemplate}
  int size();
}

/// {@template jetleaf_default_window}
/// Default immutable [Window] implementation backed by a [Streamable].
///
/// Equality is value based over the content, the position and the [hasNext]
/// flag.
/// {@endtemplate}
final class DefaultWindow<T> with EqualsAndHashCode implements Window<T> {
  /// {@template jetleaf_default_window_class}
  /// Reflective [Class] handle for [DefaultWindow].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [Window]
  /// {@endtemplate}
  static final Class<DefaultWindow> CLASS = Class<DefaultWindow>(null, PackageNames.DATA);

  /// {@template jetleaf_default_window_content}
  /// The immutable window content.
  ///
  /// Built once from the constructor input through [Streamable.of], so it is
  /// unmodifiable and shared by every derived window created with [map].
  /// {@endtemplate}
  final Streamable<T> _content;

  /// {@template jetleaf_default_window_position}
  /// The zero-based offset of the first element.
  ///
  /// It is carried unchanged by [map] and returned by [getPosition]; callers
  /// use it as the offset for requesting the next window.
  /// {@endtemplate}
  final int _position;

  /// {@template jetleaf_default_window_has_next}
  /// Whether more elements follow this window.
  ///
  /// It describes the dataset, not the content length, and is carried
  /// unchanged by [map]. [hasNext] returns it.
  /// {@endtemplate}
  final bool _hasNext;

  /// {@template jetleaf_default_window_constructor}
  /// Creates a window over [content].
  ///
  /// The content is copied into a [Streamable], so later changes to the source
  /// iterable do not affect the window. It is the default implementation behind
  /// [Window.from].
  ///
  /// ### Parameters
  /// - [content]: the elements in this window.
  /// - [position]: the zero-based offset of the first element; defaults to `0`.
  /// - [hasNext]: whether more elements follow; defaults to `false`.
  /// {@endtemplate}
  DefaultWindow(Iterable<T> content, {int position = 0, bool hasNext = false})
      : _content = Streamable<T>.of(content),
        _position = position,
        _hasNext = hasNext;

  /// {@template jetleaf_default_window_private_constructor}
  /// Creates a window from already-prepared parts.
  ///
  /// Used by [map] to keep the position and the flag while replacing only the
  /// content. The arguments are stored as given.
  /// {@endtemplate}
  const DefaultWindow._(this._content, this._position, this._hasNext);

  @override
  Streamable<T> getContent() => _content;

  @override
  int getPosition() => _position;

  @override
  bool hasNext() => _hasNext;

  @override
  Window<R> map<R>(R Function(T value) mapper) =>
      DefaultWindow._(_content.map(mapper), _position, _hasNext);

  @override
  bool isEmpty() => _content.isEmpty();

  @override
  Iterator<T> iterator() => _content.iterator();

  @override
  Stream<T> stream() => _content.stream();

  @override
  int size() => _content.length();

  @override
  List<Object?> equalizedProperties() => [_content, _position, _hasNext];
}
