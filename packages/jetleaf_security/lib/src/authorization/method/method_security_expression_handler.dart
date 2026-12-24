import '../../core/identity/authentication.dart';
import '../expression/expression_parser.dart';
import '../managers/role_hierarchy.dart';

/// {@template method_security_expression_context}
/// Everything a method-security expression can read during one evaluation.
///
/// The context is immutable and is rebuilt for each check. It mirrors the
/// request-level [SecurityExpressionContext] but adds the invocation-specific
/// roots that only exist for method interception: the invocation [target], the
/// [returnObject] of a post-invocation check, and the [filterObject] of a
/// collection filter.
///
/// ### Contract
/// - [authentication] may be `null`, which expressions treat as unauthenticated.
/// - [arguments] maps parameter names (or `@SecurityParameter` aliases) to
///   their values.
/// - [permissionEvaluator] backs `hasPermission(target, permission)`.
///
/// ### Example
/// ```dart
/// const context = MethodSecurityExpressionContext(
///   arguments: {'docId': '42'},
///   returnObject: document,
/// );
/// ```
/// {@endtemplate}
final class MethodSecurityExpressionContext {
  /// The current authentication, or `null`.
  final Authentication? authentication;

  /// Named method arguments exposed as `#name`.
  final Map<String, Object?> arguments;

  /// Value returned by the method, for post-invocation checks.
  final Object? returnObject;

  /// Optional role hierarchy used by `hasRole` and `hasAnyRole`.
  final RoleHierarchy? roleHierarchy;

  /// Strategy behind `hasPermission(...)`.
  final PermissionEvaluator permissionEvaluator;

  /// The object the method was invoked on, exposed as `target`.
  final Object? target;

  /// Named objects exposed as `@name`.
  final Map<String, Object?> pods;

  /// Current element during a `@PreFilter` / `@PostFilter` evaluation.
  final Object? filterObject;

  /// Whether [filterObject] was supplied, including when its value is `null`.
  final bool hasFilterObject;

  /// {@macro method_security_expression_context}
  const MethodSecurityExpressionContext({
    this.authentication,
    this.arguments = const {},
    this.returnObject,
    this.roleHierarchy,
    this.permissionEvaluator = const DenyAllPermissionEvaluator(),
    this.target,
    this.pods = const {},
    this.filterObject,
    this.hasFilterObject = false,
  });

  /// Returns a copy with [filterObject] replaced.
  ///
  /// Used by filtering to evaluate the same rule once per element without
  /// rebuilding the rest of the context.
  MethodSecurityExpressionContext withFilterObject(Object? value) => MethodSecurityExpressionContext(
    authentication: authentication,
    arguments: arguments,
    returnObject: returnObject,
    roleHierarchy: roleHierarchy,
    permissionEvaluator: permissionEvaluator,
    target: target,
    pods: pods,
    filterObject: value,
    hasFilterObject: true,
  );
}

/// {@template method_security_expression_root}
/// The root variables that method-security expressions resolve in addition to
/// ordinary method arguments.
///
/// The expression language resolves bare identifiers from the arguments map, so
/// the root is merged into that map: [target] is exposed as both `target` and
/// `this`, and [filterObject] as `filterObject`. User-supplied arguments keep
/// precedence over root values with the same name.
///
/// ### Example
/// ```dart
/// final root = MethodSecurityExpressionRoot(target: service, filterObject: doc);
/// final arguments = {...root.toArguments(), '#doc': doc};
/// ```
/// {@endtemplate}
final class MethodSecurityExpressionRoot {
  /// The object the intercepted method was invoked on.
  final Object? target;

  /// The current collection element during filtering.
  final Object? filterObject;

  /// Whether [filterObject] was supplied, including when it is `null`.
  final bool hasFilterObject;

  /// The value returned by the method, when known.
  final Object? returnObject;

  /// {@macro method_security_expression_root}
  const MethodSecurityExpressionRoot({
    this.target,
    this.filterObject,
    this.hasFilterObject = false,
    this.returnObject,
  });

  /// Arguments contributed by this root, before user arguments are merged.
  Map<String, Object?> toArguments() => {
    if (target != null) ...{
      'target': target,
      'this': target,
    },
    if (hasFilterObject) 'filterObject': filterObject,
  };
}

/// {@template method_security_expression_handler}
/// Extension seam for evaluating method-security expressions.
///
/// Applications replace [MethodSecurityExpressionHandler.DEFAULT_HANDLER]
/// through the interceptors' constructors to change how expressions are
/// evaluated, for example to install a different parser or a domain-specific
/// permission evaluator. The default implementation is
/// [DefaultMethodSecurityExpressionHandler].
///
/// ### Contract
/// - [evaluate] returns `true` only when access is granted.
/// - [filter] keeps the elements for which the filter expression is `true`.
/// - [parser] is the parser used by the expression-backed authorization
///   managers, so a custom handler also changes their behaviour.
/// - Implementations must be safe to call concurrently.
/// {@endtemplate}
abstract interface class MethodSecurityExpressionHandler {
  /// The default handler shared by the framework interceptors.
  static const MethodSecurityExpressionHandler DEFAULT_HANDLER = DefaultMethodSecurityExpressionHandler();

  /// Parser used by expression-backed authorization managers.
  SecurityExpressionParser obtainParser();

  /// Evaluates [expression] against [context].
  bool evaluate(String expression, MethodSecurityExpressionContext context);

  /// Keeps the elements of [elements] that pass [expression].
  Iterable<Object?> filter(
    String expression,
    MethodSecurityExpressionContext context,
    Iterable<Object?> elements,
  );
}

/// {@template default_method_security_expression_handler}
/// The default [MethodSecurityExpressionHandler].
///
/// It adapts a [MethodSecurityExpressionContext] and
/// [MethodSecurityExpressionRoot] into a [SecurityExpressionContext] and
/// delegates evaluation to [parser]. Because the expression language resolves
/// roots from the arguments map, no parser change is needed to expose
/// `target`, `this` or `filterObject`.
/// {@endtemplate}
final class DefaultMethodSecurityExpressionHandler
    implements MethodSecurityExpressionHandler {
  final SecurityExpressionParser parser;
  @override
  SecurityExpressionParser obtainParser() => parser;

  /// {@macro default_method_security_expression_handler}
  const DefaultMethodSecurityExpressionHandler({
    this.parser = const SecurityExpressionParser(),
  });

  @override
  bool evaluate(String expression, MethodSecurityExpressionContext context) {
    final root = MethodSecurityExpressionRoot(
      target: context.target,
      filterObject: context.filterObject,
      hasFilterObject: context.hasFilterObject,
      returnObject: context.returnObject,
    );
    final arguments = <String, Object?>{
      ...root.toArguments(),
      ...context.arguments,
    };

    return parser.evaluate(
      expression,
      SecurityExpressionContext(
        authentication: context.authentication,
        arguments: arguments,
        returnObject: context.returnObject,
        roleHierarchy: context.roleHierarchy,
        pods: context.pods,
        permissionEvaluator: context.permissionEvaluator,
      ),
    );
  }

  @override
  Iterable<Object?> filter(
    String expression,
    MethodSecurityExpressionContext context,
    Iterable<Object?> elements,
  ) => elements.where((element) => evaluate(expression, context.withFilterObject(element)));
}
