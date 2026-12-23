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

import '../../exception/mapping_exception.dart';
import '../../mapping/column_metadata.dart';
import '../../mapping/default_entity_metadata_registry.dart';
import '../../mapping/entity_metadata.dart';
import '../../mapping/entity_metadata_registry.dart';
import '../../mapping/relationship_metadata.dart';
import '../../paging/sort.dart';
import '../part.dart';
import '../part_tree.dart';
import '../query_criteria.dart';
import 'jql_ast.dart';

/// {@template jetleaf_jql_set_clause}
/// One resolved `SET` assignment of a JQL `UPDATE`.
///
/// The property path has already been resolved through [EntityMetadata], so it
/// is a dotted Dart property path such as `email` or `address.city`. The value
/// is the bound operand, with `:name` parameters already replaced.
///
/// ### See Also
/// - [JqlQuery]
/// {@endtemplate}
final class JqlSetClause with EqualsAndHashCode {
  /// {@template jetleaf_jql_set_clause_property}
  /// The resolved property path to assign.
  /// {@endtemplate}
  final String property;

  /// {@template jetleaf_jql_set_clause_value}
  /// The bound value to assign.
  /// {@endtemplate}
  final Object? value;

  /// {@template jetleaf_jql_set_clause_constructor}
  /// Creates a resolved assignment.
  ///
  /// ### Parameters
  /// - [property]: the resolved property path.
  /// - [value]: the bound value.
  /// {@endtemplate}
  const JqlSetClause({required this.property, required this.value});

  @override
  List<Object?> equalizedProperties() => [property, value];
}

/// {@template jetleaf_jql_query}
/// The result of translating a [JqlStatement] against entity metadata.
///
/// It pairs the [QueryCriteria] a dialect can render (predicate, ordered
/// values, sort, bounds) with the resolved `SET` clauses of an update. Select
/// and delete statements have no assignments.
///
/// ### Contract and invariants
/// - [criteria]'s metadata is the metadata the translation was given.
/// - [criteria]'s values line up one-to-one with the parts of its predicate,
///   in depth-first order.
/// - [assignments] is empty unless the statement was an `UPDATE`.
///
/// ### See Also
/// - [JqlTranslator]
/// {@endtemplate}
final class JqlQuery with EqualsAndHashCode {
  /// {@template jetleaf_jql_query_criteria}
  /// The dialect-agnostic criteria.
  /// {@endtemplate}
  final QueryCriteria criteria;

  /// {@template jetleaf_jql_query_assignments}
  /// The resolved `SET` clauses, in declaration order.
  /// {@endtemplate}
  final List<JqlSetClause> assignments;

  /// {@template jetleaf_jql_query_constructor}
  /// Creates a translation result.
  ///
  /// ### Parameters
  /// - [criteria]: the rendered-able criteria.
  /// - [assignments]: the resolved update assignments; defaults to empty.
  /// {@endtemplate}
  JqlQuery({required this.criteria, List<JqlSetClause> assignments = const []})
      : assignments = List.unmodifiable(assignments);

  /// {@template jetleaf_jql_query_is_update}
  /// Whether the statement was an `UPDATE`.
  /// {@endtemplate}
  bool isUpdate() => criteria.getType() == QueryType.update;

  @override
  List<Object?> equalizedProperties() => [criteria, assignments];
}

/// {@template jetleaf_jql_translator}
/// Turns a parsed [JqlStatement] into a [JqlQuery].
///
/// The translator is where JQL meets the entity model:
/// - the `FROM`/`UPDATE`/`DELETE` entity is checked against [EntityMetadata];
/// - each property path is resolved to a column (including embedded paths such
///   as `address.city`) or a relationship path (`owner.email`);
/// - named parameters are replaced with the values bound by the caller;
/// - `NOT` is pushed down to the leaves, so the resulting [Criterion] tree uses
///   only [PartCriterion] and [CompositeCriterion] - the two nodes dialects
///   understand;
/// - `ORDER BY`, `LIMIT` and `OFFSET` become [Sort], limit and offset.
///
/// Unsupported constructs are rejected earlier, by the parser. Translation
/// errors are always [QueryDerivationException]s naming the offending path or
/// parameter.
///
/// ### See Also
/// - [JqlParser]
/// - [QueryCriteria]
/// {@endtemplate}
final class JqlTranslator {
  /// {@template jetleaf_jql_translator_translate}
  /// Translates [statement] for [metadata].
  ///
  /// ### Parameters
  /// - [statement]: the parsed statement.
  /// - [metadata]: the entity the repository manages.
  /// - [named]: the bound named values, keyed without `:`.
  /// - [registry]: resolves relationship targets; defaults to the shared
  ///   registry.
  /// - [methodName]: the repository method name, for diagnostics.
  ///
  /// ### Returns
  /// The translated [JqlQuery].
  ///
  /// ### Throws
  /// [QueryDerivationException] when the entity, a property path or a
  /// parameter cannot be resolved.
  /// {@endtemplate}
  static JqlQuery translate(
    JqlStatement statement, {
    required EntityMetadata<dynamic> metadata,
    required Map<String, Object?> named,
    EntityMetadataRegistry? registry,
    String? methodName,
  }) {
    final effectiveRegistry = registry ?? DefaultEntityMetadataRegistry.instance;
    final context = _JqlTranslationContext(
      metadata: metadata,
      registry: effectiveRegistry,
      named: named,
      methodName: methodName,
    );

    switch (statement) {
      case JqlSelect():
        context.validateEntity(statement.entity);
        context.alias = statement.alias;
        context.validateProjection(statement.projection);
        final predicate = context.buildPositive(statement.where);
        final sort = Sort.by([
          for (final order in statement.orders)
            SortOrder(
              context.resolvePath(order.property),
              direction: order.ascending ? SortDirection.ASC : SortDirection.DESC,
            ),
        ]);
        return JqlQuery(
          criteria: QueryCriteria.select(
            metadata: metadata,
            predicate: predicate,
            values: context.values,
            sort: sort,
            limit: statement.limit,
            offset: statement.offset,
            distinct: statement.distinct,
          ),
        );
      case JqlDelete():
        context.validateEntity(statement.entity);
        context.alias = statement.alias;
        final predicate = context.buildPositive(statement.where);
        return JqlQuery(
          criteria: QueryCriteria.delete(
            metadata: metadata,
            predicate: predicate,
            values: context.values,
          ),
        );
      case JqlUpdate():
        context.validateEntity(statement.entity);
        context.alias = statement.alias;
        final predicate = context.buildPositive(statement.where);
        final whereValues = List<Object?>.of(context.values);
        final assignments = <JqlSetClause>[
          for (final assignment in statement.assignments)
            JqlSetClause(
              property: context.resolveAssignablePath(assignment.property),
              value: assignment.value.resolve(named, methodName: methodName),
            ),
        ];
        return JqlQuery(
          criteria: QueryCriteria(
            metadata: metadata,
            type: QueryType.update,
            predicate: predicate,
            values: whereValues,
          ),
          assignments: assignments,
        );
    }
  }
}

/// {@template jetleaf_jql_translation_context}
/// Mutable state of one translation: the entity, alias, bound values and the
/// ordered bind list being built.
///
/// It is private to [JqlTranslator.translate]; one instance handles one
/// statement.
/// {@endtemplate}
final class _JqlTranslationContext {
  /// {@template jetleaf_jql_translation_context_metadata}
  /// The root entity metadata.
  /// {@endtemplate}
  final EntityMetadata<dynamic> metadata;

  /// {@template jetleaf_jql_translation_context_registry}
  /// Resolves relationship targets.
  /// {@endtemplate}
  final EntityMetadataRegistry registry;

  /// {@template jetleaf_jql_translation_context_named}
  /// The bound named values.
  /// {@endtemplate}
  final Map<String, Object?> named;

  /// {@template jetleaf_jql_translation_context_method_name}
  /// Optional method name for diagnostics.
  /// {@endtemplate}
  final String? methodName;

  /// {@template jetleaf_jql_translation_context_alias}
  /// The statement alias, set before the predicate is translated.
  /// {@endtemplate}
  String? alias;

  /// {@template jetleaf_jql_translation_context_values}
  /// Ordered bind values, appended as leaves are built.
  /// {@endtemplate}
  final List<Object?> values = [];

  /// {@template jetleaf_jql_translation_context_constructor}
  /// Creates a context.
  ///
  /// ### Parameters
  /// - [metadata]: the root entity.
  /// - [registry]: the relationship resolver.
  /// - [named]: the bound named values.
  /// - [methodName]: the optional method name.
  /// {@endtemplate}
  _JqlTranslationContext({
    required this.metadata,
    required this.registry,
    required this.named,
    this.methodName,
  });

  /// {@template jetleaf_jql_translation_context_validate_entity}
  /// Checks that [entity] names the metadata's entity.
  ///
  /// Both the simple class name and the table name are accepted, ignoring
  /// case.
  ///
  /// ### Throws
  /// [QueryDerivationException] when it names something else.
  /// {@endtemplate}
  void validateEntity(String entity) {
    final lower = entity.toLowerCase();
    if (lower == metadata.getSimpleName().toLowerCase() ||
        lower == metadata.getTableName().toLowerCase()) {
      return;
    }
    throw QueryDerivationException(
      'JQL statement targets "$entity" but the repository manages '
      '${metadata.getSimpleName()}',
      methodName: methodName,
    );
  }

  /// {@template jetleaf_jql_translation_context_validate_projection}
  /// Validates the raw `SELECT` projection tokens.
  ///
  /// Only `*` and the entity alias/name are supported, because [QueryCriteria]
  /// has no per-column projection. Anything else is rejected rather than
  /// silently widened to every column.
  ///
  /// ### Throws
  /// [QueryDerivationException] for a function, an explicit column list or any
  /// other unsupported projection.
  /// {@endtemplate}
  void validateProjection(List<String> projection) {
    final text = projection.join();
    if (text == '*') {
      return;
    }
    if (projection.length == 1) {
      final only = projection.single;
      if (only == alias || only.toLowerCase() == metadata.getSimpleName().toLowerCase()) {
        return;
      }
    }
    if (text.contains('(')) {
      if (projection.any((token) => token.toUpperCase() == 'SELECT')) {
        throw QueryDerivationException(
          'Unsupported JQL construct: subquery in the SELECT projection',
          methodName: methodName,
        );
      }
      throw QueryDerivationException(
        'Unsupported JQL construct: function or aggregate in the SELECT '
        'projection ("$text")',
        methodName: methodName,
      );
    }
    throw QueryDerivationException(
      'Unsupported JQL construct: explicit projection list ("$text"); use '
      'SELECT * or SELECT <alias>',
      methodName: methodName,
    );
  }

  /// {@template jetleaf_jql_translation_context_build_positive}
  /// Translates [expression] without an enclosing negation.
  ///
  /// ### Returns
  /// The criterion tree, or `null` for an absent expression.
  /// {@endtemplate}
  Criterion? buildPositive(JqlExpression? expression) {
    if (expression == null) {
      return null;
    }
    return _positive(expression);
  }

  /// {@template jetleaf_jql_translation_context_positive}
  /// Translates one expression with positive polarity.
  ///
  /// A parenthesized group is unwrapped, a logical node becomes a composite,
  /// and a negation delegates to [_negated].
  /// {@endtemplate}
  Criterion _positive(JqlExpression expression) {
    switch (expression) {
      case JqlParenthesized():
        return _positive(expression.inner);
      case JqlLogical():
        final children = [for (final child in expression.children) _positive(child)];
        return _collapse(children, isOr: !expression.isAnd);
      case JqlNot():
        return _negated(expression.operand);
      case JqlPredicate():
        return _leaf(expression);
    }
  }

  /// {@template jetleaf_jql_translation_context_negated}
  /// Translates one expression with negative polarity.
  ///
  /// Negation is pushed to the leaves so the result only uses the criterion
  /// nodes every dialect renders:
  /// - `NOT (a AND b)` becomes `NOT a OR NOT b` (and the dual);
  /// - `NOT NOT a` becomes `a`;
  /// - a leaf uses the inverse operator, or, for `BETWEEN`, an `OR` of the two
  ///   out-of-range comparisons.
  ///
  /// The order of leaves - and therefore of bound values - is preserved.
  /// {@endtemplate}
  Criterion _negated(JqlExpression expression) {
    switch (expression) {
      case JqlParenthesized():
        return _negated(expression.inner);
      case JqlNot():
        return _positive(expression.operand);
      case JqlLogical():
        final children = [for (final child in expression.children) _negated(child)];
        return _collapse(children, isOr: expression.isAnd);
      case JqlPredicate():
        return _negatedLeaf(expression);
    }
  }

  /// {@template jetleaf_jql_translation_context_collapse}
  /// Wraps [children] in a composite, collapsing a single child.
  /// {@endtemplate}
  Criterion _collapse(List<Criterion> children, {required bool isOr}) {
    if (children.length == 1) {
      return children.single;
    }
    return CompositeCriterion(isOr: isOr, children: List.unmodifiable(children));
  }

  /// {@template jetleaf_jql_translation_context_leaf}
  /// Builds a leaf criterion and appends its bound values in order.
  ///
  /// For `IN`, a single operand is passed through (it is expected to be an
  /// iterable) while several literals are combined into one list operand,
  /// because [PartOperator.in_] consumes exactly one argument.
  /// {@endtemplate}
  Criterion _leaf(JqlPredicate predicate) {
    final property = resolvePath(predicate.path);
    final operandValues = _operandValues(predicate);
    values.addAll(operandValues);
    return PartCriterion(Part(property: property, operator: predicate.operator));
  }

  /// {@template jetleaf_jql_translation_context_negated_leaf}
  /// Builds the negation of a leaf criterion.
  ///
  /// `BETWEEN` is expanded to `(< lower OR > upper)`; every other operator has
  /// a direct inverse.
  /// {@endtemplate}
  Criterion _negatedLeaf(JqlPredicate predicate) {
    final property = resolvePath(predicate.path);

    if (predicate.operator == PartOperator.between) {
      final lower = predicate.values[0].resolve(named, methodName: methodName);
      final upper = predicate.values[1].resolve(named, methodName: methodName);
      values
        ..add(lower)
        ..add(upper);
      return CompositeCriterion.or([
        PartCriterion(Part(property: property, operator: PartOperator.lessThan)),
        PartCriterion(Part(property: property, operator: PartOperator.greaterThan)),
      ]);
    }

    final inverse = _inverseOf(predicate.operator);
    final operandValues = _operandValues(predicate);
    values.addAll(operandValues);
    return PartCriterion(Part(property: property, operator: inverse));
  }

  /// {@template jetleaf_jql_translation_context_operand_values}
  /// Resolves the operands of [predicate] in binding order.
  /// {@endtemplate}
  List<Object?> _operandValues(JqlPredicate predicate) {
    if (predicate.operator.isNullTest() ||
        predicate.operator.isBooleanLiteral()) {
      return const [];
    }
    if (predicate.operator == PartOperator.between) {
      return [
        predicate.values[0].resolve(named, methodName: methodName),
        predicate.values[1].resolve(named, methodName: methodName),
      ];
    }
    if (predicate.operator == PartOperator.in_ ||
        predicate.operator == PartOperator.notIn) {
      if (predicate.values.length == 1) {
        return [predicate.values.single.resolve(named, methodName: methodName)];
      }
      return [
        [
          for (final value in predicate.values)
            value.resolve(named, methodName: methodName),
        ],
      ];
    }
    return [predicate.values.single.resolve(named, methodName: methodName)];
  }

  /// {@template jetleaf_jql_translation_context_inverse_of}
  /// Returns the logical inverse of [operator].
  ///
  /// `BETWEEN` has no single inverse and is handled separately.
  /// {@endtemplate}
  PartOperator _inverseOf(PartOperator operator) => switch (operator) {
        PartOperator.equals => PartOperator.notEquals,
        PartOperator.notEquals => PartOperator.equals,
        PartOperator.like => PartOperator.notLike,
        PartOperator.notLike => PartOperator.like,
        PartOperator.greaterThan => PartOperator.lessThanEqual,
        PartOperator.greaterThanEqual => PartOperator.lessThan,
        PartOperator.lessThan => PartOperator.greaterThanEqual,
        PartOperator.lessThanEqual => PartOperator.greaterThan,
        PartOperator.in_ => PartOperator.notIn,
        PartOperator.notIn => PartOperator.in_,
        PartOperator.isNull => PartOperator.isNotNull,
        PartOperator.isNotNull => PartOperator.isNull,
        PartOperator.isTrue => PartOperator.isFalse,
        PartOperator.isFalse => PartOperator.isTrue,
        PartOperator.between => PartOperator.between,
        _ => throw QueryDerivationException(
            'JQL cannot negate operator "${operator.getOperatorName()}"',
            methodName: methodName,
          ),
      };

  /// {@template jetleaf_jql_translation_context_resolve_path}
  /// Resolves a raw JQL property path against the entity metadata.
  ///
  /// A leading qualifier is removed when it is the statement alias or the
  /// entity name. The remainder is matched first as one flattened column (so
  /// embedded paths such as `address.city` resolve directly), then segment by
  /// segment: a column must be last, while a relationship continues the walk
  /// on the target entity's metadata.
  ///
  /// ### Returns
  /// The resolved dotted path, ready for [Part].
  ///
  /// ### Throws
  /// [QueryDerivationException] when a segment matches no property or a
  /// non-relationship segment is followed by more segments.
  /// {@endtemplate}
  String resolvePath(String raw) {
    final segments = raw.split('.');
    var start = 0;
    if (segments.length > 1) {
      final head = segments.first;
      if ((alias != null && head.toLowerCase() == alias!.toLowerCase()) ||
          head.toLowerCase() == metadata.getSimpleName().toLowerCase()) {
        start = 1;
      }
    }

    final rest = segments.sublist(start);
    if (rest.isEmpty) {
      throw QueryDerivationException(
        'JQL property path "$raw" has no property after the alias',
        methodName: methodName,
      );
    }

    final direct = _findColumn(metadata, rest.join('.'));
    if (direct != null) {
      return direct.getProperty();
    }

    var current = metadata;
    final resolved = <String>[];
    for (var index = 0; index < rest.length; index++) {
      final segment = rest[index];
      final column = _findColumn(current, segment);
      final relationship = _findRelationship(current, segment);

      if (column != null) {
        if (index != rest.length - 1) {
          throw QueryDerivationException(
            'JQL property "${column.getProperty()}" on '
            '${current.getSimpleName()} is not navigable in "$raw"',
            methodName: methodName,
          );
        }
        resolved.add(column.getProperty());
        return resolved.join('.');
      }

      if (relationship != null) {
        resolved.add(relationship.getProperty());
        current = _targetOf(relationship);
        continue;
      }

      final remainder = rest.sublist(index).join('.');
      final embedded = _findColumn(current, remainder);
      if (embedded != null) {
        resolved.add(embedded.getProperty());
        return resolved.join('.');
      }

      throw QueryDerivationException(
        'No JQL property "$segment" on ${current.getSimpleName()} '
        '(resolving "$raw")',
        methodName: methodName,
      );
    }

    throw QueryDerivationException(
      'JQL property path "$raw" does not end in a column',
      methodName: methodName,
    );
  }

  /// {@template jetleaf_jql_translation_context_resolve_assignable_path}
  /// Resolves a `SET` target and requires it to be a writable column.
  ///
  /// ### Throws
  /// [QueryDerivationException] when the path is a relationship or an unknown
  /// property.
  /// {@endtemplate}
  String resolveAssignablePath(String raw) {
    final property = resolvePath(raw);
    final column = metadata.getColumnByProperty(property);
    if (column == null) {
      throw QueryDerivationException(
        'JQL cannot assign to "$raw": it does not resolve to a column on '
        '${metadata.getSimpleName()}',
        methodName: methodName,
      );
    }
    return property;
  }

  /// {@template jetleaf_jql_translation_context_find_column}
  /// Finds a column by property, exact first then case-insensitively.
  /// {@endtemplate}
  ColumnMetadata? _findColumn(EntityMetadata<dynamic> entity, String segment) {
    final exact = entity.getColumnByProperty(segment);
    if (exact != null) {
      return exact;
    }
    final lower = segment.toLowerCase();
    for (final column in entity.getColumns()) {
      if (column.getProperty().toLowerCase() == lower) {
        return column;
      }
    }
    return null;
  }

  /// {@template jetleaf_jql_translation_context_find_relationship}
  /// Finds a relationship by property, exact first then case-insensitively.
  /// {@endtemplate}
  RelationshipMetadata? _findRelationship(
    EntityMetadata<dynamic> entity,
    String segment,
  ) {
    final exact = entity.getRelationshipByProperty(segment);
    if (exact != null) {
      return exact;
    }
    final lower = segment.toLowerCase();
    for (final relationship in entity.getRelationships()) {
      if (relationship.getProperty().toLowerCase() == lower) {
        return relationship;
      }
    }
    return null;
  }

  /// {@template jetleaf_jql_translation_context_target_of}
  /// Resolves the metadata of a relationship target.
  ///
  /// ### Throws
  /// [QueryDerivationException] when the registry cannot resolve the target.
  /// {@endtemplate}
  EntityMetadata<dynamic> _targetOf(RelationshipMetadata relationship) {
    try {
      return registry.getForType(relationship.getTargetEntity());
    } on Object catch (error) {
      throw QueryDerivationException(
        'Cannot resolve JQL relationship "${relationship.getProperty()}" '
        '(target ${relationship.getTargetEntity()}): $error',
        methodName: methodName,
      );
    }
  }
}
