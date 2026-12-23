import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/lang.dart' show Class;
import 'package:jetleaf_core/pod.dart' show ConfigurableListablePodFactory;

import '../../authentication/core/authentication_event_publisher.dart';
import '../../authentication/core/authentication_manager.dart';
import '../../authorization/entry_point/access_denied_handler.dart';
import '../../authorization/acl/acl_audit.dart';
import '../../authorization/acl/acl_cache.dart';
import '../../authorization/acl/acl_repository.dart';
import '../../authorization/acl/acl_service.dart';
import '../../authorization/entry_point/authentication_entry_point.dart';
import '../../authorization/expression/expression_parser.dart' show PermissionEvaluator;
import '../../authorization/managers/role_hierarchy.dart';
import '../../core/identity/authentication_trust_resolver.dart';
import '../../core/session/null_security_context_repository.dart';
import '../../core/session/security_context_repository.dart';
import '../../crypto/encoder/delegating_password_encoder.dart';
import '../../crypto/core/password_encoder.dart';
import '../../crypto/core/password_encoder_factories.dart';
import '../../filter/chain/filter_chain_proxy.dart';
import '../../filter/request/request_cache.dart';
import '../../filter/request/security_exception_resolver.dart';
import '../../filter/chain/security_filter_chain.dart';
import '../core/http_security.dart';
import './method_security_auto_configuration.dart';
import './security_pod_override_post_processor.dart';

/// {@template security_auto_configuration}
/// Registers overridable default security Pods.
///
/// Every default is guarded by `@ConditionalOnMissingPod`, so an application
/// Pod of the same type replaces the default without modifying the framework.
/// The Pods cover trust resolution, context storage, password encoding and the
/// default web filter chain plus its proxy.
///
/// As with all Jetleaf pods, the application must run `jl build` for these
/// factory methods to be present in the AOT pod registry.
///
/// ### Contract and invariants
/// - Defaults are installed only when no pod of the target type already exists.
/// - The default chain is a usable baseline: it permits every request when no
///   `AuthenticationManager` is available, and requires authentication when one
///   is. Applications normally provide their own chain Pod.
/// - Entry point, denial handler, context repository and trust resolver Pods are
///   published to the default chain as shared objects, so overriding the Pod
///   changes the chain without editing it.
/// - The proxy wraps a single chain and is registered as a web filter.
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
/// - [HttpSecurity]
/// - [SecurityPodOverridePostProcessor]
/// {@endtemplate}
@AutoConfiguration()
final class SecurityAutoConfiguration {
  /// Pod name for this auto-configuration.
  static const String NAME = 'jetleaf.security.securityAutoConfiguration';

  /// Pod name for the default authentication trust resolver.
  static const String TRUST_RESOLVER = 'jetleaf.security.authenticationTrustResolver';

  /// Pod name for the default security context repository.
  static const String CONTEXT_REPOSITORY = 'jetleaf.security.securityContextRepository';

  /// Pod name for the default password encoder.
  static const String PASSWORD_ENCODER = 'jetleaf.security.passwordEncoder';

  /// Pod name for the default security filter chain.
  static const String FILTER_CHAIN = 'jetleaf.security.securityFilterChain';

  /// Pod name for the default filter chain proxy.
  static const String FILTER_CHAIN_PROXY = 'jetleaf.security.filterChainProxy';

  /// Pod name for the default role hierarchy used by request and method
  /// authorization.
  static const String ROLE_HIERARCHY = 'jetleaf.security.roleHierarchy';

  /// Pod name for the resolver that maps handler-level security exceptions to
  /// HTTP 401 and 403 responses.
  static const String EXCEPTION_RESOLVER = 'jetleaf.security.exceptionResolver';

  /// Pod name for the publisher that forwards authentication outcomes to the
  /// application event bus.
  static const String EVENT_PUBLISHER = 'jetleaf.security.authenticationEventPublisher';

  /// Pod name for the writer used when an unauthenticated request is denied.
  static const String ENTRY_POINT = 'jetleaf.security.authenticationEntryPoint';

  /// Pod name for the writer used when an authenticated principal lacks the
  /// required authority.
  static const String ACCESS_DENIED_HANDLER = 'jetleaf.security.accessDeniedHandler';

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

  /// Creates the default [SecurityContextRepository].
  ///
  /// ### Returns
  /// A [NullSecurityContextRepository], keeping context state request-scoped.
  @Pod(value: CONTEXT_REPOSITORY)
  @ConditionalOnMissingPod(values: [SecurityContextRepository])
  SecurityContextRepository securityContextRepository() => const NullSecurityContextRepository();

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

  /// Creates the default [SecurityFilterChain].
  ///
  /// The chain consumes the same Pods an application can override: the entry
  /// point, denial handler, context repository, trust resolver and, when one
  /// exists, an authentication manager. It installs form login and HTTP Basic;
  /// both stay inert for the parts that need a manager, so without one the
  /// chain permits every request, because no authentication mechanism could
  /// satisfy a stricter rule. With a manager it requires authentication and the
  /// login page plus Basic credentials can satisfy it.
  ///
  /// ### Parameters
  /// - [entryPoint]: Shared 401 renderer; the framework default when omitted.
  /// - [accessDeniedHandler]: Shared 403 renderer; the framework default when
  ///   omitted.
  /// - [contextRepository]: Shared context storage; the policy default when
  ///   omitted.
  /// - [trustResolver]: Shared anonymous/remember-me classifier.
  /// - [authenticationManager]: Enables the authentication filter and an
  ///   authenticated-by-default rule when present.
  /// - [roleHierarchy]: Shared hierarchy applied to authorization rules.
  ///
  /// ### Returns
  /// A chain built from a fresh [HttpSecurity].
  @Pod(value: FILTER_CHAIN)
  @ConditionalOnMissingPod(values: [SecurityFilterChain])
  SecurityFilterChain securityFilterChain({
    AuthenticationEntryPoint? entryPoint,
    AccessDeniedHandler? accessDeniedHandler,
    SecurityContextRepository? contextRepository,
    AuthenticationTrustResolver? trustResolver,
    AuthenticationManager? authenticationManager,
    RoleHierarchy? roleHierarchy,
  }) {
    final http = HttpSecurity()
      ..formLogin()
      ..httpBasic();
    http.setSharedObject<AuthenticationEntryPoint>(entryPoint ?? authenticationEntryPoint());
    if (accessDeniedHandler != null) http.setSharedObject(accessDeniedHandler);
    if (contextRepository != null) http.setSharedObject(contextRepository);
    if (trustResolver != null) http.setSharedObject(trustResolver);
    if (roleHierarchy != null) http.roleHierarchy(roleHierarchy);

    if (authenticationManager != null) {
      http
        ..authenticationManager(authenticationManager)
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated());
    } else {
      http.authorizeHttpRequests((auth) => auth.anyRequest().permitAll());
    }

    return http.build();
  }

  /// Creates the [FilterChainProxy] for the given [chain].
  ///
  /// ### Parameters
  /// - [chain]: The security filter chain the proxy should dispatch to.
  ///
  /// ### Returns
  /// A proxy wrapping that single chain.
  @Pod(value: FILTER_CHAIN_PROXY)
  @ConditionalOnMissingPod(values: [FilterChainProxy])
  Future<FilterChainProxy> filterChainProxy(ConfigurableListablePodFactory podFactory) async {
    final chains = await podFactory.getPodsOf(
      Class<SecurityFilterChain>(),
      allowEagerInit: true,
    );

    return FilterChainProxy(chains.values.toList());
  }

  /// Publishes authentication outcomes onto the application event bus.
  @Pod(value: EVENT_PUBLISHER)
  @ConditionalOnMissingPod(values: [AuthenticationEventPublisher])
  AuthenticationEventPublisher authenticationEventPublisher() => BusAuthenticationEventPublisher();

  /// Default entry point for unauthenticated requests.
  ///
  /// It selects the challenge from the request: browser requests that accept
  /// HTML are redirected to the login page, requests carrying a Basic header
  /// receive a Basic challenge, and everything else receives a Bearer
  /// challenge. Applications can override it with their own
  /// [AuthenticationEntryPoint] Pod.
  @Pod(value: ENTRY_POINT)
  @ConditionalOnMissingPod(values: [AuthenticationEntryPoint])
  AuthenticationEntryPoint authenticationEntryPoint() => DelegatingAuthenticationEntryPoint(
    defaultEntryPoint: const BearerAuthenticationEntryPoint(),
    entryPoints: {
      ((request) => request.getHeaders().getFirst('Accept')?.contains('text/html') ?? false):
          LoginUrlAuthenticationEntryPoint('/login', requestCache: const HttpSessionRequestCache()),
      ((request) {
        final header = request.getHeaders().getFirst('Authorization');
        if (header == null) return false;
        final separator = header.indexOf(RegExp(r'\s'));
        return separator > 0 && header.substring(0, separator).toLowerCase() == 'basic';
      }): const BasicAuthenticationEntryPoint(),
    },
  );

  /// Default handler for authorization denials.
  @Pod(value: ACCESS_DENIED_HANDLER)
  @ConditionalOnMissingPod(values: [AccessDeniedHandler])
  AccessDeniedHandler accessDeniedHandler() => const JsonAccessDeniedHandler();

  /// Maps handler-level security failures to 401 or 403 responses using the
  /// same handlers configured for the filter chain.
  @Pod(value: EXCEPTION_RESOLVER)
  @ConditionalOnMissingPod(values: [SecurityExceptionResolver])
  SecurityExceptionResolver securityExceptionResolver(AuthenticationEntryPoint entryPoint, AccessDeniedHandler deniedHandler) => SecurityExceptionResolver(
    entryPoint: entryPoint,
    accessDeniedHandler: deniedHandler,
  );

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
    PodOverride(defaultPodName: FILTER_CHAIN_PROXY, type: Class<FilterChainProxy>()),
    PodOverride(defaultPodName: ENTRY_POINT, type: Class<AuthenticationEntryPoint>()),
    PodOverride(defaultPodName: ACCESS_DENIED_HANDLER, type: Class<AccessDeniedHandler>()),
    PodOverride(defaultPodName: CONTEXT_REPOSITORY, type: Class<SecurityContextRepository>()),
    PodOverride(defaultPodName: TRUST_RESOLVER, type: Class<AuthenticationTrustResolver>()),
    PodOverride(defaultPodName: PASSWORD_ENCODER, type: Class<PasswordEncoder>()),
    PodOverride(defaultPodName: EVENT_PUBLISHER, type: Class<AuthenticationEventPublisher>()),
    PodOverride(defaultPodName: EXCEPTION_RESOLVER, type: Class<SecurityExceptionResolver>()),
    PodOverride(defaultPodName: ACL_REPOSITORY, type: Class<AclRepository>()),
    PodOverride(defaultPodName: ACL_SERVICE, type: Class<AclService>()),
    PodOverride(defaultPodName: ACL_CACHE, type: Class<AclCache>()),
    PodOverride(defaultPodName: ACL_AUDITOR, type: Class<AclAuditor>()),
    PodOverride(defaultPodName: MethodSecurityAutoConfiguration.PERMISSION_EVALUATOR, type: Class<PermissionEvaluator>()),
  ]);
}