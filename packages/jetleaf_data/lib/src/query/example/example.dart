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

import './example_matcher.dart';

/// {@template jetleaf_example}
/// A probe instance plus the [ExampleMatcher] that decides how it is matched.
///
/// Query by Example builds a predicate from the *non-null* properties of a
/// probe object instead of writing a condition per property. [Example] is the
/// immutable pair of that probe and its matcher; the predicate itself is built
/// by `ExamplePredicateBuilder`, which needs an `EntityMetadata` to know the
/// mapped columns.
///
/// The probe is usually an entity instance, whose attributes are read through
/// the entity metadata. A `Map<String, Object?>` probe is also supported - see
/// [forValues] - which is convenient when metadata has no reflective field
/// accessors, for example in unit tests or when values come from JSON.
///
/// ### Contract and invariants
/// - The example is immutable; [withMatcher] returns a new one.
/// - The matcher is never `null`; it defaults to [ExampleMatcher.matching].
/// - The probe may be `null` itself; the builder then reads no attributes.
///
/// ### Usage Example
/// ```dart
/// final example = Example.of(
///   User(lastName: 'Ada'),
///   matcher: ExampleMatcher.matching().withIgnorePaths(['id']),
/// );
/// ```
///
/// ### See Also
/// - [ExampleMatcher]
/// - `ExamplePredicateBuilder`
/// {@endtemplate}
final class Example<T> with EqualsAndHashCode {
  /// {@template jetleaf_example_class}
  /// Reflective [Class] handle for [Example].
  ///
  /// It identifies the type in JetLeaf's materialized runtime registry, so
  /// `Class<Example>()` comparisons and type lookups work without mirrors.
  ///
  /// ### See Also
  /// - [Example]
  /// {@endtemplate}
  static final Class<Example> CLASS = Class<Example>(null, PackageNames.DATA);

  /// {@template jetleaf_query_example_probe_field}
  /// The object whose non-null properties form the predicate.
  ///
  /// It is usually an entity instance, but may be a `Map<String, Object?>`
  /// when the example was created with [forValues]. It may be `null` when [T]
  /// is nullable.
  /// {@endtemplate}
  final T _probe;

  /// {@template jetleaf_query_example_matcher_field}
  /// The configuration that decides how the probe is matched.
  ///
  /// It is never `null`; [Example.of] and [forValues] default it to
  /// [ExampleMatcher.matching].
  /// {@endtemplate}
  final ExampleMatcher _matcher;

  /// {@template jetleaf_query_example_constructor}
  /// Creates an example from a probe and a matcher.
  ///
  /// ### Parameters
  /// - [probe]: the object whose non-null properties form the predicate.
  /// - [matcher]: the matching configuration.
  ///
  /// It is private: use [of] for an object probe or [forValues] for a map
  /// probe, so the matcher always has a default.
  /// {@endtemplate}
  Example._(this._probe, this._matcher);

  /// {@template jetleaf_query_example_of}
  /// Creates an example for [probe].
  ///
  /// ### Parameters
  /// - [probe]: the object to match; its non-null properties become
  ///   predicates.
  /// - [matcher]: the matching configuration; defaults to
  ///   [ExampleMatcher.matching].
  ///
  /// ### Returns
  /// An example pairing [probe] with [matcher].
  ///
  /// {@macro jetleaf_example}
  /// {@endtemplate}
  factory Example.of(T probe, {ExampleMatcher? matcher}) =>
      Example._(probe, matcher ?? ExampleMatcher.matching());

  /// {@template jetleaf_query_example_for_values}
  /// Creates an example from a property-value map.
  ///
  /// The map is copied into an unmodifiable view and used as the probe. Keys
  /// are Dart property names, matching `ColumnMetadata.getProperty`; unknown
  /// keys are ignored by the predicate builder, and a key that is present is
  /// treated as part of the probe even when its value is `null`.
  ///
  /// ### Parameters
  /// - [values]: property names mapped to probe values.
  /// - [matcher]: the matching configuration; defaults to
  ///   [ExampleMatcher.matching].
  ///
  /// ### Returns
  /// An example whose probe is an unmodifiable [Map].
  ///
  /// ### See Also
  /// - [of]
  /// {@endtemplate}
  static Example<Map<String, Object?>> forValues(
    Map<String, Object?> values, {
    ExampleMatcher? matcher,
  }) => Example<Map<String, Object?>>._(
    Map<String, Object?>.unmodifiable(values),
    matcher ?? ExampleMatcher.matching(),
  );

  /// {@template jetleaf_query_example_get_probe}
  /// Returns the probe object.
  ///
  /// ### Returns
  /// The probe supplied at construction; it may be `null` when [T] is
  /// nullable.
  /// {@endtemplate}
  T getProbe() => _probe;

  /// {@template jetleaf_query_example_get_matcher}
  /// Returns the matching configuration.
  ///
  /// ### Returns
  /// The matcher supplied at construction; never `null`.
  /// {@endtemplate}
  ExampleMatcher getMatcher() => _matcher;

  /// {@template jetleaf_query_example_with_matcher}
  /// Returns a copy of this example using [matcher].
  ///
  /// ### Parameters
  /// - [matcher]: the new matching configuration.
  ///
  /// ### Returns
  /// A new example with the same probe; this instance is unchanged.
  /// {@endtemplate}
  Example<T> withMatcher(ExampleMatcher matcher) => Example._(_probe, matcher);

  @override
  List<Object?> equalizedProperties() => [_probe, _matcher];
}
