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

import '../../mapping/entity_metadata.dart';
import '../part.dart';
import '../part_tree.dart';
import './example.dart';
import './example_matcher.dart';
import './example_predicate.dart';

/// {@template jetleaf_example_predicate_builder}
/// Turns an [Example] into an [ExamplePredicate] against entity metadata.
///
/// The builder walks the mapped columns in metadata order. For each column it
/// reads the probe value, applies the matcher, and appends:
/// - an `IS NULL` part when the value is `null` and the matcher includes nulls;
/// - a comparison part otherwise, with the value appended to the bind list.
///
/// Property predicates are combined with `AND` for [ExampleMatchMode.all] and
/// `OR` for [ExampleMatchMode.any]. A single predicate is kept as-is instead of
/// being wrapped in a one-child composite, and an example that selects nothing
/// yields an unrestricted predicate.
///
/// ### Probe sources
/// A `Map` probe is read by key: only keys present in the map are considered,
/// so an absent key is not treated as `null` even when null values are
/// included. Any other probe is read through
/// [EntityMetadata.readAttribute], which needs reflective field accessors in
/// the metadata.
///
/// ### Limitations
/// Only top-level mapped columns are supported. Property paths that navigate a
/// relationship are not resolved, because the builder would need a metadata
/// registry to describe the target entity.
///
/// ### Usage Example
/// ```dart
/// final predicate = const ExamplePredicateBuilder().build(
///   Example.forValues({'lastName': 'Ada'}),
///   metadata,
/// );
/// final criteria = predicate.toQueryCriteria(metadata, limit: 10);
/// ```
///
/// ### See Also
/// - [Example]
/// - [ExampleMatcher]
/// - [ExamplePredicate]
/// {@endtemplate}
final class ExamplePredicateBuilder with EqualsAndHashCode {
  /// {@template jetleaf_example_predicate_builder_class}
  /// Reflective [Class] handle for [ExamplePredicateBuilder].
  ///
  /// It identifies the type in JetLeaf's materialized runtime registry, so
  /// `Class<ExamplePredicateBuilder>()` comparisons and type lookups work
  /// without mirrors.
  ///
  /// ### See Also
  /// - [ExamplePredicateBuilder]
  /// {@endtemplate}
  static final Class<ExamplePredicateBuilder> CLASS = Class<ExamplePredicateBuilder>(null, PackageNames.DATA);

  /// {@template jetleaf_query_example_predicate_builder_constructor}
  /// Creates a stateless builder.
  ///
  /// {@macro jetleaf_example_predicate_builder}
  /// {@endtemplate}
  const ExamplePredicateBuilder();

  /// {@template jetleaf_query_example_predicate_builder_build}
  /// Materializes [example] against [metadata].
  ///
  /// ### Parameters
  /// - [example]: the probe and matcher to turn into a predicate.
  /// - [metadata]: the entity that supplies mapped columns and, for typed
  ///   probes, reflective field accessors.
  ///
  /// ### Returns
  /// The criterion tree and its ordered bind values. It is unrestricted when
  /// the probe selects no property.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when the matcher names a property matcher for
  /// a path that is not a mapped column.
  /// {@endtemplate}
  ExamplePredicate build<T>(Example<T> example, EntityMetadata<dynamic> metadata) {
    final matcher = example.getMatcher();
    final probe = example.getProbe();

    for (final property in matcher.getPropertyMatchers().keys) {
      if (metadata.getColumnByProperty(property) == null) {
        throw IllegalArgumentException(
          'Property "$property" is not a mapped column on '
          '${metadata.getSimpleName()}; ExamplePredicateBuilder only supports '
          'top-level columns',
        );
      }
    }

    final isMapProbe = probe is Map;
    final criteria = <Criterion>[];
    final values = <Object?>[];

    for (final column in metadata.getColumns()) {
      final property = column.getProperty();
      if (matcher.getIgnoredPaths().contains(property)) continue;

      final Object? value;
      if (isMapProbe) {
        if (!probe.containsKey(property)) continue;
        value = probe[property];
      } else {
        value = metadata.readAttribute(probe, property);
      }

      if (value == null && !matcher.isIncludeNullValues()) continue;

      if (value == null) {
        criteria.add(PartCriterion(Part(property: property, operator: PartOperator.isNull)));
        continue;
      }

      final propertyMatcher = matcher.getPropertyMatchers()[property];
      final stringMatcher = propertyMatcher?.getStringMatcher() ?? matcher.getStringMatcher();
      final ignoreCase = propertyMatcher?.isIgnoreCase() ?? matcher.isIgnoreCase();

      criteria.add(
        PartCriterion(
          Part(
            property: property,
            operator: _operatorFor(value, stringMatcher),
            ignoreCase: ignoreCase,
          ),
        ),
      );
      values.add(value);
    }

    if (criteria.isEmpty) return const ExamplePredicate();

    final Criterion criterion = criteria.length == 1
        ? criteria.first
        : matcher.getMatchMode().isAny()
        ? CompositeCriterion.or(criteria)
        : CompositeCriterion.and(criteria);

    return ExamplePredicate(
      criterion: criterion,
      values: List.unmodifiable(values),
    );
  }

  /// {@template jetleaf_query_example_predicate_builder_operator_for}
  /// Maps a probe value and string strategy to a criterion operator.
  ///
  /// String values honor [matcher]; every other value uses equality, because
  /// the pattern strategies only make sense for text.
  ///
  /// ### Parameters
  /// - [value]: the probe value.
  /// - [matcher]: the effective string strategy.
  ///
  /// ### Returns
  /// The operator for the part.
  /// {@endtemplate}
  static PartOperator _operatorFor(Object? value, ExampleStringMatcher matcher) {
    if (value is! String) return PartOperator.equals;

    return switch (matcher) {
      ExampleStringMatcher.default_ ||
      ExampleStringMatcher.exact => PartOperator.equals,
      ExampleStringMatcher.starting => PartOperator.startingWith,
      ExampleStringMatcher.ending => PartOperator.endingWith,
      ExampleStringMatcher.containing => PartOperator.containing,
    };
  }

  @override
  List<Object?> equalizedProperties() => const [];
}
