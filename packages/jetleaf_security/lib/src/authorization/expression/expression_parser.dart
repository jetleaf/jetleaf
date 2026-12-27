import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;
import 'package:jetleaf_core/utils.dart' show ParserException;

import '../../authentication/core/anonymous_authentication_token.dart';
import '../../core/identity/authentication.dart';
import '../../core/identity/authentication_trust_resolver.dart';
import '../../core/identity/granted_authority.dart';
import '../../core/shared/security_request.dart';
import '../managers/role_hierarchy.dart';
import './property_resolver.dart';

/// Sentinel returned while resolving a value that does not exist.
///
/// It is deliberately distinct from `null`: a resolved `null` is a real value
/// (for example an argument explicitly passed as `null`), while this marker
/// means "there was nothing to resolve". Comparisons never grant access when
/// either operand is this marker, which closes the `null == null` fail-open.
final class _Unresolved {
  const _Unresolved();
}

/// The single [_Unresolved] instance, compared with [identical].
const Object _unresolved = _Unresolved();

bool _isUnresolved(Object? value) => identical(value, _unresolved);

/// {@template security_expression_context}
/// Runtime evaluation context passed to [SecurityExpressionParser].
///
/// The context supplies everything an expression can read: the current
/// [authentication], named method [arguments], the [returnObject] of a
/// post-authorization check, an optional [roleHierarchy] for expanding implied
/// authorities, the current [request] for URL rules, named [pods] for `@pod`
/// references, and the [permissionEvaluator] behind `hasPermission(...)`.
///
/// ### Contract
/// - All fields are immutable; create a new context for each evaluation.
/// - [authentication] may be `null`, which expressions treat as unauthenticated.
/// - [arguments] maps a bare name or a `#`-prefixed reference to its value.
/// - [returnObject] is normally `null` for pre-authorization expressions.
/// - [request] is `null` for method-security checks and set for URL rules.
///
/// ### Example
/// ```dart
/// final context = SecurityExpressionContext(
///   authentication: currentAuthentication,
///   arguments: {'userId': 'alice'},
///   returnObject: report,
///   roleHierarchy: RoleHierarchy('ROLE_ADMIN > ROLE_USER'),
/// );
/// ```
/// {@endtemplate}
class SecurityExpressionContext {
  /// The current [Authentication] (or `null` if unauthenticated).
  final Authentication? authentication;

  /// Named method arguments accessible via `#argName` in expressions.
  final Map<String, Object?> arguments;

  /// Return value of the method (for `@PostAuthorize` expressions via `returnObject`).
  final Object? returnObject;

  /// Optional [RoleHierarchy] used to expand authorities.
  final RoleHierarchy? roleHierarchy;

  /// The HTTP request being authorized, when the caller has one.
  ///
  /// URL-level managers supply it so expressions can read request data through
  /// the `request` root. Method-security checks leave it `null`. The value is a
  /// [SecurityRequest], a transport-neutral view, so the expression engine does
  /// not depend on a specific HTTP stack.
  final SecurityRequest? request;

  /// Named values available to expressions as `@name`.
  ///
  /// Applications populate this map with the objects they want an expression
  /// to reference. A missing name is an error, never a silent `null`.
  final Map<String, Object?> pods;

  /// Strategy used by `hasPermission(target, permission)`.
  ///
  /// The default [DenyAllPermissionEvaluator] always denies, so permission
  /// checks are closed unless an evaluator is supplied.
  final PermissionEvaluator permissionEvaluator;

  /// {@macro security_expression_context}
  ///
  /// Creates an immutable evaluation context.
  ///
  /// ### Parameters
  /// - [authentication]: the current authentication, or `null`.
  /// - [arguments]: named arguments keyed by their source parameter names.
  /// - [returnObject]: the value returned by the guarded method, when known.
  /// - [roleHierarchy]: rules for expanding reachable authorities.
  /// - [request]: the HTTP request for URL-level expressions, when available.
  /// - [pods]: objects addressable through `@name`.
  /// - [permissionEvaluator]: strategy for `hasPermission(...)`.
  const SecurityExpressionContext({
    this.authentication,
    this.arguments = const {},
    this.returnObject,
    this.roleHierarchy,
    this.request,
    this.pods = const {},
    this.permissionEvaluator = const DenyAllPermissionEvaluator(),
  });
}

/// {@template permission_evaluator}
/// Decides whether an authenticated principal holds a permission on a target.
///
/// It is the extension seam for `hasPermission(target, permission)` in the
/// expression language. Applications implement it when their permission model
/// is domain-specific, such as ACLs keyed by object identity or a policy
/// service.
///
/// ### Contract and invariants
/// - Implementations must be side-effect free and safe to call concurrently.
/// - `authentication` may be `null`; an implementation must then deny.
/// - Returning `true` grants access, so implementations must fail closed on
///   unknown targets or permissions.
///
/// ### Example
/// ```dart
/// final class OwnerPermissionEvaluator implements PermissionEvaluator {
///   const OwnerPermissionEvaluator();
///
///   @override
///   bool hasPermission(Object? authentication, Object? target, String permission) {
///     if (authentication is! Authentication) return false;
///     return permission == 'read' && target == authentication.obtainPrincipal();
///   }
/// }
/// ```
///
/// ### See Also
/// - [DenyAllPermissionEvaluator]
/// - [SecurityExpressionContext.permissionEvaluator]
/// {@endtemplate}
abstract interface class PermissionEvaluator {
  /// {@template permission_evaluator_has_permission}
  /// Whether [authentication] may exercise [permission] on [target].
  ///
  /// ### Parameters
  /// - [authentication]: the current authentication, or `null`.
  /// - [target]: the object the permission applies to, already evaluated.
  /// - [permission]: the requested permission name.
  ///
  /// ### Returns
  /// `true` only when access is allowed.
  /// {@endtemplate}
  bool hasPermission(Object? authentication, Object? target, String permission);
}

/// {@template deny_all_permission_evaluator}
/// [PermissionEvaluator] that always denies.
///
/// It is the default so that `hasPermission(...)` can never grant access until
/// an application deliberately installs a real evaluator.
/// {@endtemplate}
final class DenyAllPermissionEvaluator implements PermissionEvaluator {
  /// {@macro deny_all_permission_evaluator}
  const DenyAllPermissionEvaluator();

  @override
  bool hasPermission(Object? authentication, Object? target, String permission) => false;
}

/// {@template security_expression_type}
/// A type reference produced by `T(qualified.Name)` in an expression.
///
/// Dart has no static-member reflection without AOT metadata, so a type
/// reference is an opaque value carrying the written [name]. Members are
/// resolved through [SecurityExpressionPropertyResolvers]: register a resolver
/// that recognizes [SecurityExpressionType] to expose constants of a type.
///
/// ### Example
/// ```dart
/// // The built-in `name` property returns the type name as written.
/// parser.evaluate("T(java.lang.Math).name == 'java.lang.Math'", context); // true
///
/// // Any other member requires a registered property resolver for the type.
/// ```
/// {@endtemplate}
class SecurityExpressionType with EqualsAndHashCode {
  /// The type name exactly as written inside `T(...)`.
  final String name;

  /// {@macro security_expression_type}
  const SecurityExpressionType(this.name);

  @override
  List<Object?> equalizedProperties() => [name];
}

/// {@template security_expression_parser}
/// Evaluates the Jetleaf security expression language against a
/// [SecurityExpressionContext], returning `true` to grant access.
///
/// ### Expression grammar
///
/// Precedence, from loosest to tightest:
///
/// 1. Ternary `condition ? a : b` and Elvis `a ?: b`.
/// 2. `||` / `or`.
/// 3. `&&` / `and`.
/// 4. Comparison: `==`, `!=`, `<`, `>`, `<=`, `>=`, `in`, `matches`, `between`.
/// 5. Additive `+` and `-`; `+` concatenates when either side is a string.
/// 6. Multiplicative `*`, `/`, `%`.
/// 7. Unary `!`, `not`, `-`, `+`.
/// 8. Property access `a.b`, selection `a.?[filter]`, projection `a.![value]`.
/// 9. Primary: literals, `#argument`, `@pod`, `T(Type)`, calls, lists, parens.
///
/// ### Authorizations and values
/// - **Terminals** - `permitAll()`, `denyAll()`, `isAuthenticated()`,
///   `isAnonymous()`, `isFullyAuthenticated()`, `isRememberMe()`,
///   `hasRole('ADMIN')`, `hasAnyRole(['ADMIN', 'MOD'])`,
///   `hasAuthority('users:write')`, `hasAnyAuthority([...])`,
///   `hasPermission(target, 'read')`, and `hasIpAddress('10.0.0.0/8')`.
///   Zero-argument terminals also work without parentheses.
/// - **Roots** - `authentication` (with `name`, `principal`, `credentials`,
///   `details`, `authorities`, `isAuthenticated`/`authenticated`), `principal`,
///   `returnObject`, and `request` (with `method`, `path`, `uri`, `origin`,
///   `contextPath`, `queryString`, `parameterMap`, `attributes`, and
///   `pathVariables`). A bare argument name also resolves from
///   [SecurityExpressionContext.arguments].
/// - **Arguments** - `#name` reads a named argument; `#name.property` walks a
///   nested path. `#this` is the current element inside selection/projection.
/// - **Pods** - `@name` reads [SecurityExpressionContext.pods]; a missing
///   name is an error.
///
/// ### Safety
/// - `&&`, `||`, the ternary, and Elvis evaluate lazily, so the right operand
///   of a satisfied rule is never evaluated: `permitAll() or unknownFn()`
///   returns `true` without calling `unknownFn`.
/// - A comparison whose operand cannot be resolved evaluates to `false`, for
///   both `==` and `!=`. Unresolved values therefore never grant access, even
///   when both sides are missing.
/// - Unknown identifiers, unknown functions, and invalid operand types raise
///   [ParserException]; Dart core exceptions are never thrown.
///
/// ### Examples
/// ```dart
/// // Allow admins or the owner of the requested record.
/// const expression = "hasRole('ADMIN') or #userId == authentication.name";
///
/// // Allow either of two roles.
/// const byRole = "hasAnyRole(['ADMIN', 'MOD'])";
///
/// // Combine an authority check with a sign-in requirement.
/// const combined = "isAuthenticated() && hasAuthority('users:write')";
///
/// // Post-authorization: the caller may only see their own report.
/// const post = 'returnObject.ownerId == authentication.name';
///
/// final parser = SecurityExpressionParser();
/// final granted = parser.evaluate(expression, context);
/// ```
///
/// ### Tokenization
/// Whitespace is ignored; quoted strings are consumed as one token; operators
/// are recognized greedily; and `.`, `(`, `)`, `,`, `?`, `:`, `[` and `]` are
/// punctuation. Token lists are cached per expression string in a bounded
/// least-recently-used map, so repeated checks do not re-tokenize and unbounded
/// expressions cannot grow memory forever.
///
/// ### Errors
/// [ParserException] is thrown for unbalanced parentheses or brackets,
/// missing operands, unknown identifiers or functions, incorrect function
/// arity, non-boolean operands, invalid regular expressions, and trailing
/// tokens left after a complete expression.
/// {@endtemplate}
class SecurityExpressionParser {
  /// Role prefix used by `hasRole` / `hasAnyRole`. Defaults to `'ROLE_'`.
  ///
  /// A role name that already begins with this prefix is used unchanged.
  final String rolePrefix;

  /// Tokenised forms, keyed by expression source.
  ///
  /// Insertion order doubles as least-recently-used order: reading an entry
  /// moves it to the end and inserting past [_MAX_TOKEN_CACHE_ENTRIES] evicts the
  /// oldest entry.
  static final Map<String, List<String>> _TOKEN_CACHE = {};

  /// Upper bound on cached token lists.
  static const int _MAX_TOKEN_CACHE_ENTRIES = 256;

  /// {@macro security_expression_parser}
  ///
  /// Creates a parser with an optional custom [rolePrefix].
  ///
  /// ### Parameters
  /// - [rolePrefix]: prefix applied to bare role names; defaults to `'ROLE_'`.
  const SecurityExpressionParser({this.rolePrefix = 'ROLE_'});

  /// {@template security_expression_parser_evaluate}
  /// Evaluates [expression] against [context] and returns the boolean result.
  ///
  /// The expression is tokenized once and compiled to an expression tree for
  /// each call. Evaluation is lazy where the language allows it and stateless
  /// between calls.
  ///
  /// ### Parameters
  /// - [expression]: the security expression to evaluate; see the class-level
  ///   grammar for supported syntax.
  /// - [context]: supplies authentication, arguments, return value, request,
  ///   pods, permission evaluator, and role hierarchy.
  ///
  /// ### Returns
  /// `true` when the expression grants access, `false` otherwise. An
  /// expression that cannot resolve its value is a denial (`false`).
  ///
  /// ### Throws
  /// [ParserException] when the expression is malformed, contains an unknown
  /// identifier or function, or leaves unconsumed trailing tokens.
  ///
  /// ### Example
  /// ```dart
  /// final parser = SecurityExpressionParser();
  /// final granted = parser.evaluate(
  ///   "hasRole('ADMIN') or #userId == authentication.name",
  ///   context,
  /// );
  /// ```
  /// {@endtemplate}
  bool evaluate(String expression, SecurityExpressionContext context) {
    final tokens = _tokensFor(expression);
    final parser = _ExpressionParser(tokens, expression);
    final node = parser.parse();
    final value = node.evaluate(_EvaluationContext(context, rolePrefix, expression));
    if (value is bool) return value;
    if (_isUnresolved(value) || value == null) return false;
    throw ParserException('Security expression "$expression" did not evaluate to a boolean');
  }

  /// Returns the cached tokens for [expression], tokenizing on a miss.
  ///
  /// A hit is moved to the end of the insertion-ordered cache so the least
  /// recently used entry is always first; inserting beyond
  /// [_MAX_TOKEN_CACHE_ENTRIES] evicts that first entry.
  static List<String> _tokensFor(String expression) {
    final cached = _TOKEN_CACHE.remove(expression);
    if (cached != null) {
      _TOKEN_CACHE[expression] = cached;
      return cached;
    }

    final tokens = List<String>.unmodifiable(_tokenize(expression));
    _TOKEN_CACHE[expression] = tokens;
    if (_TOKEN_CACHE.length > _MAX_TOKEN_CACHE_ENTRIES) {
      _TOKEN_CACHE.remove(_TOKEN_CACHE.keys.first);
    }
    return tokens;
  }

  /// {@template security_expression_parser_tokenize}
  /// Splits the raw [input] into the tokens consumed by [_ExpressionParser].
  ///
  /// Whitespace is skipped. Quoted strings become one token including their
  /// quotes and escapes. The three-character selection/projection openers
  /// (`.?[`, `.![`) and the multi-character operators (`&&`, `||`, `==`, `!=`,
  /// `<=`, `>=`, `?:`) stay intact. `#name` and `@name` are single tokens. Every
  /// other word, number, or punctuation character becomes its own token.
  ///
  /// ### Parameters
  /// - [input]: the raw expression source.
  ///
  /// ### Returns
  /// An ordered list of tokens; an empty expression yields an empty list.
  ///
  /// ### Throws
  /// [ParserException] for an unterminated string literal, a stray `#` or `@`,
  /// or a single `&`, `|` or `=`.
  /// {@endtemplate}
  static List<String> _tokenize(String input) {
    final tokens = <String>[];
    var i = 0;
    while (i < input.length) {
      final ch = input[i];
      if (ch.trim().isEmpty) {
        i++;
        continue;
      }

      if (ch == '\'' || ch == '"') {
        final start = i;
        final quote = ch;
        i++;
        var closed = false;
        while (i < input.length) {
          final c = input[i];
          if (c == '\\' && i + 1 < input.length) {
            i += 2;
            continue;
          }
          if (c == quote) {
            i++;
            closed = true;
            break;
          }
          i++;
        }
        if (!closed) {
          throw ParserException('Unterminated string literal in security expression');
        }
        tokens.add(input.substring(start, i));
        continue;
      }

      if (i + 3 <= input.length) {
        final three = input.substring(i, i + 3);
        if (three == '.?[' || three == '.![') {
          tokens.add(three);
          i += 3;
          continue;
        }
      }

      if (i + 2 <= input.length) {
        final two = input.substring(i, i + 2);
        if (two == '&&' || two == '||' || two == '==' || two == '!=' ||
            two == '<=' || two == '>=' || two == '?:') {
          tokens.add(two);
          i += 2;
          continue;
        }
      }

      if ('()[],.?:!<>+-*/%'.contains(ch)) {
        tokens.add(ch);
        i++;
        continue;
      }

      if (ch == '#') {
        final start = i;
        i++;
        while (i < input.length && _isIdentifierPart(input[i])) {
          i++;
        }
        if (i == start + 1) {
          throw ParserException('Expected an identifier after "#" in security expression');
        }
        tokens.add(input.substring(start, i));
        continue;
      }

      if (ch == '@') {
        final start = i;
        i++;
        while (i < input.length && _isIdentifierPart(input[i])) {
          i++;
        }
        if (i == start + 1) {
          throw ParserException('Expected a pod name after "@" in security expression');
        }
        tokens.add(input.substring(start, i));
        continue;
      }

      if (_isDigit(ch)) {
        final start = i;
        while (i < input.length && _isDigit(input[i])) {
          i++;
        }
        if (i + 1 < input.length && input[i] == '.' && _isDigit(input[i + 1])) {
          i++;
          while (i < input.length && _isDigit(input[i])) {
            i++;
          }
        }
        tokens.add(input.substring(start, i));
        continue;
      }

      if (_isIdentifierStart(ch)) {
        final start = i;
        while (i < input.length && _isIdentifierPart(input[i])) {
          i++;
        }
        tokens.add(input.substring(start, i));
        continue;
      }

      if (ch == '=') {
        throw ParserException('Unexpected "=" in security expression; use "==" to compare');
      }
      if (ch == '&' || ch == '|') {
        throw ParserException('Unexpected "$ch" in security expression');
      }

      // Anything else is kept as a one-character token so the parser can
      // report it with its exact position in the expression.
      tokens.add(ch);
      i++;
    }
    return tokens;
  }
}

bool _isDigit(String ch) {
  final code = ch.codeUnitAt(0);
  return code >= 0x30 && code <= 0x39;
}

bool _isIdentifierStart(String ch) {
  final code = ch.codeUnitAt(0);
  return ch == '_' || ch == '\$' ||
      (code >= 0x41 && code <= 0x5a) ||
      (code >= 0x61 && code <= 0x7a);
}

bool _isIdentifierPart(String ch) => _isIdentifierStart(ch) || _isDigit(ch);

/// {@template _expression_parser}
/// Recursive-descent reader that turns a token list into an expression tree.
///
/// One instance is created per [SecurityExpressionParser.evaluate] call. It
/// holds a cursor into [_tokens] and the original [_expression] for error
/// messages; grammar rules are implemented by the `_parse*` methods from
/// loosest to tightest binding.
///
/// ### Contract
/// - [parse] consumes exactly one complete expression.
/// - Malformed input is reported with [ParserException] naming the expression.
/// {@endtemplate}
final class _ExpressionParser {
  final List<String> _tokens;
  final String _expression;
  int _pos = 0;

  _ExpressionParser(this._tokens, this._expression);

  bool isAtEnd() => _pos >= _tokens.length;

  String peek() => _tokens[_pos];

  String advance() => _tokens[_pos++];

  bool _match(String expected) {
    if (!isAtEnd() && _tokens[_pos] == expected) {
      _pos++;
      return true;
    }
    return false;
  }

  bool _matchKeyword(String keyword) {
    if (!isAtEnd() && _tokens[_pos].toLowerCase() == keyword) {
      _pos++;
      return true;
    }
    return false;
  }

  void _expect(String expected) {
    if (_match(expected)) return;
    if (isAtEnd()) {
      throw ParserException('Expected "$expected" but reached the end of security expression "$_expression"');
    }
    throw ParserException('Expected "$expected" but found "${peek()}" in security expression "$_expression"');
  }

  String _expectPropertyName() {
    if (isAtEnd()) {
      throw ParserException('Expected a property name after "." in security expression "$_expression"');
    }
    final token = advance();
    if (!_isIdentifierToken(token)) {
      throw ParserException('Expected a property name after "." but found "$token" in security expression "$_expression"');
    }
    return token;
  }

  /// Parses the whole token stream into one expression.
  _Expression parse() {
    if (isAtEnd()) {
      throw ParserException('Empty security expression');
    }
    final node = _parseTernary();
    if (!isAtEnd()) {
      throw ParserException('Unexpected token "${peek()}" in security expression "$_expression"');
    }
    return node;
  }

  _Expression _parseTernary() {
    var condition = _parseOr();
    while (!isAtEnd()) {
      if (_match('?:')) {
        condition = _ElvisExpression(condition, _parseTernary());
        continue;
      }
      if (_match('?')) {
        final ifTrue = _parseTernary();
        _expect(':');
        final ifFalse = _parseTernary();
        condition = _TernaryExpression(condition, ifTrue, ifFalse);
        continue;
      }
      break;
    }
    return condition;
  }

  _Expression _parseOr() {
    var left = _parseAnd();
    while (_match('||') || _matchKeyword('or')) {
      left = _BinaryExpression('||', left, _parseAnd());
    }
    return left;
  }

  _Expression _parseAnd() {
    var left = _parseComparison();
    while (_match('&&') || _matchKeyword('and')) {
      left = _BinaryExpression('&&', left, _parseComparison());
    }
    return left;
  }

  _Expression _parseComparison() {
    var left = _parseAdditive();
    while (!isAtEnd()) {
      final token = peek();
      final lower = token.toLowerCase();
      final String operator;
      if (token == '==' || token == '!=' || token == '<' || token == '>' ||
          token == '<=' || token == '>=') {
        operator = token;
      } else if (lower == 'in' || lower == 'matches' || lower == 'between') {
        operator = lower;
      } else {
        break;
      }
      advance();
      left = _BinaryExpression(operator, left, _parseAdditive());
    }
    return left;
  }

  _Expression _parseAdditive() {
    var left = _parseMultiplicative();
    while (!isAtEnd() && (peek() == '+' || peek() == '-')) {
      final operator = advance();
      left = _BinaryExpression(operator, left, _parseMultiplicative());
    }
    return left;
  }

  _Expression _parseMultiplicative() {
    var left = _parseUnary();
    while (!isAtEnd() && (peek() == '*' || peek() == '/' || peek() == '%')) {
      final operator = advance();
      left = _BinaryExpression(operator, left, _parseUnary());
    }
    return left;
  }

  _Expression _parseUnary() {
    if (_match('!') || _matchKeyword('not')) {
      return _UnaryExpression('!', _parseUnary());
    }
    if (_match('-')) {
      return _UnaryExpression('-', _parseUnary());
    }
    if (_match('+')) {
      return _parseUnary();
    }
    return _parsePostfix();
  }

  _Expression _parsePostfix() {
    var node = _parsePrimary();
    while (!isAtEnd()) {
      if (_match('.')) {
        node = _PropertyExpression(node, _expectPropertyName());
      } else if (_match('.?[')) {
        final filter = _parseTernary();
        _expect(']');
        node = _SelectionExpression(node, filter);
      } else if (_match('.![')) {
        final projection = _parseTernary();
        _expect(']');
        node = _ProjectionExpression(node, projection);
      } else {
        break;
      }
    }
    return node;
  }

  _Expression _parsePrimary() {
    if (_match('(')) {
      final inner = _parseTernary();
      _expect(')');
      return inner;
    }

    if (_match('[')) {
      final elements = <_Expression>[];
      if (!_match(']')) {
        do {
          elements.add(_parseTernary());
        } while (_match(','));
        _expect(']');
      }
      return _ListExpression(elements);
    }

    if (isAtEnd()) {
      throw ParserException('Unexpected end of security expression "$_expression"');
    }

    final token = advance();
    if (token == 'true') return const _LiteralExpression(true);
    if (token == 'false') return const _LiteralExpression(false);
    if (token == 'null') return const _LiteralExpression(null);
    if (_isQuoted(token)) return _LiteralExpression(_unquote(token));

    final number = num.tryParse(token);
    if (number != null) return _LiteralExpression(number);

    if (token.startsWith('#')) return _VariableExpression(token.substring(1));
    if (token.startsWith('@')) return _PodExpression(token.substring(1));

    if (token == 'T' && !isAtEnd() && peek() == '(') {
      advance();
      return _TypeReferenceExpression(_readTypeName());
    }

    if (_isIdentifierToken(token)) {
      if (!isAtEnd() && peek() == '(') {
        advance();
        final arguments = _parseArgumentList();
        _expect(')');
        return _FunctionExpression(token, arguments);
      }
      if (_bareFunctionNames.contains(token)) {
        return _FunctionExpression(token, const []);
      }
      return _IdentifierExpression(token);
    }

    throw ParserException('Unexpected token "$token" in security expression "$_expression"');
  }

  List<_Expression> _parseArgumentList() {
    final arguments = <_Expression>[];
    if (!isAtEnd() && peek() == ')') return arguments;
    while (true) {
      arguments.add(_parseTernary());
      if (_match(',')) {
        if (!isAtEnd() && peek() == ')') break;
        continue;
      }
      break;
    }
    return arguments;
  }

  String _readTypeName() {
    final buffer = StringBuffer();
    var depth = 0;
    while (!isAtEnd()) {
      final token = advance();
      if (token == '(') {
        depth++;
      } else if (token == ')') {
        if (depth == 0) {
          final name = buffer.toString();
          if (name.isEmpty) {
            throw ParserException('Empty type reference "T()" in security expression "$_expression"');
          }
          return name;
        }
        depth--;
      }
      buffer.write(token);
    }
    throw ParserException('Missing ")" after "T(" in security expression "$_expression"');
  }
}

const Set<String> _bareFunctionNames = {
  'permitAll',
  'denyAll',
  'isAuthenticated',
  'isAnonymous',
  'isFullyAuthenticated',
  'isRememberMe',
};

bool _isIdentifierToken(String token) =>
    token.isNotEmpty && _isIdentifierStart(token[0]);

bool _isQuoted(String token) =>
    token.length >= 2 &&
    ((token.startsWith("'") && token.endsWith("'")) ||
        (token.startsWith('"') && token.endsWith('"')));

/// Removes the surrounding quotes from [token] and expands backslash escapes.
String _unquote(String token) {
  const escapes = {
    'n': '\n',
    'r': '\r',
    't': '\t',
    'b': '\b',
    'f': '\f',
    '\\': '\\',
    "'": "'",
    '"': '"',
  };

  final body = token.substring(1, token.length - 1);
  final buffer = StringBuffer();
  for (var i = 0; i < body.length; i++) {
    final ch = body[i];
    if (ch == '\\' && i + 1 < body.length) {
      final next = body[++i];
      buffer.write(escapes[next] ?? next);
    } else {
      buffer.write(ch);
    }
  }
  return buffer.toString();
}

/// {@template _evaluation_context}
/// Per-evaluation state shared by every node in an expression tree.
///
/// It holds the caller's [SecurityExpressionContext], the parser's role
/// prefix, the original expression text (for error messages), and the current
/// collection element bound to `#this` during selection or projection.
/// {@endtemplate}
final class _EvaluationContext {
  final SecurityExpressionContext context;
  final String rolePrefix;
  final String expression;
  final Object? thisObject;

  const _EvaluationContext(this.context, this.rolePrefix, this.expression, {this.thisObject});

  _EvaluationContext withThis(Object? value) =>
      _EvaluationContext(context, rolePrefix, expression, thisObject: value);

  AuthenticationTrustResolver obtainTrustResolver() => const AuthenticationTrustResolverImpl();
}

/// {@template _expression}
/// One node of a compiled security expression.
///
/// Nodes evaluate to `Object?` so the same tree serves boolean rules,
/// comparisons, and arithmetic. [_unresolved] propagates through value nodes
/// and is treated as a denial wherever a boolean is required.
/// {@endtemplate}
sealed class _Expression {
  const _Expression();

  Object? evaluate(_EvaluationContext environment);
}

final class _LiteralExpression extends _Expression {
  final Object? value;

  const _LiteralExpression(this.value);

  @override
  Object? evaluate(_EvaluationContext environment) => value;
}

final class _ListExpression extends _Expression {
  final List<_Expression> elements;

  const _ListExpression(this.elements);

  @override
  Object? evaluate(_EvaluationContext environment) =>
      elements.map((element) => element.evaluate(environment)).toList(growable: false);
}

final class _VariableExpression extends _Expression {
  final String name;

  const _VariableExpression(this.name);

  @override
  Object? evaluate(_EvaluationContext environment) {
    if (name == 'this') return environment.thisObject ?? _unresolved;
    final arguments = environment.context.arguments;
    return arguments.containsKey(name) ? arguments[name] : _unresolved;
  }
}

final class _IdentifierExpression extends _Expression {
  final String name;

  const _IdentifierExpression(this.name);

  @override
  Object? evaluate(_EvaluationContext environment) {
    switch (name) {
      case 'authentication':
        return environment.context.authentication ?? _unresolved;
      case 'principal':
        final authentication = environment.context.authentication;
        return authentication == null ? _unresolved : authentication.obtainPrincipal();
      case 'returnObject':
        return environment.context.returnObject;
      case 'request':
        return environment.context.request ?? _unresolved;
    }

    final arguments = environment.context.arguments;
    if (arguments.containsKey(name)) return arguments[name];

    throw ParserException(
      'Unknown identifier "$name" in security expression "${environment.expression}"',
    );
  }
}

final class _PodExpression extends _Expression {
  final String name;

  const _PodExpression(this.name);

  @override
  Object? evaluate(_EvaluationContext environment) {
    final pods = environment.context.pods;
    if (!pods.containsKey(name)) {
      throw ParserException(
        'Unknown pod "@$name" in security expression "${environment.expression}"',
      );
    }
    return pods[name];
  }
}

final class _TypeReferenceExpression extends _Expression {
  final String name;

  const _TypeReferenceExpression(this.name);

  @override
  Object? evaluate(_EvaluationContext environment) => SecurityExpressionType(name);
}

final class _PropertyExpression extends _Expression {
  final _Expression target;
  final String property;

  const _PropertyExpression(this.target, this.property);

  @override
  Object? evaluate(_EvaluationContext environment) {
    final value = target.evaluate(environment);
    if (_isUnresolved(value) || value == null) return _unresolved;
    return _resolveProperty(value, property);
  }
}

final class _SelectionExpression extends _Expression {
  final _Expression source;
  final _Expression filter;

  const _SelectionExpression(this.source, this.filter);

  @override
  Object? evaluate(_EvaluationContext environment) {
    final value = source.evaluate(environment);
    if (_isUnresolved(value) || value == null) return _unresolved;

    if (value is Map) {
      final selected = <Object?, Object?>{};
      value.forEach((key, element) {
        if (_isSelected(filter.evaluate(environment.withThis(element)))) {
          selected[key] = element;
        }
      });
      return selected;
    }

    if (value is Iterable) {
      final selected = <Object?>[];
      for (final element in value) {
        if (_isSelected(filter.evaluate(environment.withThis(element)))) {
          selected.add(element);
        }
      }
      return selected;
    }

    throw ParserException(
      'Selection ".?[" requires a collection in security expression "${environment.expression}"',
    );
  }

  bool _isSelected(Object? value) => value is bool && value;
}

final class _ProjectionExpression extends _Expression {
  final _Expression source;
  final _Expression projection;

  const _ProjectionExpression(this.source, this.projection);

  @override
  Object? evaluate(_EvaluationContext environment) {
    final value = source.evaluate(environment);
    if (_isUnresolved(value) || value == null) return _unresolved;

    final Iterable<Object?> elements;
    if (value is Map) {
      elements = value.values;
    } else if (value is Iterable) {
      elements = value;
    } else {
      throw ParserException(
        'Projection ".![" requires a collection in security expression "${environment.expression}"',
      );
    }

    final projected = <Object?>[];
    for (final element in elements) {
      final result = projection.evaluate(environment.withThis(element));
      if (!_isUnresolved(result)) {
        projected.add(result);
      }
    }
    return projected;
  }
}

final class _FunctionExpression extends _Expression {
  final String name;
  final List<_Expression> arguments;

  const _FunctionExpression(this.name, this.arguments);

  @override
  Object? evaluate(_EvaluationContext environment) {
    final values = arguments.map((argument) => argument.evaluate(environment)).toList(growable: false);
    return _evaluateFunction(environment, values);
  }

  Object? _evaluateFunction(_EvaluationContext environment, List<Object?> values) {
    switch (name) {
      case 'permitAll':
        _requireArity(0, values);
        return true;
      case 'denyAll':
        _requireArity(0, values);
        return false;
      case 'isAuthenticated':
        _requireArity(0, values);
        return _isAuthenticated(environment);
      case 'isAnonymous':
        _requireArity(0, values);
        return environment.obtainTrustResolver().isAnonymous(environment.context.authentication);
      case 'isFullyAuthenticated':
        _requireArity(0, values);
        return environment.obtainTrustResolver().isFullyAuthenticated(environment.context.authentication);
      case 'isRememberMe':
        _requireArity(0, values);
        return environment.obtainTrustResolver().isRememberMe(environment.context.authentication);
      case 'hasRole':
        _requireArity(1, values);
        final role = _stringOrNull(values.first);
        if (role == null) return false;
        return _hasAnyAuthority(environment, [_normalizeRole(environment.rolePrefix, role)]);
      case 'hasAnyRole':
        final roles = _stringArguments(values).map((role) => _normalizeRole(environment.rolePrefix, role));
        return _hasAnyAuthority(environment, roles);
      case 'hasAuthority':
        _requireArity(1, values);
        final authority = _stringOrNull(values.first);
        if (authority == null) return false;
        return _hasAnyAuthority(environment, [authority]);
      case 'hasAnyAuthority':
        return _hasAnyAuthority(environment, _stringArguments(values));
      case 'hasPermission':
        _requireArity(2, values);
        final target = values[0];
        final permission = _stringOrNull(values[1]);
        if (_isUnresolved(target) || permission == null) return false;
        return environment.context.permissionEvaluator.hasPermission(
          environment.context.authentication,
          target,
          permission,
        );
      case 'hasIpAddress':
        _requireArity(1, values);
        final range = _stringOrNull(values.first);
        if (range == null) return false;
        return _hasIpAddress(environment, range);
      default:
        throw ParserException('Unknown security expression function "$name"');
    }
  }

  void _requireArity(int expected, List<Object?> values) {
    if (values.length != expected) {
      throw ParserException('$name expects $expected argument(s), got ${values.length}');
    }
  }

  bool _isAuthenticated(_EvaluationContext environment) {
    final authentication = environment.context.authentication;
    return authentication != null &&
        authentication.isAuthenticated() &&
        authentication is! AnonymousAuthenticationToken;
  }

  bool _hasAnyAuthority(_EvaluationContext environment, Iterable<String> required) {
    final authentication = environment.context.authentication;
    if (authentication == null || !authentication.isAuthenticated()) return false;

    final hierarchy = environment.context.roleHierarchy;
    final Iterable<GrantedAuthority> effective = hierarchy != null
        ? hierarchy.obtainReachableGrantedAuthorities(authentication.obtainAuthorities())
        : authentication.obtainAuthorities();

    final granted = effective.map((authority) => authority.obtainAuthority()).toSet();
    for (final authority in required) {
      if (granted.contains(authority)) return true;
    }
    return false;
  }

  String _normalizeRole(String prefix, String role) =>
      role.startsWith(prefix) ? role : '$prefix$role';

  Iterable<String> _stringArguments(List<Object?> values) sync* {
    for (final value in values) {
      if (value is Iterable && value is! String) {
        for (final element in value) {
          final string = _stringOrNull(element);
          if (string != null) yield string;
        }
      } else {
        final string = _stringOrNull(value);
        if (string != null) yield string;
      }
    }
  }

  /// Returns [value] as a string, `null` when it is unresolved or `null`,
  /// and throws when it is another type.
  String? _stringOrNull(Object? value) {
    if (_isUnresolved(value) || value == null) return null;
    if (value is String) return value;
    throw ParserException('$name expects a string argument but got ${value.runtimeType}');
  }

  bool _hasIpAddress(_EvaluationContext environment, String range) {
    final request = environment.context.request;
    if (request == null) return false;
    final origin = request.obtainOrigin();
    final parsed = Uri.tryParse(origin);
    final address = parsed != null && parsed.host.isNotEmpty
        ? parsed.host
        : (origin.isNotEmpty ? origin : request.obtainRequestURI().host);
    return _ipMatches(address, range);
  }
}

final class _UnaryExpression extends _Expression {
  final String operator;
  final _Expression operand;

  const _UnaryExpression(this.operator, this.operand);

  @override
  Object? evaluate(_EvaluationContext environment) {
    final value = operand.evaluate(environment);
    if (_isUnresolved(value)) return _unresolved;

    switch (operator) {
      case '!':
        return !_asBoolean(value, '!', environment);
      case '-':
        if (value is num) return -value;
        if (value == null) return _unresolved;
        throw ParserException(
          'Operator "-" expects a number but got ${value.runtimeType} in "${environment.expression}"',
        );
    }
    throw ParserException('Unknown unary operator "$operator"');
  }
}

final class _BinaryExpression extends _Expression {
  final String operator;
  final _Expression left;
  final _Expression right;

  const _BinaryExpression(this.operator, this.left, this.right);

  @override
  Object? evaluate(_EvaluationContext environment) {
    switch (operator) {
      case '&&':
        if (!_asBoolean(left.evaluate(environment), '&&', environment)) return false;
        return _asBoolean(right.evaluate(environment), '&&', environment);
      case '||':
        if (_asBoolean(left.evaluate(environment), '||', environment)) return true;
        return _asBoolean(right.evaluate(environment), '||', environment);
    }

    final leftValue = left.evaluate(environment);
    final rightValue = right.evaluate(environment);

    switch (operator) {
      case '==':
      case '!=':
        // Fail closed: an unresolved operand denies for both == and !=.
        if (_isUnresolved(leftValue) || _isUnresolved(rightValue)) return false;
        final equal = _valuesEqual(leftValue, rightValue);
        return operator == '==' ? equal : !equal;
      case '<':
      case '>':
      case '<=':
      case '>=':
        final comparison = _compareValues(leftValue, rightValue);
        if (comparison == null) return false;
        switch (operator) {
          case '<':
            return comparison < 0;
          case '>':
            return comparison > 0;
          case '<=':
            return comparison <= 0;
          case '>=':
            return comparison >= 0;
        }
      case 'in':
        return _contains(rightValue, leftValue);
      case 'matches':
        return _matches(leftValue, rightValue);
      case 'between':
        return _between(leftValue, rightValue);
      case '+':
      case '-':
      case '*':
      case '/':
      case '%':
        return _arithmetic(operator, leftValue, rightValue, environment);
    }
    throw ParserException('Unknown binary operator "$operator"');
  }

  bool _valuesEqual(Object? left, Object? right) {
    if (left is List && right is List) {
      if (left.length != right.length) return false;
      for (var i = 0; i < left.length; i++) {
        if (!_valuesEqual(left[i], right[i])) return false;
      }
      return true;
    }
    if (left is Map && right is Map) {
      if (left.length != right.length) return false;
      for (final entry in left.entries) {
        if (!right.containsKey(entry.key)) return false;
        if (!_valuesEqual(entry.value, right[entry.key])) return false;
      }
      return true;
    }
    return left == right;
  }

  int? _compareValues(Object? left, Object? right) {
    if (left == null || right == null) return null;
    if (left is num && right is num) return left.compareTo(right);
    if (left is String && right is String) return left.compareTo(right);
    if (left is Comparable && right is Comparable) {
      try {
        return left.compareTo(right);
      } on Object {
        return null;
      }
    }
    return null;
  }

  bool _contains(Object? container, Object? value) {
    if (_isUnresolved(container) || _isUnresolved(value) || container == null) return false;
    if (container is String) return value is String && container.contains(value);
    if (container is Map) return container.containsKey(value);
    if (container is Iterable) return container.contains(value);
    return false;
  }

  bool _matches(Object? value, Object? pattern) {
    if (_isUnresolved(value) || _isUnresolved(pattern) || value == null || pattern == null) {
      return false;
    }
    final source = value is String ? value : value.toString();
    final regex = pattern is String ? pattern : pattern.toString();
    try {
      return RegExp(regex).hasMatch(source);
    } on FormatException catch (error) {
      throw ParserException('Invalid regular expression "$regex": ${error.message}');
    }
  }

  bool _between(Object? value, Object? range) {
    if (_isUnresolved(value) || _isUnresolved(range) || value == null || range == null) {
      return false;
    }
    if (range is! Iterable) return false;
    final bounds = range.toList(growable: false);
    if (bounds.length != 2) return false;
    final lower = _compareValues(value, bounds[0]);
    final upper = _compareValues(value, bounds[1]);
    if (lower == null || upper == null) return false;
    return lower >= 0 && upper <= 0;
  }

  Object? _arithmetic(
    String operator,
    Object? left,
    Object? right,
    _EvaluationContext environment,
  ) {
    if (_isUnresolved(left) || _isUnresolved(right)) return _unresolved;

    if (operator == '+' && (left is String || right is String)) {
      return '${_stringify(left)}${_stringify(right)}';
    }

    if (left is num && right is num) {
      switch (operator) {
        case '+':
          return left + right;
        case '-':
          return left - right;
        case '*':
          return left * right;
        case '/':
          if (right == 0) {
            throw ParserException('Division by zero in security expression "${environment.expression}"');
          }
          return left / right;
        case '%':
          if (right == 0) {
            throw ParserException('Modulo by zero in security expression "${environment.expression}"');
          }
          return left % right;
      }
    }

    if (left == null || right == null) return _unresolved;
    throw ParserException(
      'Operator "$operator" cannot be applied to ${left.runtimeType} and ${right.runtimeType} '
      'in "${environment.expression}"',
    );
  }

  String _stringify(Object? value) => value is String ? value : '$value';
}

final class _TernaryExpression extends _Expression {
  final _Expression condition;
  final _Expression ifTrue;
  final _Expression ifFalse;

  const _TernaryExpression(this.condition, this.ifTrue, this.ifFalse);

  @override
  Object? evaluate(_EvaluationContext environment) {
    final value = condition.evaluate(environment);
    if (_asBoolean(value, '?:', environment)) return ifTrue.evaluate(environment);
    return ifFalse.evaluate(environment);
  }
}

final class _ElvisExpression extends _Expression {
  final _Expression left;
  final _Expression right;

  const _ElvisExpression(this.left, this.right);

  @override
  Object? evaluate(_EvaluationContext environment) {
    final value = left.evaluate(environment);
    if (_isUnresolved(value) || value == null) return right.evaluate(environment);
    return value;
  }
}

bool _asBoolean(Object? value, String operator, _EvaluationContext environment) {
  if (value is bool) return value;
  if (_isUnresolved(value) || value == null) return false;
  throw ParserException(
    'Operator "$operator" expects a boolean but got ${value.runtimeType} '
    'in "${environment.expression}"',
  );
}

/// Resolves [property] on [target] for the expression language.
///
/// Authentication and request objects are handled explicitly because their
/// interesting state is exposed through getters rather than fields. Every
/// other target goes through [SecurityExpressionPropertyResolvers]; a property
/// the registry cannot answer becomes [_unresolved] rather than `null`.
Object? _resolveProperty(Object target, String property) {
  if (target is Authentication) {
    switch (property) {
      case 'name':
        return target.obtainName();
      case 'principal':
        return target.obtainPrincipal();
      case 'credentials':
        return target.obtainCredentials();
      case 'details':
        return target.obtainDetails();
      case 'authorities':
        return target.obtainAuthorities().map((authority) => authority.obtainAuthority()).toList(growable: false);
      case 'isAuthenticated':
      case 'authenticated':
        return target.isAuthenticated();
    }
  }

  if (target is SecurityRequest) {
    switch (property) {
      case 'method':
        return target.obtainMethod();
      case 'path':
        return target.obtainRequestURI().path;
      case 'uri':
      case 'requestURI':
        return target.obtainRequestURI();
      case 'origin':
        return target.obtainOrigin();
      case 'contextPath':
        return target.obtainContextPath();
      case 'queryString':
        return target.obtainQueryString();
      case 'parameterMap':
      case 'parameters':
        return target.obtainParameterMap();
      case 'attributes':
        return target.obtainAttributes();
      case 'pathVariables':
        return target.obtainPathVariables();
      case 'contentLength':
        return target.obtainContentLength();
    }
  }

  if (target is SecurityExpressionType && property == 'name') {
    return target.name;
  }

  final resolved = SecurityExpressionPropertyResolvers.resolve(target, property);
  return identical(resolved, SecurityExpressionPropertyResolvers.NOT_RESOLVED) ? _unresolved : resolved;
}

/// Matches [address] against [range], which is an exact address or CIDR block.
///
/// IPv4 ranges such as `10.0.0.0/8` are masked and compared numerically. Any
/// other form, including IPv6, falls back to exact string equality. A
/// malformed range never matches.
bool _ipMatches(String address, String range) {
  if (!range.contains('/')) return address == range;

  final parts = range.split('/');
  if (parts.length != 2) return false;

  final network = _parseIpv4(parts[0]);
  final candidate = _parseIpv4(address);
  final prefix = int.tryParse(parts[1]);
  if (network == null || candidate == null || prefix == null || prefix < 0 || prefix > 32) {
    return false;
  }

  final mask = prefix == 0 ? 0 : (0xffffffff << (32 - prefix)) & 0xffffffff;
  return (network & mask) == (candidate & mask);
}

int? _parseIpv4(String value) {
  final parts = value.split('.');
  if (parts.length != 4) return null;
  var result = 0;
  for (final part in parts) {
    final octet = int.tryParse(part);
    if (octet == null || octet < 0 || octet > 255) return null;
    result = (result << 8) | octet;
  }
  return result;
}
