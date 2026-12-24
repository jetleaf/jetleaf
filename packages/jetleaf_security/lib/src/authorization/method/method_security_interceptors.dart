import 'package:jetleaf_core/intercept.dart';
import 'package:jetleaf_core/lang.dart';

import '../../core/shared/exceptions.dart';
import '../../core/identity/security_context_holder.dart';
import '../../annotation/security_annotations.dart';
import '../managers/authorization_manager.dart';
import '../expression/expression_parser.dart';
import '../managers/role_hierarchy.dart';
import './method_authorization.dart';
import './method_security_argument_resolver.dart';
import './method_security_expression_handler.dart';
import './method_security_metadata_source.dart';

export './method_security_argument_resolver.dart';
export './method_security_expression_handler.dart';

/// {@template bind_method_arguments}
/// Binds `#param` names from reflective parameter metadata.
///
/// This is the function form of
/// [DefaultMethodSecurityArgumentResolver.resolveArguments]. Positional values
/// are bound by position, named values by name, and parameter annotations
/// (`@SecurityParameter`, `@AuthenticationPrincipal`,
/// `@CurrentSecurityContext`) decide the
/// final expression name and value.
///
/// ### Parameters
/// - [invocation]: the invocation whose arguments and method metadata are read.
///
/// ### Returns
/// A map from expression name to value. An invocation without an
/// [MethodInvocation] yields an empty map.
///
/// ### Example
/// ```dart
/// final arguments = bindMethodArguments(invocation);
/// // e.g. {'userId': 'alice'} for `getReport(String userId)`.
/// ```
/// {@endtemplate}
Map<String, Object?> bindMethodArguments(MethodInvocation invocation) =>
    const DefaultMethodSecurityArgumentResolver().resolveArguments(invocation);

/// {@template authorization_manager_before_method_interceptor}
/// A Jetleaf `MethodBeforeInterceptor` that enforces pre-authorization.
///
/// The interceptor asks its [metadataSource] for the security attributes on a
/// method, converts each supported attribute into an [AuthorizationManager]
/// through `_managerFor`, and throws [AccessDeniedException] when any check
/// denies. Checks run before the target method is invoked.
///
/// ### Contract and invariants
/// - [canIntercept] returns `true` only when the method carries a
///   `PreAuthorize`, `Secured`, `RolesAllowed` or `PreFilter` attribute.
/// - `PostAuthorize`, `PostFilter` and `AuthorizeReturnObject` belong to
///   [AuthorizationManagerAfterMethodInterceptor]; alone they do not activate
///   this interceptor.
/// - Arguments are bound with [bindMethodArguments] and exposed to expressions.
/// - `@PreFilter` checks every element of the target collection. Because
///   [MethodInvocation] arguments are immutable, a rejected element denies the
///   call; callers that own the arguments can drop rejected elements first.
/// - The authentication is resolved lazily from [SecurityContextHolder].
/// - [expressionHandler] supplies the parser and evaluation strategy, and
///   [permissionEvaluator] backs `hasPermission(...)`.
///
/// ### Example
/// ```dart
/// const interceptor = AuthorizationManagerBeforeMethodInterceptor(
///   metadataSource: PrePostAnnotationSecurityMetadataSource(),
///   roleHierarchy: RoleHierarchy('ROLE_ADMIN > ROLE_USER'),
/// );
/// ```
/// {@endtemplate}
final class AuthorizationManagerBeforeMethodInterceptor
    implements MethodBeforeInterceptor {
  /// Source of security attributes.
  final MethodSecurityMetadataSource metadataSource;

  /// Optional role hierarchy for expression evaluation.
  final RoleHierarchy? roleHierarchy;

  /// Strategy used to evaluate and filter expressions.
  final MethodSecurityExpressionHandler expressionHandler;

  /// Strategy behind `hasPermission(...)`.
  final PermissionEvaluator permissionEvaluator;

  /// Strategy that binds invocation arguments.
  final MethodSecurityArgumentResolver argumentResolver;

  /// {@macro authorization_manager_before_method_interceptor}
  ///
  /// Creates a pre-authorization interceptor.
  ///
  /// ### Parameters
  /// - [metadataSource]: discovers security attributes; defaults to
  ///   [PrePostAnnotationSecurityMetadataSource].
  /// - [roleHierarchy]: optional rules for expanding implied authorities.
  /// - [expressionHandler]: expression evaluation strategy; defaults to
  ///   [MethodSecurityExpressionHandler.DEFAULT_HANDLER].
  /// - [permissionEvaluator]: permission strategy; defaults to
  ///   [DenyAllPermissionEvaluator].
  /// - [argumentResolver]: argument binding; defaults to
  ///   [DefaultMethodSecurityArgumentResolver].
  const AuthorizationManagerBeforeMethodInterceptor({
    this.metadataSource = const PrePostAnnotationSecurityMetadataSource(),
    this.roleHierarchy,
    this.expressionHandler = MethodSecurityExpressionHandler.DEFAULT_HANDLER,
    this.permissionEvaluator = const DenyAllPermissionEvaluator(),
    this.argumentResolver = const DefaultMethodSecurityArgumentResolver(),
  });

  /// {@template authorization_manager_before_method_interceptor_equalized_properties}
  /// Returns the properties that define this interceptor's equality.
  ///
  /// ### Returns
  /// The collaborators used by `EqualsAndHashCode`.
  /// {@endtemplate}
  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    metadataSource,
    roleHierarchy,
    expressionHandler,
    permissionEvaluator,
    argumentResolver,
  ];

  /// {@template authorization_manager_before_method_interceptor_can_intercept}
  /// Reports whether the method carries a supported pre-authorization attribute.
  ///
  /// ### Parameters
  /// - [method]: the method whose attributes are inspected.
  ///
  /// ### Returns
  /// `true` when [metadataSource] exposes a `PreAuthorize`, `Secured`,
  /// `RolesAllowed` or `PreFilter` attribute.
  /// {@endtemplate}
  @override
  bool canIntercept(Method method) =>
      metadataSource.obtainAttributes(method).any(_isBeforeAttribute);

  /// {@template authorization_manager_before_method_interceptor_before_invocation}
  /// Checks every pre-authorization attribute before the method proceeds.
  ///
  /// A [MethodAuthorizationContext] is built from the invocation and its bound
  /// arguments. Each recognized attribute is checked in order; the first denial
  /// throws and stops the invocation.
  ///
  /// ### Parameters
  /// - [invocation]: the invocation being guarded.
  ///
  /// ### Returns
  /// A [Future] that completes when all checks pass.
  ///
  /// ### Throws
  /// [AccessDeniedException] when a check denies access.
  /// {@endtemplate}
  @override
  Future<void> beforeInvocation<T>(MethodInvocation<T> invocation) async {
    final context = MethodAuthorizationContext(
      invocation: invocation,
      arguments: argumentResolver.resolveArguments(invocation),
    );

    for (final attribute in metadataSource.obtainAttributes(invocation.getMethod())) {
      if (attribute is PreFilter) {
        _checkPreFilter(attribute, context);
        continue;
      }
      final manager = _managerFor(attribute);
      if (manager == null) continue;
      if (!manager.check(() => SecurityContextHolder.obtainContext().authentication, context).isGranted()) {
        throw AccessDeniedException('Access denied by $attribute');
      }
    }
  }

  /// Checks each element of a `@PreFilter` target collection.
  void _checkPreFilter(PreFilter annotation, MethodAuthorizationContext context) {
    final target = annotation.filterTarget;
    final entries = target == null
        ? context.arguments.entries
            .where((entry) => entry.value is Iterable && entry.value is! String)
            .toList(growable: false)
        : [MapEntry<String, Object?>(target, context.arguments[target])];

    for (final entry in entries) {
      final value = entry.value;
      if (value is! Iterable || value is String) {
        throw IllegalArgumentException(
          '@PreFilter target "${entry.key}" is not a collection',
        );
      }
      for (final element in value) {
        if (!_evaluate(annotation.value, context, filterObject: element)) {
          throw AccessDeniedException(
            'Access denied by $annotation for an element of "${entry.key}"',
          );
        }
      }
    }
  }

  /// Evaluates [expression] against the method context.
  bool _evaluate(
    String expression,
    MethodAuthorizationContext context, {
    Object? filterObject,
    Object? returnObject,
  }) {
    final base = MethodSecurityExpressionContext(
      authentication: SecurityContextHolder.obtainContext().authentication,
      arguments: context.obtainExpressionArguments(),
      returnObject: returnObject,
      roleHierarchy: roleHierarchy,
      permissionEvaluator: permissionEvaluator,
      target: context.obtainTarget(),
    );
    return expressionHandler.evaluate(
      expression,
      filterObject == null ? base : base.withFilterObject(filterObject),
    );
  }

  /// {@template authorization_manager_before_method_interceptor_manager_for}
  /// Maps a security attribute to the manager that enforces it.
  ///
  /// `PreAuthorize` maps to [PreAuthorizeAuthorizationManager], `Secured` to
  /// [SecuredAuthorizationManager], and `RolesAllowed` to
  /// [Jsr250AuthorizationManager]. Expression rules use [expressionHandler]'s
  /// parser, and every manager receives the configured [roleHierarchy] and
  /// [permissionEvaluator].
  ///
  /// ### Parameters
  /// - [attribute]: the discovered security attribute.
  ///
  /// ### Returns
  /// The matching manager, or `null` for attributes this interceptor ignores.
  /// Post-phase attributes such as `PostAuthorize`, `PostFilter` and
  /// `AuthorizeReturnObject` are deliberately not mapped here; the after
  /// interceptor enforces them.
  /// {@endtemplate}
  AuthorizationManager<MethodAuthorizationContext>? _managerFor(Object attribute) {
    if (attribute is PreAuthorize) {
      return MethodSecurityExpressionAuthorizationManager(
        attribute.value,
        expressionHandler,
        roleHierarchy: roleHierarchy,
        permissionEvaluator: permissionEvaluator,
      );
    }
    if (attribute is Secured) {
      return SecuredAuthorizationManager(
        attribute.value,
        roleHierarchy: roleHierarchy,
      );
    }
    if (attribute is RolesAllowed) {
      return Jsr250AuthorizationManager(
        attribute.value,
        roleHierarchy: roleHierarchy,
      );
    }
    return null;
  }
}

/// {@template authorization_manager_after_method_interceptor}
/// A Jetleaf `AfterReturningInterceptor` that enforces post-authorization.
///
/// After the method returns successfully, the interceptor reads security
/// attributes from [metadataSource] and evaluates every `PostAuthorize`,
/// `PostFilter` and `AuthorizeReturnObject` rule against a
/// [MethodAuthorizationContext] that includes the return value. A denial throws
/// [AccessDeniedException].
///
/// ### Contract and invariants
/// - [canIntercept] returns `true` only when a `PostAuthorize`, `PostFilter` or
///   `AuthorizeReturnObject` attribute exists.
/// - `returnObject.*` paths resolve against the method's result.
/// - `PostFilter` removes rejected elements from mutable results and replaces
///   immutable ones through [MethodInvocation.hijack] when the filtered value is
///   assignable to the declared return type.
/// - The authentication is resolved lazily from [SecurityContextHolder].
///
/// ### Example
/// ```dart
/// const interceptor = AuthorizationManagerAfterMethodInterceptor();
/// ```
/// {@endtemplate}
final class AuthorizationManagerAfterMethodInterceptor
    implements AfterReturningInterceptor {
  /// Source of security attributes.
  final MethodSecurityMetadataSource metadataSource;

  /// Optional role hierarchy for expression evaluation.
  final RoleHierarchy? roleHierarchy;

  /// Strategy used to evaluate and filter expressions.
  final MethodSecurityExpressionHandler expressionHandler;

  /// Strategy behind `hasPermission(...)`.
  final PermissionEvaluator permissionEvaluator;

  /// Strategy that binds invocation arguments.
  final MethodSecurityArgumentResolver argumentResolver;

  /// {@macro authorization_manager_after_method_interceptor}
  ///
  /// Creates a post-authorization interceptor.
  ///
  /// ### Parameters
  /// - [metadataSource]: discovers security attributes; defaults to
  ///   [PrePostAnnotationSecurityMetadataSource].
  /// - [roleHierarchy]: optional rules for expanding implied authorities.
  /// - [expressionHandler]: expression evaluation strategy; defaults to
  ///   [MethodSecurityExpressionHandler.DEFAULT_HANDLER].
  /// - [permissionEvaluator]: permission strategy; defaults to
  ///   [DenyAllPermissionEvaluator].
  /// - [argumentResolver]: argument binding; defaults to
  ///   [DefaultMethodSecurityArgumentResolver].
  const AuthorizationManagerAfterMethodInterceptor({
    this.metadataSource = const PrePostAnnotationSecurityMetadataSource(),
    this.roleHierarchy,
    this.expressionHandler = MethodSecurityExpressionHandler.DEFAULT_HANDLER,
    this.permissionEvaluator = const DenyAllPermissionEvaluator(),
    this.argumentResolver = const DefaultMethodSecurityArgumentResolver(),
  });

  /// {@template authorization_manager_after_method_interceptor_equalized_properties}
  /// Returns the properties that define this interceptor's equality.
  ///
  /// ### Returns
  /// The collaborators used by `EqualsAndHashCode`.
  /// {@endtemplate}
  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    metadataSource,
    roleHierarchy,
    expressionHandler,
    permissionEvaluator,
    argumentResolver,
  ];

  /// {@template authorization_manager_after_method_interceptor_can_intercept}
  /// Reports whether the method carries a supported post-authorization
  /// attribute.
  ///
  /// ### Parameters
  /// - [method]: the method whose attributes are inspected.
  ///
  /// ### Returns
  /// `true` when [metadataSource] exposes a `PostAuthorize`, `PostFilter` or
  /// `AuthorizeReturnObject` attribute.
  /// {@endtemplate}
  @override
  bool canIntercept(Method method) =>
      metadataSource.obtainAttributes(method).any(_isAfterAttribute);

  /// {@template authorization_manager_after_method_interceptor_after_returning}
  /// Checks every post-authorization attribute against the returned value.
  ///
  /// The context carries the invocation, bound arguments, and [returnValue].
  /// Each attribute is checked in order; the first denial throws an
  /// [AccessDeniedException] instead of returning the value to the caller.
  ///
  /// ### Parameters
  /// - [invocation]: the invocation that produced [returnValue].
  /// - [returnValue]: the value returned by the method.
  /// - [returnClass]: the reflective type of the return value; not used for
  ///   authorization decisions.
  ///
  /// ### Returns
  /// A [Future] that completes when all post-authorization checks pass.
  ///
  /// ### Throws
  /// [AccessDeniedException] when a check denies access.
  /// {@endtemplate}
  @override
  Future<void> afterReturning<T>(
    MethodInvocation<T> invocation,
    Object? returnValue,
    Class? returnClass,
  ) async {
    final context = MethodAuthorizationContext(
      invocation: invocation,
      arguments: argumentResolver.resolveArguments(invocation),
      returnObject: returnValue,
    );

    for (final attribute in metadataSource.obtainAttributes(invocation.getMethod())) {
      if (attribute is PostAuthorize) {
        final manager = MethodSecurityExpressionAuthorizationManager(
          attribute.value,
          expressionHandler,
          roleHierarchy: roleHierarchy,
          permissionEvaluator: permissionEvaluator,
        );
        if (!manager.check(() => SecurityContextHolder.obtainContext().authentication, context).isGranted()) {
          throw AccessDeniedException('Access denied by $attribute');
        }
        continue;
      }
      if (attribute is AuthorizeReturnObject) {
        if (!_evaluate(attribute.value, context, returnObject: returnValue)) {
          throw AccessDeniedException('Access denied by $attribute');
        }
        continue;
      }
      if (attribute is PostFilter) {
        await _applyPostFilter(attribute, invocation, context);
      }
    }
  }

  /// Filters the return value of a `@PostFilter`.
  ///
  /// Mutable `List`, `Set` and `Map` results are filtered in place so their
  /// reified element type survives. Other collections are handed to
  /// [MethodInvocation.hijack] only when the filtered value is assignable to the
  /// declared return type; otherwise the interceptor reports the limitation
  /// instead of leaking a cast error.
  Future<void> _applyPostFilter<T>(
    PostFilter annotation,
    MethodInvocation<T> invocation,
    MethodAuthorizationContext context,
  ) async {
    final returnValue = context.returnObject;
    if (returnValue == null) return;

    final base = MethodSecurityExpressionContext(
      authentication: SecurityContextHolder.obtainContext().authentication,
      arguments: context.obtainExpressionArguments(),
      returnObject: returnValue,
      roleHierarchy: roleHierarchy,
      permissionEvaluator: permissionEvaluator,
      target: context.obtainTarget(),
    );
    bool keep(Object? element) =>
        expressionHandler.evaluate(annotation.value, base.withFilterObject(element));

    if (returnValue is List) {
      if (_mutate(() => returnValue.removeWhere((element) => !keep(element)))) return;
    } else if (returnValue is Set) {
      if (_mutate(() => returnValue.removeWhere((element) => !keep(element)))) return;
    } else if (returnValue is Map) {
      if (_mutate(() => returnValue.removeWhere((key, value) => !keep(value)))) return;
    }

    if (returnValue is Iterable) {
      final filtered = returnValue.where(keep).toList(growable: false);
      if (filtered is T) {
        await invocation.hijack(filtered as T);
        return;
      }
      throw IllegalArgumentException(
        '@PostFilter cannot replace ${returnValue.runtimeType} with '
        '${filtered.runtimeType} for a method declared to return $T',
      );
    }

    if (returnValue is Map) {
      final filtered = <Object?, Object?>{};
      returnValue.forEach((key, value) {
        if (keep(value)) filtered[key] = value;
      });
      if (filtered is T) {
        await invocation.hijack(filtered as T);
        return;
      }
      throw IllegalArgumentException(
        '@PostFilter cannot replace ${returnValue.runtimeType} with '
        '${filtered.runtimeType} for a method declared to return $T',
      );
    }

    throw IllegalArgumentException(
      '@PostFilter requires an Iterable or Map return value but got '
      '${returnValue.runtimeType}',
    );
  }

  /// Runs [mutation], returning `false` when the collection is unmodifiable.
  bool _mutate(void Function() mutation) {
    try {
      mutation();
      return true;
    } on UnsupportedError {
      return false;
    }
  }

  /// Evaluates [expression] against the method context.
  bool _evaluate(
    String expression,
    MethodAuthorizationContext context, {
    Object? returnObject,
  }) {
    final base = MethodSecurityExpressionContext(
      authentication: SecurityContextHolder.obtainContext().authentication,
      arguments: context.obtainExpressionArguments(),
      returnObject: returnObject,
      roleHierarchy: roleHierarchy,
      permissionEvaluator: permissionEvaluator,
      target: context.obtainTarget(),
    );
    return expressionHandler.evaluate(expression, base);
  }
}

/// Whether [attribute] is enforced before the method is invoked.
///
/// This is the single classification behind
/// [AuthorizationManagerBeforeMethodInterceptor.canIntercept], so the
/// documented set and the checked set cannot drift apart. `@PreFilter` is
/// included even though it has no [AuthorizationManager] mapping: the
/// interceptor handles it itself.
bool _isBeforeAttribute(Object attribute) =>
    attribute is PreAuthorize ||
    attribute is Secured ||
    attribute is RolesAllowed ||
    attribute is PreFilter;

/// Whether [attribute] is enforced after the method returns.
///
/// This is the single classification behind
/// [AuthorizationManagerAfterMethodInterceptor.canIntercept]. It is disjoint
/// from [_isBeforeAttribute], so every supported annotation is owned by exactly
/// one interceptor and none is silently ignored by both.
bool _isAfterAttribute(Object attribute) =>
    attribute is PostAuthorize ||
    attribute is PostFilter ||
    attribute is AuthorizeReturnObject;
