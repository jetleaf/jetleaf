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
import '../part.dart';

/// {@template jetleaf_jql_statement}
/// One parsed JQL statement.
///
/// JQL (Jetleaf Query Language) is the small query language accepted in a
/// non-native `@Query` annotation. The parser turns the text into this
/// three-member hierarchy - [JqlSelect], [JqlUpdate] and [JqlDelete] - and the
/// translator then resolves entity properties and turns it into criteria.
///
/// ### Contract and invariants
/// - The hierarchy is sealed: exactly one of the three statement kinds exists.
/// - A statement is pure data: it holds unresolved property paths and
///   [JqlValue] operands, never bound values.
///
/// ### See Also
/// - [JqlPredicate]
/// - [JqlValue]
/// {@endtemplate}
sealed class JqlStatement with EqualsAndHashCode {
  /// {@template jetleaf_jql_statement_constructor}
  /// Creates a statement node.
  ///
  /// Only the subclasses are instantiable because the hierarchy is sealed.
  ///
  /// {@macro jetleaf_jql_statement}
  /// {@endtemplate}
  const JqlStatement();
}

/// {@template jetleaf_jql_select}
/// A parsed `SELECT` statement.
///
/// It carries the raw projection tokens (validated by the translator), the
/// optional distinct flag, the entity name and alias, the optional predicate,
/// the ordering and the row bounds.
///
/// ### See Also
/// - [JqlStatement]
/// - [JqlOrder]
/// {@endtemplate}
final class JqlSelect extends JqlStatement {
  /// {@template jetleaf_jql_select_projection}
  /// The raw tokens between `SELECT` and `FROM`.
  ///
  /// The parser keeps them verbatim because the alias they may name is only
  /// known once the `FROM` clause is read. The translator accepts `*` or the
  /// entity alias/name and rejects everything else.
  /// {@endtemplate}
  final List<String> projection;

  /// {@template jetleaf_jql_select_distinct}
  /// Whether the statement asked for `SELECT DISTINCT`.
  /// {@endtemplate}
  final bool distinct;

  /// {@template jetleaf_jql_select_entity}
  /// The entity name written after `FROM`.
  /// {@endtemplate}
  final String entity;

  /// {@template jetleaf_jql_select_alias}
  /// The optional alias (`FROM User u` or `FROM User AS u`).
  /// {@endtemplate}
  final String? alias;

  /// {@template jetleaf_jql_select_where}
  /// The optional predicate, or `null` when the statement has no `WHERE`.
  /// {@endtemplate}
  final JqlExpression? where;

  /// {@template jetleaf_jql_select_orders}
  /// The `ORDER BY` entries, in declaration order.
  /// {@endtemplate}
  final List<JqlOrder> orders;

  /// {@template jetleaf_jql_select_limit}
  /// The `LIMIT` value, or `null`.
  /// {@endtemplate}
  final int? limit;

  /// {@template jetleaf_jql_select_offset}
  /// The `OFFSET` value, or `null`.
  /// {@endtemplate}
  final int? offset;

  /// {@template jetleaf_jql_select_constructor}
  /// Creates a parsed select statement.
  ///
  /// ### Parameters
  /// - [projection]: raw projection tokens.
  /// - [distinct]: whether `DISTINCT` was written.
  /// - [entity]: the entity name.
  /// - [alias]: the optional alias.
  /// - [where]: the optional predicate.
  /// - [orders]: the ordering entries.
  /// - [limit], [offset]: optional row bounds.
  /// {@endtemplate}
  const JqlSelect({
    required this.projection,
    required this.distinct,
    required this.entity,
    this.alias,
    this.where,
    this.orders = const [],
    this.limit,
    this.offset,
  });

  @override
  List<Object?> equalizedProperties() =>
      [projection, distinct, entity, alias, where, orders, limit, offset];
}

/// {@template jetleaf_jql_update}
/// A parsed `UPDATE` statement.
///
/// It carries the target entity and alias, the `SET` assignments and an
/// optional predicate. A modifying `@Query` is executed through this node so
/// SQL and document stores share one interpretation.
///
/// ### See Also
/// - [JqlAssignment]
/// - [JqlStatement]
/// {@endtemplate}
final class JqlUpdate extends JqlStatement {
  /// {@template jetleaf_jql_update_entity}
  /// The entity name written after `UPDATE`.
  /// {@endtemplate}
  final String entity;

  /// {@template jetleaf_jql_update_alias}
  /// The optional alias.
  /// {@endtemplate}
  final String? alias;

  /// {@template jetleaf_jql_update_assignments}
  /// The `SET` assignments, in declaration order.
  ///
  /// Order matters: the bound values are consumed in this order when the
  /// statement is rendered.
  /// {@endtemplate}
  final List<JqlAssignment> assignments;

  /// {@template jetleaf_jql_update_where}
  /// The optional predicate, or `null`.
  /// {@endtemplate}
  final JqlExpression? where;

  /// {@template jetleaf_jql_update_constructor}
  /// Creates a parsed update statement.
  ///
  /// ### Parameters
  /// - [entity]: the entity name.
  /// - [alias]: the optional alias.
  /// - [assignments]: the `SET` assignments.
  /// - [where]: the optional predicate.
  /// {@endtemplate}
  const JqlUpdate({
    required this.entity,
    this.alias,
    required this.assignments,
    this.where,
  });

  @override
  List<Object?> equalizedProperties() => [entity, alias, assignments, where];
}

/// {@template jetleaf_jql_delete}
/// A parsed `DELETE` statement.
///
/// `DELETE FROM Entity [alias] [WHERE ...]` and `DELETE Entity ...` are both
/// accepted; the optional `FROM` is normalized away by the parser.
///
/// ### See Also
/// - [JqlStatement]
/// {@endtemplate}
final class JqlDelete extends JqlStatement {
  /// {@template jetleaf_jql_delete_entity}
  /// The entity name written after `DELETE`.
  /// {@endtemplate}
  final String entity;

  /// {@template jetleaf_jql_delete_alias}
  /// The optional alias.
  /// {@endtemplate}
  final String? alias;

  /// {@template jetleaf_jql_delete_where}
  /// The optional predicate, or `null`.
  /// {@endtemplate}
  final JqlExpression? where;

  /// {@template jetleaf_jql_delete_constructor}
  /// Creates a parsed delete statement.
  ///
  /// ### Parameters
  /// - [entity]: the entity name.
  /// - [alias]: the optional alias.
  /// - [where]: the optional predicate.
  /// {@endtemplate}
  const JqlDelete({required this.entity, this.alias, this.where});

  @override
  List<Object?> equalizedProperties() => [entity, alias, where];
}

/// {@template jetleaf_jql_assignment}
/// One `property = value` pair of an `UPDATE ... SET` clause.
///
/// ### See Also
/// - [JqlUpdate]
/// {@endtemplate}
final class JqlAssignment with EqualsAndHashCode {
  /// {@template jetleaf_jql_assignment_property}
  /// The unresolved property path on the left of `=`.
  /// {@endtemplate}
  final String property;

  /// {@template jetleaf_jql_assignment_value}
  /// The operand on the right of `=`.
  /// {@endtemplate}
  final JqlValue value;

  /// {@template jetleaf_jql_assignment_constructor}
  /// Creates an assignment.
  ///
  /// ### Parameters
  /// - [property]: the left-hand property path.
  /// - [value]: the right-hand operand.
  /// {@endtemplate}
  const JqlAssignment({required this.property, required this.value});

  @override
  List<Object?> equalizedProperties() => [property, value];
}

/// {@template jetleaf_jql_order}
/// One `ORDER BY` entry: a property path and a direction.
///
/// ### See Also
/// - [JqlSelect]
/// {@endtemplate}
final class JqlOrder with EqualsAndHashCode {
  /// {@template jetleaf_jql_order_property}
  /// The unresolved property path.
  /// {@endtemplate}
  final String property;

  /// {@template jetleaf_jql_order_ascending}
  /// Whether the entry is ascending. It is `true` when neither `ASC` nor
  /// `DESC` was written, matching SQL's default.
  /// {@endtemplate}
  final bool ascending;

  /// {@template jetleaf_jql_order_constructor}
  /// Creates an ordering entry.
  ///
  /// ### Parameters
  /// - [property]: the property path.
  /// - [ascending]: the direction; defaults to ascending.
  /// {@endtemplate}
  const JqlOrder({required this.property, this.ascending = true});

  @override
  List<Object?> equalizedProperties() => [property, ascending];
}

/// {@template jetleaf_jql_expression}
/// A boolean expression in a `WHERE` clause.
///
/// The grammar is the usual precedence ladder - `OR` below `AND` below `NOT` -
/// with parentheses for grouping. The hierarchy has four members:
/// [JqlPredicate] for a comparison, [JqlLogical] for `AND`/`OR`, [JqlNot] for
/// negation and [JqlParenthesized] for an explicit group.
///
/// ### See Also
/// - [JqlPredicate]
/// {@endtemplate}
sealed class JqlExpression with EqualsAndHashCode {
  /// {@template jetleaf_jql_expression_constructor}
  /// Creates an expression node.
  ///
  /// Only subclasses are instantiable because the hierarchy is sealed.
  ///
  /// {@macro jetleaf_jql_expression}
  /// {@endtemplate}
  const JqlExpression();
}

/// {@template jetleaf_jql_predicate}
/// One comparison of a property path against operand values.
///
/// The [operator] is the same [PartOperator] the derived-query grammar uses,
/// so the dialect renders both the same way. [values] holds one operand for
/// most operators, two for `BETWEEN`, none for `IS [NOT] NULL`, and either one
/// collection operand or several literals for `IN`.
///
/// ### See Also
/// - [PartOperator]
/// {@endtemplate}
final class JqlPredicate extends JqlExpression {
  /// {@template jetleaf_jql_predicate_path}
  /// The unresolved property path on the left of the operator.
  /// {@endtemplate}
  final String path;

  /// {@template jetleaf_jql_predicate_operator}
  /// The comparison operator.
  /// {@endtemplate}
  final PartOperator operator;

  /// {@template jetleaf_jql_predicate_values}
  /// The operands, in binding order.
  /// {@endtemplate}
  final List<JqlValue> values;

  /// {@template jetleaf_jql_predicate_constructor}
  /// Creates a predicate.
  ///
  /// ### Parameters
  /// - [path]: the left-hand property path.
  /// - [operator]: the comparison operator.
  /// - [values]: the operands, in binding order.
  /// {@endtemplate}
  const JqlPredicate({
    required this.path,
    required this.operator,
    this.values = const [],
  });

  @override
  List<Object?> equalizedProperties() => [path, operator, values];
}

/// {@template jetleaf_jql_logical}
/// A conjunction or disjunction of expressions.
///
/// ### See Also
/// - [JqlExpression]
/// {@endtemplate}
final class JqlLogical extends JqlExpression {
  /// {@template jetleaf_jql_logical_is_and}
  /// Whether the operator is `AND` (`false` means `OR`).
  /// {@endtemplate}
  final bool isAnd;

  /// {@template jetleaf_jql_logical_children}
  /// The operands, in source order.
  /// {@endtemplate}
  final List<JqlExpression> children;

  /// {@template jetleaf_jql_logical_constructor}
  /// Creates a logical node.
  ///
  /// ### Parameters
  /// - [isAnd]: `true` for `AND`, `false` for `OR`.
  /// - [children]: the operands.
  /// {@endtemplate}
  const JqlLogical({required this.isAnd, required this.children});

  @override
  List<Object?> equalizedProperties() => [isAnd, children];
}

/// {@template jetleaf_jql_not}
/// A negated expression (`NOT ...`).
///
/// The translator pushes negation down to the leaves, so the criterion tree
/// handed to a dialect never contains a negation node.
///
/// ### See Also
/// - [JqlExpression]
/// {@endtemplate}
final class JqlNot extends JqlExpression {
  /// {@template jetleaf_jql_not_operand}
  /// The expression being negated.
  /// {@endtemplate}
  final JqlExpression operand;

  /// {@template jetleaf_jql_not_constructor}
  /// Creates a negation.
  ///
  /// ### Parameters
  /// - [operand]: the expression to negate.
  /// {@endtemplate}
  const JqlNot(this.operand);

  @override
  List<Object?> equalizedProperties() => [operand];
}

/// {@template jetleaf_jql_parenthesized}
/// An explicitly grouped expression.
///
/// It is kept in the tree rather than discarded so diagnostics can point at
/// the group, but it carries no extra semantics: the translator unwraps it.
///
/// ### See Also
/// - [JqlExpression]
/// {@endtemplate}
final class JqlParenthesized extends JqlExpression {
  /// {@template jetleaf_jql_parenthesized_inner}
  /// The grouped expression.
  /// {@endtemplate}
  final JqlExpression inner;

  /// {@template jetleaf_jql_parenthesized_constructor}
  /// Creates a group.
  ///
  /// ### Parameters
  /// - [inner]: the grouped expression.
  /// {@endtemplate}
  const JqlParenthesized(this.inner);

  @override
  List<Object?> equalizedProperties() => [inner];
}

/// {@template jetleaf_jql_value}
/// An operand in a predicate or assignment.
///
/// It is either a named parameter ([JqlParameter]) or an inline literal
/// ([JqlLiteral]).
///
/// ### See Also
/// - [JqlPredicate]
/// {@endtemplate}
sealed class JqlValue with EqualsAndHashCode {
  /// {@template jetleaf_jql_value_constructor}
  /// Creates a value node.
  ///
  /// Only subclasses are instantiable because the hierarchy is sealed.
  ///
  /// {@macro jetleaf_jql_value}
  /// {@endtemplate}
  const JqlValue();

  /// {@template jetleaf_jql_value_resolve}
  /// Resolves this operand against the bound named values.
  ///
  /// ### Parameters
  /// - [named]: the bound values, keyed without `:`.
  /// - [methodName]: used in the error when a parameter is unbound.
  ///
  /// ### Returns
  /// The literal itself, or the value bound to the parameter name.
  ///
  /// ### Throws
  /// [QueryDerivationException] when a parameter has no bound value.
  /// {@endtemplate}
  Object? resolve(Map<String, Object?> named, {String? methodName});
}

/// {@template jetleaf_jql_parameter}
/// A named parameter operand (`:name`).
///
/// ### See Also
/// - [JqlValue]
/// {@endtemplate}
final class JqlParameter extends JqlValue {
  /// {@template jetleaf_jql_parameter_name}
  /// The parameter name, without the leading `:`.
  /// {@endtemplate}
  final String name;

  /// {@template jetleaf_jql_parameter_constructor}
  /// Creates a parameter operand.
  ///
  /// ### Parameters
  /// - [name]: the name without `:`.
  /// {@endtemplate}
  const JqlParameter(this.name);

  @override
  Object? resolve(Map<String, Object?> named, {String? methodName}) {
    if (!named.containsKey(name)) {
      throw QueryDerivationException(
        'No argument bound for JQL parameter ":$name"',
        methodName: methodName,
      );
    }
    return named[name];
  }

  @override
  List<Object?> equalizedProperties() => [name];
}

/// {@template jetleaf_jql_literal}
/// An inline literal operand: a number, string, boolean or `NULL`.
///
/// ### See Also
/// - [JqlValue]
/// {@endtemplate}
final class JqlLiteral extends JqlValue {
  /// {@template jetleaf_jql_literal_value}
  /// The decoded literal value.
  /// {@endtemplate}
  final Object? value;

  /// {@template jetleaf_jql_literal_constructor}
  /// Creates a literal operand.
  ///
  /// ### Parameters
  /// - [value]: the decoded value.
  /// {@endtemplate}
  const JqlLiteral(this.value);

  @override
  Object? resolve(Map<String, Object?> named, {String? methodName}) => value;

  @override
  List<Object?> equalizedProperties() => [value];
}
