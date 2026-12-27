import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/intercept.dart';

import '../../authorization/expression/expression_parser.dart';
import '../../authorization/method/enablement_aware_method_security_metadata_source.dart';
import '../../authorization/method/method_security_interceptors.dart';
import '../../authorization/method/method_security_metadata_source.dart';
import '../../authorization/managers/role_hierarchy.dart';
import './method_security_enablement_post_processor.dart';

/// {@template method_security_auto_configuration}
/// Registers the method interceptors that enforce `@PreAuthorize`,
/// `@PostAuthorize`, `@Secured` and `@RolesAllowed` on generated proxies.
///
/// Target classes must be non-final, carry a proxy stereotype and be built with
/// `jl build`; otherwise interception silently does not happen (see ledger
/// 019). Every Pod is guarded by `@ConditionalOnMissingPod`, so applications
/// can replace the metadata source or either interceptor.
///
/// ### Contract and invariants
/// - The metadata source supplies authorization rules for annotated methods.
/// - The before interceptor checks access prior to method invocation.
/// - The after interceptor checks access on the returned value.
/// - The expression handler, permission evaluator and argument resolver are
///   separate overridable Pods, so an application can replace one strategy
///   without replacing the interceptors.
/// - Every Pod is an optional override of a framework default.
///
/// ### See also
/// - `SecurityAutoConfiguration`
/// - [MethodSecurityMetadataSource]
/// {@endtemplate}
@AutoConfiguration()
final class MethodSecurityAutoConfiguration {
  /// Pod name for this auto-configuration.
  static const String NAME = 'jetleaf.security.methodSecurityAutoConfiguration';

  /// Pod name for the enablement post-processor.
  static const String ENABLEMENT_PROCESSOR = 'jetleaf.security.methodSecurityEnablementPostProcessor';

  /// Pod name for the method security metadata source.
  static const String METADATA_SOURCE = 'jetleaf.security.methodSecurityMetadataSource';

  /// Pod name for the before-invocation interceptor.
  static const String BEFORE_INTERCEPTOR = 'jetleaf.security.authorizationManagerBeforeMethodInterceptor';

  /// Pod name for the after-returning interceptor.
  static const String AFTER_INTERCEPTOR = 'jetleaf.security.authorizationManagerAfterMethodInterceptor';

  /// Pod name for the expression evaluation strategy.
  static const String EXPRESSION_HANDLER = 'jetleaf.security.methodSecurityExpressionHandler';

  /// Pod name for the permission evaluation strategy.
  static const String PERMISSION_EVALUATOR = 'jetleaf.security.methodSecurityPermissionEvaluator';

  /// Pod name for the argument binding strategy.
  static const String ARGUMENT_RESOLVER = 'jetleaf.security.methodSecurityArgumentResolver';

  /// {@macro method_security_auto_configuration}
  const MethodSecurityAutoConfiguration();

  /// Registers the processor that prunes disabled method-security Pods.
  @Pod(value: ENABLEMENT_PROCESSOR)
  @ConditionalOnMissingPod(values: [MethodSecurityEnablementPodFactoryPostProcessor])
  MethodSecurityEnablementPodFactoryPostProcessor methodSecurityEnablementPostProcessor() => MethodSecurityEnablementPodFactoryPostProcessor();

  /// Creates the default [MethodSecurityMetadataSource].
  ///
  /// ### Returns
  /// A metadata source that honours the `@EnableMethodSecurity` switches.
  @Pod(value: METADATA_SOURCE)
  @ConditionalOnMissingPod(values: [MethodSecurityMetadataSource])
  MethodSecurityMetadataSource methodSecurityMetadataSource() => EnablementAwareMethodSecurityMetadataSource();

  /// Creates the default [MethodSecurityExpressionHandler].
  ///
  /// The handler parses and evaluates the expressions inside `@PreAuthorize`,
  /// `@PostAuthorize`, `@PreFilter`, `@PostFilter` and
  /// `@AuthorizeReturnObject`. Applications replace it with their own Pod when
  /// they need a different parser or evaluation strategy.
  ///
  /// ### Returns
  /// [MethodSecurityExpressionHandler.DEFAULT_HANDLER] unless an application
  /// Pod of that type already exists.
  @Pod(value: EXPRESSION_HANDLER)
  @ConditionalOnMissingPod(values: [MethodSecurityExpressionHandler])
  MethodSecurityExpressionHandler methodSecurityExpressionHandler() =>
      MethodSecurityExpressionHandler.DEFAULT_HANDLER;

  /// Creates the default [PermissionEvaluator].
  ///
  /// The evaluator backs `hasPermission(...)` in method-security expressions.
  /// The default denies every permission request, so an application that uses
  /// that function supplies its own evaluator Pod.
  ///
  /// ### Returns
  /// A [DenyAllPermissionEvaluator] unless an application Pod of that type
  /// already exists.
  @Pod(value: PERMISSION_EVALUATOR)
  @ConditionalOnMissingPod(values: [PermissionEvaluator])
  PermissionEvaluator methodSecurityPermissionEvaluator() =>
      const DenyAllPermissionEvaluator();

  /// Creates the default [MethodSecurityArgumentResolver].
  ///
  /// The resolver binds invocation arguments to expression names and honours
  /// `@SecurityParameter`, `@AuthenticationPrincipal` and
  /// `@CurrentSecurityContext` parameter
  /// annotations. Applications replace it to bind extra values or read custom
  /// parameter annotations.
  ///
  /// ### Returns
  /// A [DefaultMethodSecurityArgumentResolver] unless an application Pod of
  /// that type already exists.
  @Pod(value: ARGUMENT_RESOLVER)
  @ConditionalOnMissingPod(values: [MethodSecurityArgumentResolver])
  MethodSecurityArgumentResolver methodSecurityArgumentResolver() =>
      const DefaultMethodSecurityArgumentResolver();

  /// Creates the before-invocation security interceptor.
  ///
  /// ### Parameters
  /// - [metadataSource]: Source of method-level authorization rules.
  /// - [roleHierarchy]: Rules for expanding implied authorities.
  /// - [expressionHandler]: Expression strategy; the framework default when
  ///   omitted.
  /// - [permissionEvaluator]: Strategy behind `hasPermission(...)`; the
  ///   deny-all default when omitted.
  /// - [argumentResolver]: Argument binding strategy; the default resolver
  ///   when omitted.
  ///
  /// ### Returns
  /// An [AuthorizationManagerBeforeMethodInterceptor] bound to
  /// [metadataSource].
  @Pod(value: BEFORE_INTERCEPTOR)
  @ConditionalOnMissingPod(values: [AuthorizationManagerBeforeMethodInterceptor])
  MethodBeforeInterceptor methodSecurityBeforeInterceptor(
    MethodSecurityMetadataSource metadataSource,
    RoleHierarchy roleHierarchy, {
    MethodSecurityExpressionHandler? expressionHandler,
    PermissionEvaluator? permissionEvaluator,
    MethodSecurityArgumentResolver? argumentResolver,
  }) => AuthorizationManagerBeforeMethodInterceptor(
    metadataSource: metadataSource,
    roleHierarchy: roleHierarchy,
    expressionHandler: expressionHandler ?? MethodSecurityExpressionHandler.DEFAULT_HANDLER,
    permissionEvaluator: permissionEvaluator ?? const DenyAllPermissionEvaluator(),
    argumentResolver: argumentResolver ?? const DefaultMethodSecurityArgumentResolver(),
  );

  /// Creates the after-returning security interceptor.
  ///
  /// ### Parameters
  /// - [metadataSource]: Source of method-level authorization rules.
  /// - [roleHierarchy]: Rules for expanding implied authorities.
  /// - [expressionHandler]: Expression strategy; the framework default when
  ///   omitted.
  /// - [permissionEvaluator]: Strategy behind `hasPermission(...)`; the
  ///   deny-all default when omitted.
  /// - [argumentResolver]: Argument binding strategy; the default resolver
  ///   when omitted.
  ///
  /// ### Returns
  /// An [AuthorizationManagerAfterMethodInterceptor] bound to
  /// [metadataSource].
  @Pod(value: AFTER_INTERCEPTOR)
  @ConditionalOnMissingPod(values: [AuthorizationManagerAfterMethodInterceptor])
  AfterReturningInterceptor methodSecurityAfterInterceptor(
    MethodSecurityMetadataSource metadataSource,
    RoleHierarchy roleHierarchy, {
    MethodSecurityExpressionHandler? expressionHandler,
    PermissionEvaluator? permissionEvaluator,
    MethodSecurityArgumentResolver? argumentResolver,
  }) => AuthorizationManagerAfterMethodInterceptor(
    metadataSource: metadataSource,
    roleHierarchy: roleHierarchy,
    expressionHandler: expressionHandler ?? MethodSecurityExpressionHandler.DEFAULT_HANDLER,
    permissionEvaluator: permissionEvaluator ?? const DenyAllPermissionEvaluator(),
    argumentResolver: argumentResolver ?? const DefaultMethodSecurityArgumentResolver(),
  );
}