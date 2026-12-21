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

/// {@template jetleaf_abstract_example_matcher}
/// Shared base for [ExampleMatcher] implementations.
///
/// It implements the `with…` configuration methods in terms of a single
/// abstract [copyWith], so a concrete matcher only stores its fields and
/// decides how to rebuild itself. Collection-valued options are merged rather
/// than replaced.
///
/// ### See Also
/// - [ExampleMatcher]
/// - [DefaultExampleMatcher]
/// {@endtemplate}
abstract class AbstractExampleMatcher implements ExampleMatcher {
  /// {@template jetleaf_query_abstract_example_matcher_constructor}
  /// Creates a base matcher.
  ///
  /// Subclasses provide [copyWith] and the getters.
  ///
  /// {@macro jetleaf_abstract_example_matcher}
  /// {@endtemplate}
  const AbstractExampleMatcher();

  @override
  ExampleMatcher withStringMatcher(ExampleStringMatcher stringMatcher) =>
      copyWith(stringMatcher: stringMatcher);

  @override
  ExampleMatcher withIgnoreCase([bool ignoreCase = true]) =>
      copyWith(ignoreCase: ignoreCase);

  @override
  ExampleMatcher withIgnoreNullValues() => copyWith(includeNullValues: false);

  @override
  ExampleMatcher withIncludeNullValues() => copyWith(includeNullValues: true);

  @override
  ExampleMatcher withIgnorePaths(Iterable<String> paths) =>
      copyWith(ignoredPaths: {...getIgnoredPaths(), ...paths});

  @override
  ExampleMatcher withMatcher(String property, ExamplePropertyMatcher matcher) =>
      copyWith(propertyMatchers: {...getPropertyMatchers(), property: matcher});

  /// {@template jetleaf_query_abstract_example_matcher_copy_with}
  /// Returns a copy with the given fields replaced.
  ///
  /// ### Parameters
  /// - [matchMode]: the combining mode, when changing.
  /// - [stringMatcher]: the global string strategy, when changing.
  /// - [ignoreCase]: the global case-sensitivity flag, when changing.
  /// - [includeNullValues]: the null handling, when changing.
  /// - [ignoredPaths]: the complete ignored-path set, when changing.
  /// - [propertyMatchers]: the complete override map, when changing.
  ///
  /// ### Returns
  /// A new matcher; this instance is unchanged.
  /// {@endtemplate}
  ExampleMatcher copyWith({
    ExampleMatchMode? matchMode,
    ExampleStringMatcher? stringMatcher,
    bool? ignoreCase,
    bool? includeNullValues,
    Set<String>? ignoredPaths,
    Map<String, ExamplePropertyMatcher>? propertyMatchers,
  });
}

/// {@template jetleaf_default_example_matcher}
/// The standard immutable [ExampleMatcher] implementation.
///
/// It stores the combining mode, global string strategy, case flag, null
/// handling, ignored paths and per-property overrides. Every `with…` method
/// inherited from [AbstractExampleMatcher] produces a new instance through
/// [copyWith].
///
/// ### Usage Example
/// ```dart
/// final matcher = DefaultExampleMatcher()
///     .withIgnorePaths(['id'])
///     .withIgnoreCase()
///     .withStringMatcher(ExampleStringMatcher.containing);
/// ```
///
/// ### See Also
/// - [ExampleMatcher]
/// - [AbstractExampleMatcher]
/// {@endtemplate}
final class DefaultExampleMatcher extends AbstractExampleMatcher with EqualsAndHashCode {
  /// {@template jetleaf_default_example_matcher_class}
  /// Reflective [Class] handle for [DefaultExampleMatcher].
  ///
  /// It identifies the type in JetLeaf's materialized runtime registry, so
  /// `Class<DefaultExampleMatcher>()` comparisons and type lookups work without
  /// mirrors.
  ///
  /// ### See Also
  /// - [DefaultExampleMatcher]
  /// {@endtemplate}
  static final Class<DefaultExampleMatcher> CLASS = Class<DefaultExampleMatcher>(null, PackageNames.DATA);

  /// {@template jetleaf_query_default_example_matcher_match_mode_field}
  /// The mode that combines property predicates.
  /// {@endtemplate}
  final ExampleMatchMode _matchMode;

  /// {@template jetleaf_query_default_example_matcher_string_matcher_field}
  /// The global string matching strategy.
  /// {@endtemplate}
  final ExampleStringMatcher _stringMatcher;

  /// {@template jetleaf_query_default_example_matcher_ignore_case_field}
  /// Whether text comparison ignores case globally.
  /// {@endtemplate}
  final bool _ignoreCase;

  /// {@template jetleaf_query_default_example_matcher_include_null_values_field}
  /// Whether `null` probe values become `IS NULL` conditions.
  /// {@endtemplate}
  final bool _includeNullValues;

  /// {@template jetleaf_query_default_example_matcher_ignored_paths_field}
  /// The excluded property paths.
  /// {@endtemplate}
  final Set<String> _ignoredPaths;

  /// {@template jetleaf_query_default_example_matcher_property_matchers_field}
  /// Per-property overrides.
  /// {@endtemplate}
  final Map<String, ExamplePropertyMatcher> _propertyMatchers;

  /// {@template jetleaf_query_default_example_matcher_constructor}
  /// Creates a matcher.
  ///
  /// ### Parameters
  /// - [matchMode]: how property predicates combine; defaults to
  ///   [ExampleMatchMode.all].
  /// - [stringMatcher]: the global string strategy; defaults to
  ///   [ExampleStringMatcher.default_].
  /// - [ignoreCase]: whether text comparison ignores case.
  /// - [includeNullValues]: whether `null` probe values are included.
  /// - [ignoredPaths]: property paths to exclude.
  /// - [propertyMatchers]: per-property overrides.
  ///
  /// {@macro jetleaf_default_example_matcher}
  /// {@endtemplate}
  DefaultExampleMatcher({
    ExampleMatchMode matchMode = ExampleMatchMode.all,
    ExampleStringMatcher stringMatcher = ExampleStringMatcher.default_,
    bool ignoreCase = false,
    bool includeNullValues = false,
    Set<String> ignoredPaths = const {},
    Map<String, ExamplePropertyMatcher> propertyMatchers = const {},
  }) : _matchMode = matchMode,
       _stringMatcher = stringMatcher,
       _ignoreCase = ignoreCase,
       _includeNullValues = includeNullValues,
       _ignoredPaths = Set.unmodifiable(ignoredPaths),
       _propertyMatchers = Map.unmodifiable(propertyMatchers);

  @override
  ExampleMatchMode getMatchMode() => _matchMode;

  @override
  ExampleStringMatcher getStringMatcher() => _stringMatcher;

  @override
  bool isIgnoreCase() => _ignoreCase;

  @override
  bool isIncludeNullValues() => _includeNullValues;

  @override
  Set<String> getIgnoredPaths() => _ignoredPaths;

  @override
  Map<String, ExamplePropertyMatcher> getPropertyMatchers() => _propertyMatchers;

  @override
  ExampleMatcher copyWith({
    ExampleMatchMode? matchMode,
    ExampleStringMatcher? stringMatcher,
    bool? ignoreCase,
    bool? includeNullValues,
    Set<String>? ignoredPaths,
    Map<String, ExamplePropertyMatcher>? propertyMatchers,
  }) => DefaultExampleMatcher(
    matchMode: matchMode ?? _matchMode,
    stringMatcher: stringMatcher ?? _stringMatcher,
    ignoreCase: ignoreCase ?? _ignoreCase,
    includeNullValues: includeNullValues ?? _includeNullValues,
    ignoredPaths: ignoredPaths ?? _ignoredPaths,
    propertyMatchers: propertyMatchers ?? _propertyMatchers,
  );

  @override
  List<Object?> equalizedProperties() => [
    _matchMode,
    _stringMatcher,
    _ignoreCase,
    _includeNullValues,
    _ignoredPaths,
    _propertyMatchers,
  ];
}
