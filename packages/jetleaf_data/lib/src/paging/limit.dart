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

/// {@template limiting}
/// Marker mixin indicating that a type provides limiting behavior.
///
/// This mixin itself defines no behavior. It is used purely as a semantic
/// indicator so that frameworks and utilities can detect whether a type
/// participates in limiting operations (for example, pagination limits,
/// maximum result sizes, or query bounds).
/// {@endtemplate}
abstract mixin class Limiting {
  /// {@template paging_limiting_class}
  /// Reflective class descriptor for [Limiting].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// ### Notes
  /// It is a static handle: read it as `Limiting.CLASS` when registering or
  /// resolving the mixin's type at runtime.
  /// {@endtemplate}
  static final Class<Limiting> CLASS = Class<Limiting>(null, PackageNames.DATA);
}

/// {@template limit}
/// An upper bound on how many elements a query or page may return.
///
/// It is used in pagination, query constraints and result-size restrictions.
/// A [Limit] is in exactly one of two states:
/// - **finite**, from [Limit.of]: a concrete maximum;
/// - **unbounded**, from [Limit.unlimited]: no restriction.
///
/// ### Contract and invariants
/// - The hierarchy is sealed: only the two states exist.
/// - [Limit.max] is valid only when [Limit.isLimited] is true; an unbounded
///   limit throws instead of inventing a number.
/// - [Limit.of] performs no range check, despite the "non-negative" intent:
///   a negative value is accepted as a finite limit.
/// - Equality is by maximum for finite limits, and all unbounded limits are
///   equal.
///
/// ### Example
/// ```dart
/// final limit = Limit.of(20);
/// if (limit.isLimited()) {
///   print(limit.max()); // 20
/// }
///
/// final all = Limit.unlimited();
/// print(all.isUnlimited()); // true
/// ```
/// {@endtemplate}
sealed class Limit extends Limiting implements EqualsAndHashCode {
  /// {@template paging_limit_class}
  /// Reflective class descriptor for [Limit].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// ### Notes
  /// The sealed hierarchy has two private subclasses; this handle identifies
  /// the public [Limit] type they share.
  /// {@endtemplate}
  static final Class<Limit> CLASS = Class<Limit>(null, PackageNames.DATA);

  /// {@template paging_limit_unlimited}
  /// Creates an unbounded limit that imposes no maximum.
  ///
  /// Use it for "return everything" queries and for unpaged requests, which
  /// convert to it through `Pageable.toLimit`.
  ///
  /// ### Returns
  /// A new unbounded instance. Instances are not singletons, but they compare
  /// equal, so test with [isUnlimited] rather than identity.
  ///
  /// ### Notes
  /// Calling [max] on the result throws; check [isLimited] first.
  /// {@endtemplate}
  static Limit unlimited() => _Unlimited._();

  /// {@template paging_limit_of}
  /// Creates a finite limit with the given [max] value.
  ///
  /// ### Parameters
  /// - [max]: the maximum number of elements. It is not validated; a negative
  ///   value is accepted and stored as-is.
  ///
  /// ### Returns
  /// A bounded instance whose [max] is [max] and which compares equal to any
  /// other limit with the same value.
  ///
  /// ### Notes
  /// Because there is no range check, a negative [max] is a finite limit that
  /// can never match an element. Callers passing user input should clamp it.
  /// {@endtemplate}
  static Limit of(int max) => _Limited(max);

  /// {@template paging_limit_max}
  /// Returns the concrete maximum number of elements allowed by this limit.
  ///
  /// ### Returns
  /// The maximum for a finite limit.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] for an unbounded limit - check
  /// [isLimited] first.
  ///
  /// ### Notes
  /// The value is whatever was passed to [of]; it is not clamped or validated.
  /// {@endtemplate}
  int max();

  /// {@template paging_limit_is_limited}
  /// Returns `true` if this limit represents a concrete maximum.
  ///
  /// It classifies the instance by its sealed subtype, so it is the guard to
  /// check before calling [max].
  ///
  /// ### Returns
  /// `true` for a limit created with [of], `false` for [unlimited].
  /// {@endtemplate}
  bool isLimited() => this is _Limited;

  /// {@template paging_limit_is_unlimited}
  /// Returns `true` if this limit has no upper bound.
  ///
  /// ### Returns
  /// The negation of [isLimited]: `true` for [unlimited], `false` for [of].
  ///
  /// ### See Also
  /// - [isLimited]
  /// {@endtemplate}
  bool isUnlimited() => !isLimited();
}

/// {@template limited}
/// Internal implementation of a finite [Limit].
///
/// It is the only state for which [Limit.isLimited] is true and
/// [Limit.max] returns a value. Equality is based on the stored maximum.
/// {@endtemplate}
final class _Limited extends Limit {
  /// {@template paging_limited_max_field}
  /// The concrete maximum value represented by this limit.
  ///
  /// Stored as given: no range check is applied by [Limit.of], so it may be
  /// zero or negative. It is read by [max] and is the only component of this
  /// limit's equality state.
  /// {@endtemplate}
  final int _max;

  /// {@template paging_limited_constructor}
  /// Creates a finite limit around [_max].
  ///
  /// ### Parameters
  /// - [_max]: the maximum number of elements, stored without validation.
  ///
  /// ### Notes
  /// Prefer [Limit.of], which is the public entry point; this constructor is
  /// private to keep the sealed hierarchy closed.
  ///
  /// {@macro limited}
  /// {@endtemplate}
  _Limited(this._max);

  @override
  List<Object?> equalizedProperties() => [_max];

  @override
  int max() => _max;

  @override
  bool isLimited() => true;
}

/// {@template unlimited}
/// Internal implementation of an unbounded [Limit].
///
/// It represents the absence of a maximum constraint. [Limit.max] throws for
/// it, and all instances compare equal.
/// {@endtemplate}
final class _Unlimited extends Limit {
  /// {@template paging_unlimited_constructor}
  /// Creates an unbounded limit.
  ///
  /// Private because callers should use [Limit.unlimited]; every instance is
  /// equal, so no state distinguishes them.
  ///
  /// {@macro unlimited}
  /// {@endtemplate}
  _Unlimited._();

  @override
  List<Object?> equalizedProperties() => [runtimeType];

  @override
  bool isLimited() => false;

  @override
  int max() => throw UnsupportedOperationException("Always check isLimited() because unlimited limits do not define a max value");
}