import '../managers/typedefs.dart';
import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;

import '../../core/identity/authentication.dart';
import '../../core/shared/exceptions.dart';
import '../../core/identity/security_context_holder.dart';
import '../../annotation/security_annotations.dart';
import '../managers/authorization_manager.dart';
import '../expression/security_expression_handler.dart';
import '../expression/expression_parser.dart';
import './method_authorization.dart';
import '../managers/role_hierarchy.dart';

/// {@template method_security_interceptor}
/// A compatibility facade that runs method authorization checks around a
/// caller-supplied invocation.
///
/// [intercept] evaluates pre-authorization rules, invokes the supplied
/// function, and then evaluates post-authorization rules against its result.
/// Every rule is resolved through the same [AuthorizationManager]
/// implementations used by the dedicated interceptor pods, so there is a
/// single policy engine behind both entry points.
///
/// Use the `AuthorizationManagerBeforeMethodInterceptor` and
/// `AuthorizationManagerAfterMethodInterceptor` pods when the invocation flows
/// through the interception pipeline; this class is convenient when the caller
/// drives the invocation itself, such as in tests or manual wrappers.
///
/// ### Contract and invariants
/// - Rules are read from [annotations]; unsupported annotation types are skipped.
/// - A denied rule throws [AccessDeniedException] and prevents the invocation
///   from continuing (or, for post-authorization, from returning its result).
/// - [expressionHandler] supplies the parser used for expression-based rules.
/// - [roleHierarchy], when set, is applied to every authority-based rule.
/// - The current authentication is read from [SecurityContextHolder].
///
/// ### Example
/// ```dart
/// final interceptor = MethodSecurityInterceptor(
///   roleHierarchy: RoleHierarchy('ROLE_ADMIN > ROLE_USER'),
/// );
///
/// final result = await interceptor.intercept(
///   annotations: [PreAuthorize("hasRole('ADMIN') or #id == authentication.name")],
///   arguments: {'id': 'alice'},
///   invocation: () => fetchReport('alice'),
/// );
/// ```
/// {@endtemplate}
class MethodSecurityInterceptor {
  /// Expression parser used for `@PreAuthorize` and `@PostAuthorize`.
  final SecurityExpressionHandler expressionHandler;

  /// Optional [RoleHierarchy] applied to authority checks.
  final RoleHierarchy? roleHierarchy;

  /// Strategy behind `hasPermission(...)`.
  final PermissionEvaluator permissionEvaluator;

  /// {@macro method_security_interceptor}
  ///
  /// Creates a facade with an optional expression handler and role hierarchy.
  ///
  /// ### Parameters
  /// - [expressionHandler]: handler whose parser evaluates expression rules;
  ///   defaults to a const [SecurityExpressionHandler].
  /// - [roleHierarchy]: rules for expanding implied authorities.
  /// - [permissionEvaluator]: permission strategy; defaults to
  ///   [DenyAllPermissionEvaluator].
  const MethodSecurityInterceptor({
    SecurityExpressionHandler? expressionHandler,
    this.roleHierarchy,
    this.permissionEvaluator = const DenyAllPermissionEvaluator(),
  }) : expressionHandler = expressionHandler ?? const SecurityExpressionHandler();

  /// {@template method_security_interceptor_intercept}
  /// Runs pre-authorization, invokes [invocation], then runs post-authorization.
  ///
  /// The invocation is never started when a pre-authorization rule denies
  /// access. A post-authorization denial propagates as an error instead of the
  /// computed result.
  ///
  /// ### Parameters
  /// - [annotations]: security annotations to evaluate, in order.
  /// - [invocation]: deferred function producing the method result.
  /// - [arguments]: named method arguments exposed to expressions.
  ///
  /// ### Returns
  /// The value produced by [invocation], after all rules have passed.
  ///
  /// ### Throws
  /// [AccessDeniedException] if any pre- or post-authorization rule denies.
  ///
  /// ### Example
  /// ```dart
  /// final value = await interceptor.intercept(
  ///   annotations: [PreAuthorize("hasAuthority('reports:read')")],
  ///   invocation: () async => loadReports(),
  /// );
  /// ```
  /// {@endtemplate}
  Future<T> intercept<T>({
    required List<Object> annotations,
    required MethodInvocationSupplier<T> invocation,
    Map<String, Object?> arguments = const {},
  }) async {
    final effectiveArguments = checkPreAuthorization(
      annotations,
      arguments: arguments,
    );
    final result = await invocation();
    final authorized = checkPostAuthorization(
      annotations,
      returnObject: result,
      arguments: effectiveArguments,
    );
    if (authorized is T) return authorized;
    throw IllegalArgumentException(
      'Method security produced ${authorized.runtimeType} for a method '
      'declared to return $T',
    );
  }

  /// {@template method_security_interceptor_check_pre_authorization}
  /// Checks `@PreAuthorize`, `@Secured`, `@RolesAllowed` and `@PreFilter`.
  ///
  /// Each recognized annotation is converted to its [AuthorizationManager] via
  /// [_preManagerFor] and checked against a [MethodAuthorizationContext] built
  /// from [arguments]. `@PreFilter` keeps only the elements that pass its
  /// expression and returns the filtered argument map. Unrecognized
  /// annotations are ignored.
  ///
  /// ### Parameters
  /// - [annotations]: annotations attached to the method being guarded.
  /// - [arguments]: named method arguments exposed to expressions.
  ///
  /// ### Returns
  /// The arguments after every `@PreFilter` has been applied; identical to
  /// [arguments] when no filter is present.
  ///
  /// ### Throws
  /// [AccessDeniedException] when a rule denies access.
  /// [IllegalArgumentException] when a filter target is not a collection.
  /// {@endtemplate}
  Map<String, Object?> checkPreAuthorization(List<Object> annotations, {
    Map<String, Object?> arguments = const {},
  }) {
    final authentication = SecurityContextHolder.obtainContext().authentication;
    var effectiveArguments = arguments;

    for (final annotation in annotations) {
      if (annotation is PreFilter) {
        effectiveArguments = _filterArguments(annotation, effectiveArguments, authentication);
        continue;
      }
      final manager = _preManagerFor(annotation);
      if (manager == null) continue;
      final context = MethodAuthorizationContext(arguments: effectiveArguments);
      if (!manager.check(() => authentication, context).isGranted()) {
        throw AccessDeniedException('Access denied by $annotation');
      }
    }
    return effectiveArguments;
  }

  /// {@template method_security_interceptor_check_post_authorization}
  /// Checks `@PostAuthorize`, `@AuthorizeReturnObject` and `@PostFilter`
  /// against [returnObject].
  ///
  /// A [MethodAuthorizationContext] carrying both the arguments and the result
  /// is built, so expressions may reference `returnObject.*` as well as
  /// `#argument` and `authentication.*`. A `@PostFilter` on a collection
  /// returns a filtered copy; other results are returned unchanged.
  ///
  /// ### Parameters
  /// - [annotations]: annotations attached to the method being guarded.
  /// - [returnObject]: the value returned by the guarded method.
  /// - [arguments]: named method arguments exposed to expressions.
  ///
  /// ### Returns
  /// [returnObject], or the filtered value when a `@PostFilter` applies.
  ///
  /// ### Throws
  /// [AccessDeniedException] when a rule denies access.
  /// {@endtemplate}
  Object? checkPostAuthorization(List<Object> annotations, {
    required Object? returnObject,
    Map<String, Object?> arguments = const {},
  }) {
    final authentication = SecurityContextHolder.obtainContext().authentication;
    final context = MethodAuthorizationContext(
      arguments: arguments,
      returnObject: returnObject,
    );

    var current = returnObject;
    for (final annotation in annotations) {
      if (annotation is PostAuthorize) {
        final manager = PostAuthorizeAuthorizationManager(
          annotation.value,
          parser: expressionHandler.parser,
          roleHierarchy: roleHierarchy,
          permissionEvaluator: permissionEvaluator,
        );
        if (!manager.check(() => authentication, context).isGranted()) {
          throw AccessDeniedException('Access denied by $annotation');
        }
      } else if (annotation is AuthorizeReturnObject) {
        if (!_evaluate(annotation.value, context, authentication)) {
          throw AccessDeniedException('Access denied by $annotation');
        }
      } else if (annotation is PostFilter && current != null) {
        current = _filterReturn(annotation, current, context, authentication);
      }
    }
    return current;
  }

  /// Filters an argument map for a `@PreFilter`.
  ///
  /// Only the expression view of the arguments is filtered; the invocation
  /// closure keeps the original values.
  Map<String, Object?> _filterArguments(
    PreFilter annotation,
    Map<String, Object?> arguments,
    Authentication? authentication,
  ) {
    final target = annotation.filterTarget;
    final result = <String, Object?>{};
    if (target != null && !arguments.containsKey(target)) {
      throw IllegalArgumentException('@PreFilter target "$target" is not an argument');
    }
    for (final entry in arguments.entries) {
      if (target != null && entry.key != target) {
        result[entry.key] = entry.value;
        continue;
      }
      final value = entry.value;
      if (value is! Iterable || value is String) {
        throw IllegalArgumentException('@PreFilter target "${entry.key}" is not a collection');
      }
      final kept = value.where((element) => _evaluate(
        annotation.value,
        MethodAuthorizationContext(arguments: arguments),
        authentication,
        filterObject: element,
        hasFilterObject: true,
      )).toList(growable: false);
      result[entry.key] = kept;
    }
    return result;
  }

  /// Filters a returned collection for a `@PostFilter`.
  Object? _filterReturn(
    PostFilter annotation,
    Object returnObject,
    MethodAuthorizationContext context,
    Authentication? authentication,
  ) {
    bool keep(Object? element) => _evaluate(
      annotation.value,
      context,
      authentication,
      filterObject: element,
      hasFilterObject: true,
    );

    if (returnObject is Map) {
      final filtered = <Object?, Object?>{};
      returnObject.forEach((key, value) {
        if (keep(value)) filtered[key] = value;
      });
      return filtered;
    }
    if (returnObject is Iterable) {
      return returnObject.where(keep).toList(growable: false);
    }
    throw IllegalArgumentException(
      '@PostFilter requires an Iterable or Map return value but got '
      '${returnObject.runtimeType}',
    );
  }

  /// Evaluates [expression] against [context].
  bool _evaluate(
    String expression,
    MethodAuthorizationContext context,
    Authentication? authentication, {
    Object? filterObject,
    bool hasFilterObject = false,
  }) {
    final arguments = {
      if (context.obtainTarget() != null) ...{
        'target': context.obtainTarget(),
        'this': context.obtainTarget(),
      },
      ...context.arguments,
      if (hasFilterObject) 'filterObject': filterObject,
    };
    return expressionHandler.evaluate(
      expression,
      SecurityExpressionContext(
        authentication: authentication,
        arguments: arguments,
        returnObject: context.returnObject,
        roleHierarchy: roleHierarchy,
        permissionEvaluator: permissionEvaluator,
      ),
    );
  }

  /// {@template method_security_interceptor_pre_manager_for}
  /// Maps a pre-authorization annotation to the manager that enforces it.
  ///
  /// `PreAuthorize` maps to [PreAuthorizeAuthorizationManager], `Secured` to
  /// [SecuredAuthorizationManager], and `RolesAllowed` to
  /// [Jsr250AuthorizationManager]. Expression rules use the configured
  /// [SecurityExpressionHandler] parser, and every manager receives the
  /// configured [roleHierarchy] and [permissionEvaluator].
  ///
  /// ### Parameters
  /// - [annotation]: the annotation instance to classify.
  ///
  /// ### Returns
  /// The matching manager, or `null` when [annotation] is not a supported
  /// pre-authorization annotation.
  /// {@endtemplate}
  AuthorizationManager<MethodAuthorizationContext>? _preManagerFor(Object annotation) {
    if (annotation is PreAuthorize) {
      return PreAuthorizeAuthorizationManager(
        annotation.value,
        parser: expressionHandler.parser,
        roleHierarchy: roleHierarchy,
        permissionEvaluator: permissionEvaluator,
      );
    }
    if (annotation is Secured) {
      return SecuredAuthorizationManager(
        annotation.value,
        roleHierarchy: roleHierarchy,
      );
    }
    if (annotation is RolesAllowed) {
      return Jsr250AuthorizationManager(
        annotation.value,
        roleHierarchy: roleHierarchy,
      );
    }
    return null;
  }
}