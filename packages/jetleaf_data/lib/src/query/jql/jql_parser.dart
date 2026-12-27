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

import '../../exception/mapping_exception.dart';
import '../part.dart';
import 'jql_ast.dart';
import 'jql_tokenizer.dart';

/// {@template jetleaf_jql_parser}
/// Recursive-descent parser for JQL.
///
/// ### Supported grammar
/// ```text
/// statement   := select | update | delete
/// select      := SELECT [DISTINCT] projection FROM entity [alias]
///                [WHERE expression] [ORDER BY order (',' order)*]
///                [LIMIT number] [OFFSET number]
/// update      := UPDATE entity [alias] SET assignment (',' assignment)*
///                [WHERE expression]
/// delete      := DELETE [FROM] entity [alias] [WHERE expression]
/// projection  := '*' | identifier
/// entity      := identifier
/// alias       := [AS] identifier
/// assignment  := path '=' value
/// order       := path [ASC | DESC]
///
/// expression  := orExpression
/// orExpression:= andExpression (OR andExpression)*
/// andExpression := notExpression (AND notExpression)*
/// notExpression := NOT notExpression | primary
/// primary     := '(' expression ')' | predicate
/// predicate   := path comparison
/// path        := identifier ('.' identifier)*
/// comparison  := '=' value | '<>' value | '!=' value | '>' value
///              | '>=' value | '<' value | '<=' value
///              | [NOT] BETWEEN value AND value
///              | [NOT] IN ('(' value (',' value)* ')' | value)
///              | [NOT] LIKE value
///              | IS [NOT] NULL
/// value       := parameter | string | number | TRUE | FALSE | NULL
/// parameter   := ':' identifier
/// ```
///
/// Constructs outside the grammar - joins, subqueries, function calls,
/// grouping, unions - are rejected with a [QueryDerivationException] that
/// names the construct. The parser never falls back to a partial or guessed
/// interpretation.
///
/// ### Contract and invariants
/// - `AND` binds more tightly than `OR`; `NOT` binds tighter than both.
/// - Keywords are case-insensitive.
/// - The whole input must be consumed.
///
/// ### See Also
/// - [JqlTokenizer]
/// - [JqlStatement]
/// {@endtemplate}
final class JqlParser {
  /// {@template jetleaf_jql_parser_tokens}
  /// The tokens being parsed.
  /// {@endtemplate}
  final List<JqlToken> _tokens;

  /// {@template jetleaf_jql_parser_index}
  /// The index of the next token.
  /// {@endtemplate}
  int _index = 0;

  /// {@template jetleaf_jql_parser_method_name}
  /// Optional repository method name used in diagnostics.
  /// {@endtemplate}
  final String? _methodName;

  /// {@template jetleaf_jql_parser_constructor}
  /// Creates a parser over [tokens].
  ///
  /// ### Parameters
  /// - [tokens]: the token list, normally from [JqlTokenizer.tokenize].
  /// - [methodName]: an optional repository method name for error messages.
  /// {@endtemplate}
  JqlParser(this._tokens, {String? methodName}) : _methodName = methodName;

  /// {@template jetleaf_jql_parser_parse}
  /// Parses [source] into a [JqlStatement].
  ///
  /// ### Parameters
  /// - [source]: the statement text.
  /// - [methodName]: an optional repository method name for diagnostics.
  ///
  /// ### Returns
  /// The parsed statement.
  ///
  /// ### Throws
  /// [QueryDerivationException] for syntax errors or an unsupported construct.
  /// {@endtemplate}
  static JqlStatement parse(String source, {String? methodName}) =>
      JqlParser(JqlTokenizer.tokenize(source), methodName: methodName).parseStatement();

  /// {@template jetleaf_jql_parser_parse_statement}
  /// Parses one statement from the token stream.
  ///
  /// ### Returns
  /// A [JqlSelect], [JqlUpdate] or [JqlDelete].
  ///
  /// ### Throws
  /// [QueryDerivationException] when the first token is not one of the three
  /// statement keywords or the statement is malformed.
  /// {@endtemplate}
  JqlStatement parseStatement() {
    final token = _current;
    if (token.isKeyword('SELECT')) {
      final statement = _parseSelect();
      _expectEnd();
      return statement;
    }
    if (token.isKeyword('UPDATE')) {
      final statement = _parseUpdate();
      _expectEnd();
      return statement;
    }
    if (token.isKeyword('DELETE')) {
      final statement = _parseDelete();
      _expectEnd();
      return statement;
    }

    throw _error(
      'Expected a JQL statement starting with SELECT, UPDATE or DELETE, '
      'got "${token.lexeme}"',
    );
  }

  /// {@template jetleaf_jql_parser_parse_select}
  /// Parses a `SELECT` statement.
  /// {@endtemplate}
  JqlSelect _parseSelect() {
    _advance(); // SELECT
    var distinct = false;
    if (_current.isKeyword('DISTINCT')) {
      distinct = true;
      _advance();
    }

    final projection = <String>[];
    while (!_current.isKeyword('FROM')) {
      if (_current.type == JqlTokenType.eof) {
        throw _error('SELECT is missing its FROM clause');
      }
      projection.add(_current.lexeme);
      _advance();
    }
    if (projection.isEmpty) {
      throw _error('SELECT needs a projection before FROM');
    }
    _advance(); // FROM

    final entity = _expectIdentifier('an entity name after FROM');
    final alias = _parseOptionalAlias();

    JqlExpression? where;
    if (_current.isKeyword('WHERE')) {
      _advance();
      where = _parseExpression();
    }

    final orders = <JqlOrder>[];
    if (_current.isKeyword('ORDER')) {
      _advance();
      _expectKeyword('BY');
      do {
        final path = _parsePath();
        var ascending = true;
        if (_current.isKeyword('ASC')) {
          _advance();
        } else if (_current.isKeyword('DESC')) {
          ascending = false;
          _advance();
        }
        orders.add(JqlOrder(property: path, ascending: ascending));
      } while (_consumeSymbol(','));
    }

    final limit = _parseOptionalClauseNumber('LIMIT');
    final offset = _parseOptionalClauseNumber('OFFSET');

    _rejectTrailingClauses();

    return JqlSelect(
      projection: projection,
      distinct: distinct,
      entity: entity,
      alias: alias,
      where: where,
      orders: orders,
      limit: limit,
      offset: offset,
    );
  }

  /// {@template jetleaf_jql_parser_parse_update}
  /// Parses an `UPDATE` statement.
  /// {@endtemplate}
  JqlUpdate _parseUpdate() {
    _advance(); // UPDATE
    final entity = _expectIdentifier('an entity name after UPDATE');
    final alias = _parseOptionalAlias();
    _expectKeyword('SET');

    final assignments = <JqlAssignment>[];
    do {
      final path = _parsePath();
      _expectSymbol('=');
      assignments.add(JqlAssignment(property: path, value: _parseValue()));
    } while (_consumeSymbol(','));

    JqlExpression? where;
    if (_current.isKeyword('WHERE')) {
      _advance();
      where = _parseExpression();
    }

    _rejectTrailingClauses();

    return JqlUpdate(
      entity: entity,
      alias: alias,
      assignments: assignments,
      where: where,
    );
  }

  /// {@template jetleaf_jql_parser_parse_delete}
  /// Parses a `DELETE` statement, with or without `FROM`.
  /// {@endtemplate}
  JqlDelete _parseDelete() {
    _advance(); // DELETE
    if (_current.isKeyword('FROM')) {
      _advance();
    }
    final entity = _expectIdentifier('an entity name after DELETE');
    final alias = _parseOptionalAlias();

    JqlExpression? where;
    if (_current.isKeyword('WHERE')) {
      _advance();
      where = _parseExpression();
    }

    _rejectTrailingClauses();

    return JqlDelete(entity: entity, alias: alias, where: where);
  }

  /// {@template jetleaf_jql_parser_parse_optional_alias}
  /// Consumes an alias after an entity name, if present.
  ///
  /// `AS u` is always an alias. A bare identifier is an alias only when it is
  /// not a clause keyword, so `UPDATE User SET` and `FROM User WHERE` do not
  /// mistake the clause for an alias.
  /// {@endtemplate}
  String? _parseOptionalAlias() {
    if (_current.isKeyword('AS')) {
      _advance();
      return _expectIdentifier('an alias after AS');
    }
    if (_current.type == JqlTokenType.identifier && !_isClauseKeyword(_current.lexeme)) {
      final alias = _current.lexeme;
      _advance();
      return alias;
    }
    return null;
  }

  /// {@template jetleaf_jql_parser_parse_expression}
  /// Parses an expression, lowest precedence first (`OR`).
  /// {@endtemplate}
  JqlExpression _parseExpression() => _parseOr();

  /// {@template jetleaf_jql_parser_parse_or}
  /// Parses a chain of `OR`-joined `AND` expressions.
  /// {@endtemplate}
  JqlExpression _parseOr() {
    final children = <JqlExpression>[_parseAnd()];
    while (_current.isKeyword('OR')) {
      _advance();
      children.add(_parseAnd());
    }
    return children.length == 1 ? children.single : JqlLogical(isAnd: false, children: children);
  }

  /// {@template jetleaf_jql_parser_parse_and}
  /// Parses a chain of `AND`-joined `NOT` expressions.
  /// {@endtemplate}
  JqlExpression _parseAnd() {
    final children = <JqlExpression>[_parseNot()];
    while (_current.isKeyword('AND')) {
      _advance();
      children.add(_parseNot());
    }
    return children.length == 1 ? children.single : JqlLogical(isAnd: true, children: children);
  }

  /// {@template jetleaf_jql_parser_parse_not}
  /// Parses `NOT` prefix, possibly repeated.
  /// {@endtemplate}
  JqlExpression _parseNot() {
    if (_current.isKeyword('NOT')) {
      _advance();
      return JqlNot(_parseNot());
    }
    return _parsePrimary();
  }

  /// {@template jetleaf_jql_parser_parse_primary}
  /// Parses a parenthesized group or a predicate.
  ///
  /// Rejects a nested `SELECT`, which would be a subquery.
  /// {@endtemplate}
  JqlExpression _parsePrimary() {
    if (_consumeSymbol('(')) {
      if (_current.isKeyword('SELECT')) {
        throw _unsupported('subquery');
      }
      final inner = _parseExpression();
      _expectSymbol(')');
      return JqlParenthesized(inner);
    }

    if (_current.isKeyword('SELECT')) {
      throw _unsupported('subquery');
    }

    return _parsePredicate();
  }

  /// {@template jetleaf_jql_parser_parse_predicate}
  /// Parses `path operator operands`.
  ///
  /// Rejects a function call (`path(`) explicitly.
  /// {@endtemplate}
  JqlExpression _parsePredicate() {
    final path = _parsePath();

    if (_current.isSymbol('(')) {
      throw _unsupported('function call "$path(...)"');
    }

    if (_current.isKeyword('IS')) {
      _advance();
      if (_current.isKeyword('NOT')) {
        _advance();
        _expectKeyword('NULL');
        return JqlPredicate(path: path, operator: PartOperator.isNotNull);
      }
      _expectKeyword('NULL');
      return JqlPredicate(path: path, operator: PartOperator.isNull);
    }

    var negated = false;
    if (_current.isKeyword('NOT')) {
      negated = true;
      _advance();
    }

    if (_current.isKeyword('BETWEEN')) {
      _advance();
      final lower = _parseValue();
      _expectKeyword('AND');
      final upper = _parseValue();
      final between = JqlPredicate(
        path: path,
        operator: PartOperator.between,
        values: [lower, upper],
      );
      // NOT BETWEEN has no single inverse operator (it means "below the lower
      // bound OR above the upper bound"), so keep it as a negation the
      // translator expands.
      return negated ? JqlNot(between) : between;
    }

    if (_current.isKeyword('IN')) {
      _advance();
      final values = <JqlValue>[];
      if (_consumeSymbol('(')) {
        do {
          values.add(_parseValue());
        } while (_consumeSymbol(','));
        _expectSymbol(')');
      } else {
        values.add(_parseValue());
      }
      return JqlPredicate(
        path: path,
        operator: negated ? PartOperator.notIn : PartOperator.in_,
        values: values,
      );
    }

    if (_current.isKeyword('LIKE')) {
      _advance();
      return JqlPredicate(
        path: path,
        operator: negated ? PartOperator.notLike : PartOperator.like,
        values: [_parseValue()],
      );
    }

    if (negated) {
      throw _error('Expected BETWEEN, IN or LIKE after NOT');
    }

    final symbol = _current;
    if (symbol.type != JqlTokenType.symbol ||
        !const {'=', '<>', '!=', '>', '>=', '<', '<='}.contains(symbol.lexeme)) {
      throw _error('Expected a comparison operator after "$path"');
    }
    _advance();

    final operator = switch (symbol.lexeme) {
      '=' => PartOperator.equals,
      '<>' || '!=' => PartOperator.notEquals,
      '>' => PartOperator.greaterThan,
      '>=' => PartOperator.greaterThanEqual,
      '<' => PartOperator.lessThan,
      '<=' => PartOperator.lessThanEqual,
      _ => throw _error('Unsupported operator "${symbol.lexeme}"'),
    };

    return JqlPredicate(path: path, operator: operator, values: [_parseValue()]);
  }

  /// {@template jetleaf_jql_parser_parse_path}
  /// Parses a dotted property path.
  /// {@endtemplate}
  String _parsePath() {
    final buffer = StringBuffer(_expectIdentifier('a property name'));
    while (_consumeSymbol('.')) {
      buffer.write('.');
      buffer.write(_expectIdentifier('a property segment after "."'));
    }
    return buffer.toString();
  }

  /// {@template jetleaf_jql_parser_parse_value}
  /// Parses a parameter or literal operand.
  ///
  /// ### Throws
  /// [QueryDerivationException] for anything else, including a nested
  /// `SELECT`.
  /// {@endtemplate}
  JqlValue _parseValue() {
    final token = _current;
    switch (token.type) {
      case JqlTokenType.parameter:
        _advance();
        return JqlParameter(token.literal! as String);
      case JqlTokenType.string:
        _advance();
        return JqlLiteral(token.literal);
      case JqlTokenType.number:
        _advance();
        return JqlLiteral(token.literal);
      case JqlTokenType.identifier:
        if (token.isKeyword('TRUE')) {
          _advance();
          return const JqlLiteral(true);
        }
        if (token.isKeyword('FALSE')) {
          _advance();
          return const JqlLiteral(false);
        }
        if (token.isKeyword('NULL')) {
          _advance();
          return const JqlLiteral(null);
        }
        if (token.isKeyword('SELECT')) {
          throw _unsupported('subquery');
        }
        throw _error('Expected a value, got "${token.lexeme}"');
      default:
        throw _error('Expected a value, got "${token.lexeme}"');
    }
  }

  /// {@template jetleaf_jql_parser_parse_optional_clause_number}
  /// Parses `keyword <integer>` when [keyword] is next, otherwise returns
  /// `null`.
  ///
  /// ### Throws
  /// [QueryDerivationException] when the keyword is present but not followed
  /// by a non-negative integer literal.
  /// {@endtemplate}
  int? _parseOptionalClauseNumber(String keyword) {
    if (!_current.isKeyword(keyword)) {
      return null;
    }
    _advance();
    final token = _current;
    if (token.type != JqlTokenType.number || token.literal is! num) {
      throw _error('$keyword expects a numeric literal, got "${token.lexeme}"');
    }
    final value = (token.literal! as num).toInt();
    if (value < 0) {
      throw _error('$keyword must not be negative');
    }
    _advance();
    return value;
  }

  /// {@template jetleaf_jql_parser_reject_trailing_clauses}
  /// Rejects statements that continue with a construct JQL does not model.
  ///
  /// It names `JOIN`, `GROUP BY`, `HAVING`, `UNION` and `ON` explicitly rather
  /// than reporting a generic syntax error.
  /// {@endtemplate}
  void _rejectTrailingClauses() {
    final token = _current;
    if (token.type == JqlTokenType.eof) {
      return;
    }
    if (token.isKeyword('JOIN') ||
        token.isKeyword('LEFT') ||
        token.isKeyword('RIGHT') ||
        token.isKeyword('INNER') ||
        token.isKeyword('OUTER') ||
        token.isKeyword('CROSS') ||
        token.isKeyword('ON')) {
      throw _unsupported('join');
    }
    if (token.isKeyword('GROUP')) {
      throw _unsupported('GROUP BY');
    }
    if (token.isKeyword('HAVING')) {
      throw _unsupported('HAVING');
    }
    if (token.isKeyword('UNION')) {
      throw _unsupported('UNION');
    }
    throw _error('Unexpected token "${token.lexeme}"');
  }

  /// {@template jetleaf_jql_parser_expect_end}
  /// Requires the end of the token stream.
  /// {@endtemplate}
  void _expectEnd() {
    if (_current.type != JqlTokenType.eof) {
      _rejectTrailingClauses();
    }
  }

  /// {@template jetleaf_jql_parser_current}
  /// The current token.
  /// {@endtemplate}
  JqlToken get _current => _tokens[_index];

  /// {@template jetleaf_jql_parser_advance}
  /// Moves to the next token.
  /// {@endtemplate}
  void _advance() {
    if (_index < _tokens.length - 1) {
      _index++;
    }
  }

  /// {@template jetleaf_jql_parser_consume_symbol}
  /// Consumes [symbol] when it is next and reports whether it did.
  /// {@endtemplate}
  bool _consumeSymbol(String symbol) {
    if (_current.isSymbol(symbol)) {
      _advance();
      return true;
    }
    return false;
  }

  /// {@template jetleaf_jql_parser_expect_symbol}
  /// Requires [symbol] next.
  /// {@endtemplate}
  void _expectSymbol(String symbol) {
    if (!_consumeSymbol(symbol)) {
      throw _error('Expected "$symbol", got "${_current.lexeme}"');
    }
  }

  /// {@template jetleaf_jql_parser_expect_keyword}
  /// Requires [keyword] next.
  /// {@endtemplate}
  void _expectKeyword(String keyword) {
    if (!_current.isKeyword(keyword)) {
      throw _error('Expected $keyword, got "${_current.lexeme}"');
    }
    _advance();
  }

  /// {@template jetleaf_jql_parser_expect_identifier}
  /// Requires an identifier next and returns its text.
  /// {@endtemplate}
  String _expectIdentifier(String description) {
    final token = _current;
    if (token.type != JqlTokenType.identifier) {
      throw _error('Expected $description, got "${token.lexeme}"');
    }
    _advance();
    return token.lexeme;
  }

  /// {@template jetleaf_jql_parser_is_clause_keyword}
  /// Whether [word] introduces a clause rather than an alias.
  /// {@endtemplate}
  static bool _isClauseKeyword(String word) => const {
        'WHERE',
        'ORDER',
        'GROUP',
        'HAVING',
        'LIMIT',
        'OFFSET',
        'SET',
        'JOIN',
        'LEFT',
        'RIGHT',
        'INNER',
        'OUTER',
        'CROSS',
        'ON',
        'UNION',
      }.contains(word.toUpperCase());

  /// {@template jetleaf_jql_parser_error}
  /// Builds a [QueryDerivationException] pointing at the current token.
  /// {@endtemplate}
  QueryDerivationException _error(String message) => QueryDerivationException(
        '$message (at offset ${_current.offset})',
        methodName: _methodName,
      );

  /// {@template jetleaf_jql_parser_unsupported}
  /// Builds a [QueryDerivationException] for an unsupported construct.
  ///
  /// The message always names the construct so a caller can tell a real syntax
  /// error from a deliberately unsupported feature.
  /// {@endtemplate}
  QueryDerivationException _unsupported(String construct) => QueryDerivationException(
        'Unsupported JQL construct: $construct is not supported by Jetleaf JQL',
        methodName: _methodName,
      );
}
