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

/// {@template limiting}
/// Marker mixin indicating that a type provides limiting behavior.
///
/// This mixin itself defines no behavior. It is used purely as a semantic
/// indicator so that frameworks and utilities can detect whether a type
/// participates in limiting operations (for example, pagination limits,
/// maximum result sizes, or query bounds).
/// {@endtemplate}
abstract mixin class Limiting {
  /// Reflective class descriptor for [Limiting].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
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
  /// Reflective class descriptor for [Limit].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<Limit> CLASS = Class<Limit>(null, PackageNames.DATA);

  /// Creates an unlimited (unbounded) limit.
  ///
  /// ### Returns
  /// A new unbounded instance. Instances are not singletons, but they compare
  /// equal, so test with [isUnlimited] rather than identity.
  static Limit unlimited() => _Unlimited._();

  /// Creates a finite limit with the given [max] value.
  ///
  /// ### Parameters
  /// - [max]: the maximum number of elements. It is not validated; a negative
  ///   value is accepted.
  ///
  /// ### Returns
  /// A bounded instance whose [max] is [max] and which compares equal to any
  /// other limit with the same value.
  static Limit of(int max) => _Limited(max);

  /// Returns the concrete maximum number of elements allowed by this limit.
  ///
  /// ### Returns
  /// The maximum for a finite limit.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] for an unbounded limit - check
  /// [isLimited] first.
  int max();

  /// Returns `true` if this limit represents a concrete maximum.
  ///
  /// ### Returns
  /// `true` for a limit created with [of], `false` for [unlimited].
  bool isLimited() => this is _Limited;

  /// Returns `true` if this limit has no upper bound.
  ///
  /// ### Returns
  /// The negation of [isLimited].
  bool isUnlimited() => !isLimited();
}

/// {@template limited}
/// Internal implementation of a finite [Limit].
///
/// It is the only state for which [Limit.isLimited] is true and
/// [Limit.max] returns a value. Equality is based on the stored maximum.
/// {@endtemplate}
final class _Limited extends Limit {
  /// The concrete maximum value represented by this limit.
  ///
  /// Stored as given: no range check is applied by [Limit.of].
  final int _max;

  /// Creates a finite limit.
  ///
  /// ### Parameters
  /// - [_max]: the maximum number of elements.
  ///
  /// {@macro limited}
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
  /// Creates an unbounded limit.
  ///
  /// Private because callers should use [Limit.unlimited].
  ///
  /// {@macro unlimited}
  _Unlimited._();

  @override
  List<Object?> equalizedProperties() => [runtimeType];

  @override
  bool isLimited() => false;

  @override
  int max() => throw UnsupportedOperationException("Always check isLimited() because unlimited limits do not define a max value");
}