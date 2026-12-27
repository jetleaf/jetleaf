import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/lang.dart' show Class;
import 'package:jetleaf_core/pod.dart' show ConfigurableListablePodFactory;

import 'package:jetleaf_security/authentication.dart' show AuthenticationManager;
import 'package:jetleaf_security/authorization.dart' show RoleHierarchy;
import 'package:jetleaf_security/config.dart' show SecurityPodOverridePostProcessor, PodOverride;
import 'package:jetleaf_security/core.dart' show AuthenticationTrustResolver;

import '../authorization/entry_point/access_denied_handler.dart';
import '../authorization/entry_point/authentication_entry_point.dart';
import '../core/null_security_context_repository.dart';
import '../core/security_context_repository.dart';
import '../filter/chain/filter_chain_proxy.dart';
import '../filter/chain/security_filter_chain.dart';
import '../filter/request/request_cache.dart';
import '../filter/request/security_exception_resolver.dart';
import './core/http_security.dart';

/// {@template web_security_auto_configuration}
/// Registers the web security Pods: context storage, the default filter chain,
/// its proxy, the entry point, the denial handler and the exception resolver.
///
/// Every default is guarded by `@ConditionalOnMissingPod`, so an application
/// Pod of the same type replaces the default without modifying the framework.
/// Generic security defaults such as the trust resolver, the password encoder,
/// the role hierarchy, the event publisher and the ACL Pods live in
/// `SecurityAutoConfiguration` in `jetleaf_security`.
///
/// As with all Jetleaf pods, the application must run `jl build` for these
/// factory methods to be present in the AOT pod registry.
///
/// ### Contract and invariants
/// - Defaults are installed only when no pod of the target type already exists.
/// - The default chain is a usable baseline: it permits every request when no
///   `AuthenticationManager` is available, and requires authentication when one
///   is. Applications normally provide their own chain Pod.
/// - Entry point, denial handler and context repository Pods are published to
///   the default chain as shared objects, so overriding the Pod changes the
///   chain without editing it.
/// - The proxy wraps a single chain and is registered as a web filter.
///
/// ### Notes
/// The generated AOT registry writes every factory method eagerly, so
/// `@ConditionalOnMissingPod` on a factory method is not always enough to keep
/// a default out when the application defines its own Pod. A
/// [SecurityPodOverridePostProcessor] removes the default definitions for the
/// overridable web security contracts before instantiation. Rebuild with
/// `jl build` after adding Pods so the registry and the condition stay in sync.
///
/// ### See also
/// - `SecurityAutoConfiguration` in `jetleaf_security`
/// - [HttpSecurity]
/// - [SecurityPodOverridePostProcessor]
/// {@endtemplate}
@AutoConfiguration()
final class WebSecurityAutoConfiguration {
  /// Pod name for this auto-configuration.
  static const String NAME = 'jetleaf.webSecurity.webSecurityAutoConfiguration';

  /// Pod name for the default security context repository.
  static const String CONTEXT_REPOSITORY = 'jetleaf.webSecurity.securityContextRepository';

  /// Pod name for the default security filter chain.
  static const String FILTER_CHAIN = 'jetleaf.webSecurity.securityFilterChain';

  /// Pod name for the default filter chain proxy.
  static const String FILTER_CHAIN_PROXY = 'jetleaf.webSecurity.filterChainProxy';

  /// Pod name for the resolver that maps handler-level security exceptions to
  /// HTTP 401 and 403 responses.
  static const String EXCEPTION_RESOLVER = 'jetleaf.webSecurity.exceptionResolver';

  /// Pod name for the writer used when an unauthenticated request is denied.
  static const String ENTRY_POINT = 'jetleaf.webSecurity.authenticationEntryPoint';

  /// Pod name for the writer used when an authenticated principal lacks the
  /// required authority.
  static const String ACCESS_DENIED_HANDLER = 'jetleaf.webSecurity.accessDeniedHandler';

  /// Pod name for the post-processor that removes overridden web defaults.
  static const String POD_OVERRIDE_PROCESSOR = 'jetleaf.webSecurity.podOverridePostProcessor';

  /// {@macro web_security_auto_configuration}
  const WebSecurityAutoConfiguration();

  /// Creates the default [SecurityContextRepository].
  ///
  /// ### Returns
  /// A [NullSecurityContextRepository], keeping context state request-scoped.
  @Pod(value: CONTEXT_REPOSITORY)
  @ConditionalOnMissingPod(values: [SecurityContextRepository])
  SecurityContextRepository securityContextRepository() => const NullSecurityContextRepository();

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

  /// Creates the [FilterChainProxy] for the given chains.
  ///
  /// ### Parameters
  /// - [podFactory]: The factory used to collect every [SecurityFilterChain].
  ///
  /// ### Returns
  /// A proxy dispatching to the registered chains.
  @Pod(value: FILTER_CHAIN_PROXY)
  @ConditionalOnMissingPod(values: [FilterChainProxy])
  Future<FilterChainProxy> filterChainProxy(ConfigurableListablePodFactory podFactory) async {
    final chains = await podFactory.getPodsOf(
      Class<SecurityFilterChain>(),
      allowEagerInit: true,
    );

    return FilterChainProxy(chains.values.toList());
  }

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

  /// Removes web security defaults that an application Pod already overrides.
  ///
  /// The generated AOT registry registers every factory method eagerly, so
  /// `@ConditionalOnMissingPod` alone can leave both the default and the
  /// application definition present. The processor compares definition types
  /// and drops only the framework default.
  @Pod(value: POD_OVERRIDE_PROCESSOR)
  SecurityPodOverridePostProcessor webSecurityPodOverridePostProcessor() => SecurityPodOverridePostProcessor([
    PodOverride(defaultPodName: FILTER_CHAIN, type: Class<SecurityFilterChain>()),
    PodOverride(defaultPodName: FILTER_CHAIN_PROXY, type: Class<FilterChainProxy>()),
    PodOverride(defaultPodName: ENTRY_POINT, type: Class<AuthenticationEntryPoint>()),
    PodOverride(defaultPodName: ACCESS_DENIED_HANDLER, type: Class<AccessDeniedHandler>()),
    PodOverride(defaultPodName: CONTEXT_REPOSITORY, type: Class<SecurityContextRepository>()),
    PodOverride(defaultPodName: EXCEPTION_RESOLVER, type: Class<SecurityExceptionResolver>()),
  ]);
}
