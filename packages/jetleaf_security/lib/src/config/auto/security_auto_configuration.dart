import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/lang.dart' show Class;

import '../../authentication/core/authentication_event_publisher.dart';
import '../../authorization/acl/acl_audit.dart';
import '../../authorization/acl/acl_cache.dart';
import '../../authorization/acl/acl_repository.dart';
import '../../authorization/acl/acl_service.dart';
import '../../authorization/expression/expression_parser.dart' show PermissionEvaluator;
import '../../authorization/managers/role_hierarchy.dart';
import '../../core/identity/authentication_trust_resolver.dart';
import '../../crypto/core/password_encoder.dart';
import '../../crypto/core/password_encoder_factories.dart';
import '../../crypto/encoder/delegating_password_encoder.dart';
import './method_security_auto_configuration.dart';
import './security_pod_override_post_processor.dart';

/// {@template security_auto_configuration}
/// Registers the generic, web-agnostic security Pods.
///
/// Every default is guarded by `@ConditionalOnMissingPod`, so an application
/// Pod of the same type replaces the default without modifying the framework.
/// The Pods cover trust resolution, password encoding, role hierarchy,
/// authentication outcome publishing and domain-object ACL storage. Web
/// security defaults such as the filter chain, its proxy, the context
/// repository and the entry point live in `WebSecurityAutoConfiguration` in
/// the web security package.
///
/// As with all Jetleaf pods, the application must run `jl build` for these
/// factory methods to be present in the AOT pod registry.
///
/// ### Contract and invariants
/// - Defaults are installed only when no pod of the target type already exists.
/// - The trust resolver classifies anonymous and remember-me tokens for every
///   authorization rule that needs it.
/// - The role hierarchy is shared by request and method authorization.
///
/// ### Notes
/// The generated AOT registry writes every factory method eagerly, so
/// `@ConditionalOnMissingPod` on a factory method is not always enough to keep
/// a default out when the application defines its own Pod. A
/// [SecurityPodOverridePostProcessor] removes the default definitions for the
/// overridable security contracts before instantiation. Rebuild with `jl build`
/// after adding Pods so the registry and the condition stay in sync.
///
/// ### See also
/// - `MethodSecurityAutoConfiguration`
/// - `WebSecurityAutoConfiguration` in the web security package
/// - [SecurityPodOverridePostProcessor]
/// {@endtemplate}
@AutoConfiguration()
final class SecurityAutoConfiguration {
  /// Pod name for this auto-configuration.
  static const String NAME = 'jetleaf.security.securityAutoConfiguration';

  /// Pod name for the default authentication trust resolver.
  static const String TRUST_RESOLVER = 'jetleaf.security.authenticationTrustResolver';

  /// Pod name for the default password encoder.
  static const String PASSWORD_ENCODER = 'jetleaf.security.passwordEncoder';

  /// Pod name for the default role hierarchy used by request and method
  /// authorization.
  static const String ROLE_HIERARCHY = 'jetleaf.security.roleHierarchy';

  /// Pod name for the publisher that forwards authentication outcomes to the
  /// application event bus.
  static const String EVENT_PUBLISHER = 'jetleaf.security.authenticationEventPublisher';

  /// Pod name for the default ACL repository.
  static const String ACL_REPOSITORY = 'jetleaf.security.aclRepository';

  /// Pod name for the default ACL service.
  static const String ACL_SERVICE = 'jetleaf.security.aclService';

  /// Pod name for the default ACL cache.
  static const String ACL_CACHE = 'jetleaf.security.aclCache';

  /// Pod name for the default ACL auditor.
  static const String ACL_AUDITOR = 'jetleaf.security.aclAuditor';

  /// Pod name for the post-processor that removes overridden defaults.
  static const String POD_OVERRIDE_PROCESSOR = 'jetleaf.security.podOverridePostProcessor';

  /// {@macro security_auto_configuration}
  const SecurityAutoConfiguration();

  /// Creates the default [AuthenticationTrustResolver].
  ///
  /// ### Returns
  /// An [AuthenticationTrustResolverImpl] used to classify anonymous and
  /// remember-me tokens.
  @Pod(value: TRUST_RESOLVER)
  @ConditionalOnMissingPod(values: [AuthenticationTrustResolver])
  AuthenticationTrustResolver authenticationTrustResolver() => const AuthenticationTrustResolverImpl();

  /// Creates the default [DelegatingPasswordEncoder].
  ///
  /// ### Returns
  /// An encoder supporting the algorithm identifiers registered in
  /// [PasswordEncoderFactories].
  @Pod(value: PASSWORD_ENCODER)
  @ConditionalOnMissingPod(values: [PasswordEncoder])
  DelegatingPasswordEncoder passwordEncoder() => PasswordEncoderFactories.createDelegatingPasswordEncoder();

  /// Creates an empty default [RoleHierarchy] so request and method security
  /// always have a hierarchy to consult.
  @Pod(value: ROLE_HIERARCHY)
  @ConditionalOnMissingPod(values: [RoleHierarchy])
  RoleHierarchy roleHierarchy() => RoleHierarchy();

  /// Publishes authentication outcomes onto the application event bus.
  @Pod(value: EVENT_PUBLISHER)
  @ConditionalOnMissingPod(values: [AuthenticationEventPublisher])
  AuthenticationEventPublisher authenticationEventPublisher() => BusAuthenticationEventPublisher();

  /// Creates the default ACL repository.
  ///
  /// ### Returns
  /// An [InMemoryAclRepository], so ACL storage is usable out of the box until
  /// an application installs a persistent repository.
  @Pod(value: ACL_REPOSITORY)
  @ConditionalOnMissingPod(values: [AclRepository])
  AclRepository aclRepository() => InMemoryAclRepository();

  /// Creates the default ACL service.
  ///
  /// ### Parameters
  /// - [repository]: storage for ACLs; the default in-memory repository when
  ///   omitted.
  ///
  /// ### Returns
  /// An [InMemoryAclService] over [repository].
  @Pod(value: ACL_SERVICE)
  @ConditionalOnMissingPod(values: [AclService])
  AclService aclService({AclRepository? repository}) => InMemoryAclService(repository);

  /// Creates the default ACL cache.
  ///
  /// ### Returns
  /// A [NoOpAclCache], so ACL checks observe the repository exactly until an
  /// application installs a real cache.
  @Pod(value: ACL_CACHE)
  @ConditionalOnMissingPod(values: [AclCache])
  AclCache aclCache() => const NoOpAclCache();

  /// Creates the default ACL auditor.
  ///
  /// ### Returns
  /// A [NoOpAclAuditor], so auditing is opt-in.
  @Pod(value: ACL_AUDITOR)
  @ConditionalOnMissingPod(values: [AclAuditor])
  AclAuditor aclAuditor() => const NoOpAclAuditor();

  /// Removes framework defaults that an application Pod already overrides.
  ///
  /// The generated AOT registry registers every factory method eagerly, so
  /// `@ConditionalOnMissingPod` alone can leave both the default and the
  /// application definition present. The processor compares definition types
  /// and drops only the framework default.
  @Pod(value: POD_OVERRIDE_PROCESSOR)
  @ConditionalOnMissingPod(values: [SecurityPodOverridePostProcessor])
  SecurityPodOverridePostProcessor securityPodOverridePostProcessor() => SecurityPodOverridePostProcessor([
    PodOverride(defaultPodName: TRUST_RESOLVER, type: Class<AuthenticationTrustResolver>()),
    PodOverride(defaultPodName: PASSWORD_ENCODER, type: Class<PasswordEncoder>()),
    PodOverride(defaultPodName: EVENT_PUBLISHER, type: Class<AuthenticationEventPublisher>()),
    PodOverride(defaultPodName: ACL_REPOSITORY, type: Class<AclRepository>()),
    PodOverride(defaultPodName: ACL_SERVICE, type: Class<AclService>()),
    PodOverride(defaultPodName: ACL_CACHE, type: Class<AclCache>()),
    PodOverride(defaultPodName: ACL_AUDITOR, type: Class<AclAuditor>()),
    PodOverride(defaultPodName: MethodSecurityAutoConfiguration.PERMISSION_EVALUATOR, type: Class<PermissionEvaluator>()),
  ]);
}
