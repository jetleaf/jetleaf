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

import './default_example_matcher.dart';

/// {@template jetleaf_example_match_mode}
/// How the individual property predicates of an example combine.
///
/// ### See Also
/// - [ExampleMatcher.getMatchMode]
/// {@endtemplate}
enum ExampleMatchMode {
  /// {@template jetleaf_query_example_match_mode_all}
  /// Every property predicate must match (`AND`).
  /// {@endtemplate}
  all,

  /// {@template jetleaf_query_example_match_mode_any}
  /// At least one property predicate must match (`OR`).
  /// {@endtemplate}
  any;

  /// {@template jetleaf_query_example_match_mode_is_all}
  /// Returns `true` for [all].
  ///
  /// ### Returns
  /// `true` when predicates are combined with `AND`.
  /// {@endtemplate}
  bool isAll() => this == all;

  /// {@template jetleaf_query_example_match_mode_is_any}
  /// Returns `true` for [any].
  ///
  /// ### Returns
  /// `true` when predicates are combined with `OR`.
  /// {@endtemplate}
  bool isAny() => this == any;
}

/// {@template jetleaf_example_string_matcher}
/// How string probe values are matched against a column.
///
/// It is restricted to the operators the
/// JetLeaf criterion model can express.
///
/// ### See Also
/// - [ExampleMatcher.getStringMatcher]
/// - [ExamplePropertyMatcher]
/// {@endtemplate}
enum ExampleStringMatcher {
  /// {@template jetleaf_query_example_string_matcher_default}
  /// Use the store's natural matching.
  ///
  /// The example predicate builder treats it like [exact], which is the only
  /// sensible default for an engine-agnostic model.
  /// {@endtemplate}
  default_,

  /// {@template jetleaf_query_example_string_matcher_exact}
  /// Compare strings exactly (`= value`).
  /// {@endtemplate}
  exact,

  /// {@template jetleaf_query_example_string_matcher_starting}
  /// Match the prefix (`LIKE 'value%'`).
  /// {@endtemplate}
  starting,

  /// {@template jetleaf_query_example_string_matcher_ending}
  /// Match the suffix (`LIKE '%value'`).
  /// {@endtemplate}
  ending,

  /// {@template jetleaf_query_example_string_matcher_containing}
  /// Match a substring (`LIKE '%value%'`).
  /// {@endtemplate}
  containing;

  /// {@template jetleaf_query_example_string_matcher_is_default}
  /// Returns `true` for [default_].
  ///
  /// ### Returns
  /// `true` when no explicit string matching was requested.
  /// {@endtemplate}
  bool isDefault() => this == default_;
}

/// {@template jetleaf_example_property_matcher}
/// Per-property overrides for an [ExampleMatcher].
///
/// A property matcher narrows the global string matching and case sensitivity
/// for one property path. When a property has no matcher, the global settings
/// of [ExampleMatcher] apply.
///
/// ### Usage Example
/// ```dart
/// final matcher = ExampleMatcher.matching()
///     .withMatcher('lastName', ExamplePropertyMatcher.startingWith());
/// ```
///
/// ### See Also
/// - [ExampleMatcher.withMatcher]
/// {@endtemplate}
final class ExamplePropertyMatcher with EqualsAndHashCode {
  /// {@template jetleaf_example_property_matcher_class}
  /// Reflective [Class] handle for [ExamplePropertyMatcher].
  ///
  /// It identifies the type in JetLeaf's materialized runtime registry, so
  /// `Class<ExamplePropertyMatcher>()` comparisons and type lookups work
  /// without mirrors.
  ///
  /// ### See Also
  /// - [ExamplePropertyMatcher]
  /// {@endtemplate}
  static final Class<ExamplePropertyMatcher> CLASS = Class<ExamplePropertyMatcher>(null, PackageNames.DATA);

  /// {@template jetleaf_query_example_property_matcher_string_matcher_field}
  /// The string matching strategy for the property.
  ///
  /// It defaults to [ExampleStringMatcher.default_], which the predicate
  /// builder treats like [ExampleStringMatcher.exact].
  /// {@endtemplate}
  final ExampleStringMatcher _stringMatcher;

  /// {@template jetleaf_query_example_property_matcher_ignore_case_field}
  /// Whether the property comparison ignores case.
  ///
  /// It overrides the global case flag of the enclosing [ExampleMatcher] for
  /// this property only.
  /// {@endtemplate}
  final bool _ignoreCase;

  /// {@template jetleaf_query_example_property_matcher_constructor}
  /// Creates a property matcher.
  ///
  /// ### Parameters
  /// - [stringMatcher]: how string values are matched; defaults to
  ///   [ExampleStringMatcher.default_].
  /// - [ignoreCase]: whether text comparison ignores case.
  ///
  /// {@macro jetleaf_example_property_matcher}
  /// {@endtemplate}
  const ExamplePropertyMatcher({
    ExampleStringMatcher stringMatcher = ExampleStringMatcher.default_,
    bool ignoreCase = false,
  }) : _stringMatcher = stringMatcher,
       _ignoreCase = ignoreCase;

  /// {@template jetleaf_query_example_property_matcher_exact}
  /// Creates an exact property matcher.
  ///
  /// ### Parameters
  /// - [ignoreCase]: whether text comparison ignores case.
  ///
  /// ### Returns
  /// A matcher using [ExampleStringMatcher.exact].
  /// {@endtemplate}
  factory ExamplePropertyMatcher.exact({bool ignoreCase = false}) => ExamplePropertyMatcher(
    stringMatcher: ExampleStringMatcher.exact,
    ignoreCase: ignoreCase,
  );

  /// {@template jetleaf_query_example_property_matcher_starting_with}
  /// Creates a prefix property matcher.
  ///
  /// ### Parameters
  /// - [ignoreCase]: whether text comparison ignores case.
  ///
  /// ### Returns
  /// A matcher using [ExampleStringMatcher.starting].
  /// {@endtemplate}
  factory ExamplePropertyMatcher.startingWith({bool ignoreCase = false}) => ExamplePropertyMatcher(
    stringMatcher: ExampleStringMatcher.starting,
    ignoreCase: ignoreCase,
  );

  /// {@template jetleaf_query_example_property_matcher_ending_with}
  /// Creates a suffix property matcher.
  ///
  /// ### Parameters
  /// - [ignoreCase]: whether text comparison ignores case.
  ///
  /// ### Returns
  /// A matcher using [ExampleStringMatcher.ending].
  /// {@endtemplate}
  factory ExamplePropertyMatcher.endingWith({bool ignoreCase = false}) => ExamplePropertyMatcher(
    stringMatcher: ExampleStringMatcher.ending,
    ignoreCase: ignoreCase,
  );

  /// {@template jetleaf_query_example_property_matcher_containing}
  /// Creates a substring property matcher.
  ///
  /// ### Parameters
  /// - [ignoreCase]: whether text comparison ignores case.
  ///
  /// ### Returns
  /// A matcher using [ExampleStringMatcher.containing].
  /// {@endtemplate}
  factory ExamplePropertyMatcher.containing({bool ignoreCase = false}) => ExamplePropertyMatcher(
    stringMatcher: ExampleStringMatcher.containing,
    ignoreCase: ignoreCase,
  );

  /// {@template jetleaf_query_example_property_matcher_get_string_matcher}
  /// Returns the string matching strategy for the property.
  ///
  /// ### Returns
  /// The strategy supplied at construction.
  /// {@endtemplate}
  ExampleStringMatcher getStringMatcher() => _stringMatcher;

  /// {@template jetleaf_query_example_property_matcher_is_ignore_case}
  /// Returns whether the property comparison ignores case.
  ///
  /// ### Returns
  /// The flag supplied at construction.
  /// {@endtemplate}
  bool isIgnoreCase() => _ignoreCase;

  @override
  List<Object?> equalizedProperties() => [_stringMatcher, _ignoreCase];
}

/// {@template jetleaf_example_matcher}
/// Configures how an [Example] is turned into a predicate.
///
/// A matcher carries:
/// - the [ExampleMatchMode] that combines property predicates;
/// - the global [ExampleStringMatcher] and case-sensitivity flag;
/// - whether `null` probe values are included as `IS NULL` conditions;
/// - the set of ignored property paths;
/// - per-property overrides ([ExamplePropertyMatcher]).
///
/// Matchers are immutable: every `with…` method returns a new matcher. Start
/// from [matching] (`AND`) or [matchingAny] (`OR`) and configure the copy.
///
/// ### Usage Example
/// ```dart
/// final matcher = ExampleMatcher.matching()
///     .withIgnorePaths(['id'])
///     .withStringMatcher(ExampleStringMatcher.containing)
///     .withIgnoreCase();
/// ```
///
/// ### See Also
/// - [Example]
/// - [DefaultExampleMatcher]
/// {@endtemplate}
abstract interface class ExampleMatcher {
  /// {@template jetleaf_example_matcher_class}
  /// Reflective [Class] handle for [ExampleMatcher].
  ///
  /// It identifies the contract in JetLeaf's materialized runtime registry, so
  /// `Class<ExampleMatcher>()` comparisons and type lookups work without
  /// mirrors.
  ///
  /// ### See Also
  /// - [ExampleMatcher]
  /// {@endtemplate}
  static final Class<ExampleMatcher> CLASS = Class<ExampleMatcher>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_query_example_matcher_matching}
  /// Returns a default matcher that combines property predicates with `AND`.
  ///
  /// ### Returns
  /// A matcher in [ExampleMatchMode.all] with exact string matching, case
  /// sensitive comparison, `null` values ignored and no ignored paths.
  /// {@endtemplate}
  static ExampleMatcher matching() => DefaultExampleMatcher();

  /// {@template jetleaf_query_example_matcher_matching_any}
  /// Returns a default matcher that combines property predicates with `OR`.
  ///
  /// ### Returns
  /// A matcher in [ExampleMatchMode.any], otherwise configured like
  /// [matching].
  /// {@endtemplate}
  static ExampleMatcher matchingAny() => DefaultExampleMatcher(matchMode: ExampleMatchMode.any);

  /// {@template jetleaf_query_example_matcher_get_match_mode}
  /// Returns the mode that combines property predicates.
  ///
  /// ### Returns
  /// [ExampleMatchMode.all] or [ExampleMatchMode.any].
  /// {@endtemplate}
  ExampleMatchMode getMatchMode();

  /// {@template jetleaf_query_example_matcher_get_string_matcher}
  /// Returns the global string matching strategy.
  ///
  /// ### Returns
  /// The strategy applied to string properties without a
  /// [ExamplePropertyMatcher].
  /// {@endtemplate}
  ExampleStringMatcher getStringMatcher();

  /// {@template jetleaf_query_example_matcher_is_ignore_case}
  /// Returns whether string comparison ignores case globally.
  ///
  /// ### Returns
  /// `true` when case is ignored for properties without a
  /// [ExamplePropertyMatcher].
  /// {@endtemplate}
  bool isIgnoreCase();

  /// {@template jetleaf_query_example_matcher_is_include_null_values}
  /// Returns whether `null` probe values become `IS NULL` conditions.
  ///
  /// ### Returns
  /// `true` when null values are included, `false` when they are ignored.
  /// {@endtemplate}
  bool isIncludeNullValues();

  /// {@template jetleaf_query_example_matcher_get_ignored_paths}
  /// Returns the property paths excluded from the example.
  ///
  /// ### Returns
  /// An unmodifiable set of property paths.
  /// {@endtemplate}
  Set<String> getIgnoredPaths();

  /// {@template jetleaf_query_example_matcher_get_property_matchers}
  /// Returns the per-property overrides.
  ///
  /// ### Returns
  /// An unmodifiable map from property path to [ExamplePropertyMatcher].
  /// {@endtemplate}
  Map<String, ExamplePropertyMatcher> getPropertyMatchers();

  /// {@template jetleaf_query_example_matcher_with_string_matcher}
  /// Returns a copy using [stringMatcher] globally.
  ///
  /// ### Parameters
  /// - [stringMatcher]: the new global string matching strategy.
  ///
  /// ### Returns
  /// A new matcher; this instance is unchanged.
  /// {@endtemplate}
  ExampleMatcher withStringMatcher(ExampleStringMatcher stringMatcher);

  /// {@template jetleaf_query_example_matcher_with_ignore_case}
  /// Returns a copy with global case sensitivity set to [ignoreCase].
  ///
  /// ### Parameters
  /// - [ignoreCase]: `true` to ignore case; defaults to `true`.
  ///
  /// ### Returns
  /// A new matcher; this instance is unchanged.
  /// {@endtemplate}
  ExampleMatcher withIgnoreCase([bool ignoreCase = true]);

  /// {@template jetleaf_query_example_matcher_with_ignore_null_values}
  /// Returns a copy that ignores `null` probe values.
  ///
  /// This is the default behavior; the method exists to undo
  /// [withIncludeNullValues].
  ///
  /// ### Returns
  /// A new matcher; this instance is unchanged.
  /// {@endtemplate}
  ExampleMatcher withIgnoreNullValues();

  /// {@template jetleaf_query_example_matcher_with_include_null_values}
  /// Returns a copy that turns `null` probe values into `IS NULL` conditions.
  ///
  /// ### Returns
  /// A new matcher; this instance is unchanged.
  /// {@endtemplate}
  ExampleMatcher withIncludeNullValues();

  /// {@template jetleaf_query_example_matcher_with_ignore_paths}
  /// Returns a copy that additionally ignores [paths].
  ///
  /// ### Parameters
  /// - [paths]: property paths to exclude; they are added to the existing set.
  ///
  /// ### Returns
  /// A new matcher; this instance is unchanged.
  /// {@endtemplate}
  ExampleMatcher withIgnorePaths(Iterable<String> paths);

  /// {@template jetleaf_query_example_matcher_with_matcher}
  /// Returns a copy with a per-property override.
  ///
  /// An override for the same [property] replaces the previous one.
  ///
  /// ### Parameters
  /// - [property]: the mapped property path.
  /// - [matcher]: the override to apply to it.
  ///
  /// ### Returns
  /// A new matcher; this instance is unchanged.
  /// {@endtemplate}
  ExampleMatcher withMatcher(String property, ExamplePropertyMatcher matcher);
}
