import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_web/jetleaf_web.dart' hide CorsConfiguration, CorsFilter, CsrfFilter, CsrfToken, CsrfTokenRepository;

import '../../authentication/core/authentication_manager.dart';
import '../../authentication/session/session_authentication_strategy.dart';
import '../../authentication/session/session_fixation_protection_strategy.dart';
import '../../authentication/session/session_registry.dart';
import '../../authorization/entry_point/access_denied_handler.dart';
import '../../authorization/managers/authority_authorization_manager.dart';
import '../../authorization/expression/expression_authorization_manager.dart';
import '../../authorization/managers/authorization_decision.dart';
import '../../authorization/managers/authorization_manager.dart';
import '../../authorization/managers/authorization_managers.dart';
import '../../authorization/managers/request_matcher_delegating_authorization_manager.dart';
import '../../core/identity/authentication.dart';
import '../../core/identity/authentication_trust_resolver.dart';
import '../../core/shared/exceptions.dart';
import '../../core/identity/granted_authority.dart';
import '../../core/shared/typedefs.dart';
import '../../core/session/http_session_security_context_repository.dart';
import '../../core/session/null_security_context_repository.dart';
import '../../core/session/security_context_repository.dart';
import '../../authorization/entry_point/authentication_entry_point.dart';
import '../../authorization/managers/role_hierarchy.dart';
import '../../filter/authentication/anonymous_authentication_filter.dart';
import '../../filter/authentication/authentication_filter.dart';
import '../../filter/chain/authorization_filter.dart';
import '../../filter/authentication/basic_authentication_filter.dart';
import '../../filter/http/cors_filter.dart';
import '../../filter/csrf/csrf_filter.dart';
import '../../filter/request/exception_translation_filter.dart';
import '../../filter/chain/filter_orders.dart';
import '../../filter/http/header_writer.dart';
import '../../filter/request/rate_limiting_filter.dart';
import '../../filter/request/security_context_holder_filter.dart';
import '../../filter/request/session_management_filter.dart';
import '../../filter/chain/security_request_firewall.dart';
import '../../filter/chain/security_filter.dart';
import '../../filter/chain/security_filter_chain.dart';
import '../../filter/http/security_headers_filter.dart';
import '../policies/cors_configuration.dart';
import '../policies/csrf_configuration.dart';
import './object_post_processor.dart';
import '../policies/session_creation_policy.dart';
import '../policies/session_management_filter.dart';
import './shared_objects.dart';

/// {@template security_filter_chain_builder}
/// Assembles a canonical ordered `SecurityFilterChain` from configured security
/// components.
///
/// The builder holds the configuration supplied by the lambda DSL and turns it
/// into concrete filter instances in [build]. Filters are placed according to
/// `SecurityFilterOrders`, with role hierarchy rules rewritten before they are
/// handed to the authorization filter.
///
/// ### Contract and invariants
/// - Optional filters (CORS, rate limiting, headers) are included only when
///   their configuration has been set; headers are enabled by default.
/// - CSRF, exception translation, context holding and authorization are always
///   included.
/// - The authentication filter is included only when an [AuthenticationManager]
///   is configured.
/// - Custom filters are spliced in before the final authorization gate.
/// - The session policy selects the context repository, the session
///   authentication strategy and whether session tracking is installed.
/// - A [SessionRegistry] published as a shared object replaces the builder's
///   in-memory registry.
/// - Every filter assembled by the builder passes through [objectPostProcessor]
///   exactly once. Filters supplied by the application are used as-is.
///
/// ### Notes
/// Filters are produced by a registry of contributor factories keyed by filter
/// type. A configurer can replace one with [contributeFilter], which is how the
/// `HttpSecurity` DSL moves individual features without editing [build].
///
/// ### Example
/// ```dart
/// final builder = SecurityFilterChainBuilder()
///   ..rateLimit(const RateLimitConfig(capacity: 30))
///   ..sessionPolicy(SessionCreationPolicy.stateless);
/// final chain = builder.build();
/// ```
/// {@endtemplate}
class SecurityFilterChainBuilder {
  /// {@template security_filter_chain_builder.request_matcher}
  /// Matcher restricting the resulting chain to a subset of requests.
  /// {@endtemplate}
  RequestMatcher _requestMatcher = const AnyRequestMatcher();

  /// {@template security_filter_chain_builder.cors_config}
  /// CORS policy, or null when CORS support is disabled.
  /// {@endtemplate}
  CorsConfiguration? _corsConfig;

  /// {@template security_filter_chain_builder.rate_limit_config}
  /// Rate limiting settings, or null when rate limiting is disabled.
  /// {@endtemplate}
  RateLimitConfig? _rateLimitConfig;

  /// {@template security_filter_chain_builder.headers_config}
  /// Security header values, or null to omit the headers filter.
  /// {@endtemplate}
  SecurityHeadersConfig? _headersConfig = const SecurityHeadersConfig();

  /// {@template security_filter_chain_builder.header_writers}
  /// Explicit header writers, or null to derive them from the configuration.
  /// {@endtemplate}
  List<HeaderWriter>? _headerWriters;

  /// {@template security_filter_chain_builder.csrf_config}
  /// CSRF policy used to construct the CSRF filter.
  /// {@endtemplate}
  CsrfConfiguration _csrfConfig = const CsrfConfiguration();

  /// {@template security_filter_chain_builder.csrf_token_repository}
  /// Explicit CSRF token storage, or null to derive it from the configuration.
  /// {@endtemplate}
  CsrfTokenRepository? _csrfTokenRepository;

  /// {@template security_filter_chain_builder.csrf_request_handler}
  /// Explicit CSRF token presentation strategy, or null for the masked default.
  /// {@endtemplate}
  CsrfTokenRequestHandler? _csrfRequestHandler;

  /// {@template security_filter_chain_builder.authentication_manager}
  /// Manager used to verify extracted credentials.
  /// {@endtemplate}
  AuthenticationManager? _authenticationManager;

  /// {@template security_filter_chain_builder.authentication_converters}
  /// Optional override for the credential converters of the auth filter.
  /// {@endtemplate}
  List<AuthenticationConverter>? _authenticationConverters;

  /// {@template security_filter_chain_builder.authorization_rules}
  /// Ordered URL authorization rules collected from the DSL.
  /// {@endtemplate}
  final List<AuthorizationRule> _authorizationRules = [];

  /// {@template security_filter_chain_builder.role_hierarchy}
  /// Role hierarchy applied to authority-based rules.
  /// {@endtemplate}
  RoleHierarchy? _roleHierarchy;

  /// {@template security_filter_chain_builder.entry_point}
  /// Entry point used for unauthenticated failures when no shared
  /// [AuthenticationEntryPoint] is registered.
  /// {@endtemplate}
  AuthenticationEntryPoint? _entryPoint;

  /// {@template security_filter_chain_builder.access_denied_handler}
  /// Handler used for access-denied failures when no shared
  /// [AccessDeniedHandler] is registered.
  /// {@endtemplate}
  AccessDeniedHandler? _accessDeniedHandler;

  /// {@template security_filter_chain_builder.custom_filters}
  /// User-supplied filters, including positioned wrappers.
  /// {@endtemplate}
  final List<SecurityFilter> _customFilters = [];

  /// {@template security_filter_chain_builder.session_policy}
  /// Policy governing session creation and use.
  /// {@endtemplate}
  SessionCreationPolicy _sessionPolicy = SessionCreationPolicy.ifRequired;

  /// {@template security_filter_chain_builder.session_registry}
  /// Registry tracking authenticated sessions for concurrency control.
  /// {@endtemplate}
  SessionRegistry _sessionRegistry = SessionRegistry();

  /// {@template security_filter_chain_builder.maximum_sessions}
  /// Maximum sessions allowed per principal; zero or less means unlimited.
  /// {@endtemplate}
  int _maximumSessions = -1;

  /// {@template security_filter_chain_builder.chain_order}
  /// Selection order of the resulting chain among multiple chains.
  /// {@endtemplate}
  int _chainOrder = 0;

  /// {@template security_filter_chain_builder.filter_contributors}
  /// Factories that produce the chain's filters, keyed by filter type.
  ///
  /// A factory returns `null` when its feature is disabled. Registering a
  /// factory under an existing key replaces the previous one.
  /// {@endtemplate}
  final Map<Type, SecurityFilter? Function()> _filterContributors = {};

  /// {@template security_filter_chain_builder.shared_objects}
  /// Collaborators visible to every configurer and filter factory.
  /// {@endtemplate}
  SharedObjects _sharedObjects = SharedObjects();

  /// {@template security_filter_chain_builder.object_post_processor}
  /// Interception point applied to every object this builder constructs.
  /// {@endtemplate}
  ObjectPostProcessor<Object> _objectPostProcessor = const ObjectPostProcessorImpl<Object>();

  /// Resolved entry point for the current build.
  AuthenticationEntryPoint? _resolvedEntryPoint;

  /// Resolved denial handler for the current build.
  AccessDeniedHandler? _resolvedAccessDeniedHandler;

  /// Resolved context repository for the current build.
  SecurityContextRepository? _resolvedContextRepository;

  /// Resolved trust classifier for the current build.
  AuthenticationTrustResolver? _resolvedTrustResolver;

  /// {@macro security_filter_chain_builder}
  ///
  /// Installs the default filter contributors. Use [copyForBuild] when a fresh
  /// builder is needed for each build while keeping direct DSL settings.
  SecurityFilterChainBuilder() {
    _installDefaultFilterContributors();
  }

  /// The post-processor applied to objects constructed by this builder.
  ObjectPostProcessor<Object> get objectPostProcessor => _objectPostProcessor;

  /// Replaces the [ObjectPostProcessor] used for the next build.
  ///
  /// ### Parameters
  /// - [postProcessor]: The interception point to install.
  ///
  /// ### Returns
  /// This builder for chaining.
  SecurityFilterChainBuilder setObjectPostProcessor(ObjectPostProcessor<Object> postProcessor) {
    _objectPostProcessor = postProcessor;
    return this;
  }

  /// Registers or replaces the filter factory stored under [key].
  ///
  /// ### Parameters
  /// - [key]: Identity of the contribution, conventionally the filter's
  ///   runtime type.
  /// - [factory]: Creates the filter, or returns `null` to omit it.
  ///
  /// ### Returns
  /// This builder for chaining.
  ///
  /// ### Example
  /// ```dart
  /// builder.contributeFilter(MyFilter, () => const MyFilter());
  /// ```
  SecurityFilterChainBuilder contributeFilter(Type key, SecurityFilter? Function() factory) {
    _filterContributors[key] = factory;
    return this;
  }

  /// Creates a fresh builder carrying this builder's direct DSL settings.
  ///
  /// The request matcher, role hierarchy, custom filters and chain order are
  /// copied; feature configuration is not, because configurers apply it to the
  /// fresh instance on every build. This keeps repeated builds free of
  /// duplicated filters or authorization rules.
  ///
  /// ### Returns
  /// A new builder with default contributors and the copied settings.
  SecurityFilterChainBuilder copyForBuild() {
    final copy = SecurityFilterChainBuilder();
    copy._requestMatcher = _requestMatcher;
    copy._roleHierarchy = _roleHierarchy;
    copy._chainOrder = _chainOrder;
    copy._sessionRegistry = _sessionRegistry;
    copy._maximumSessions = _maximumSessions;
    copy._customFilters.addAll(_customFilters);
    return copy;
  }

  /// The entry point used by assembled filters.
  ///
  /// Shared objects win over DSL settings: a shared
  /// [AuthenticationEntryPoint] first, then a shared
  /// [AuthenticationEntryPointResolver] (so a chain can select a challenge per
  /// request), then the DSL value, then [BearerAuthenticationEntryPoint].
  AuthenticationEntryPoint get authenticationEntryPoint =>
      _resolvedEntryPoint ??= _sharedObjects.get<AuthenticationEntryPoint>() ??
          _resolvedFromSharedResolver() ??
          _entryPoint ??
          _postProcess(const BearerAuthenticationEntryPoint());

  /// Adapts a shared [AuthenticationEntryPointResolver] into an entry point.
  ///
  /// ### Returns
  /// An entry point that delegates to the resolver, or `null` when no resolver
  /// is registered.
  AuthenticationEntryPoint? _resolvedFromSharedResolver() {
    final resolver = _sharedObjects.get<AuthenticationEntryPointResolver>();
    if (resolver == null) return null;
    return _postProcess(_ResolverBackedEntryPoint(resolver));
  }

  /// The denial handler used by assembled filters.
  ///
  /// A shared [AccessDeniedHandler] wins; otherwise the DSL value, then
  /// [JsonAccessDeniedHandler].
  AccessDeniedHandler get accessDeniedHandler =>
      _resolvedAccessDeniedHandler ??= _sharedObjects.get<AccessDeniedHandler>() ??
          _postProcess(_accessDeniedHandler ?? const JsonAccessDeniedHandler());

  /// The trust classifier used for anonymous and remember-me decisions.
  ///
  /// A shared [AuthenticationTrustResolver] wins; otherwise
  /// [AuthenticationTrustResolverImpl].
  AuthenticationTrustResolver get trustResolver =>
      _resolvedTrustResolver ??= _sharedObjects.get<AuthenticationTrustResolver>() ??
          _postProcess(const AuthenticationTrustResolverImpl());

  /// The context repository selected by the session policy.
  ///
  /// `stateless` always yields [NullSecurityContextRepository]. For stateful
  /// policies a shared [SecurityContextRepository] wins; otherwise an
  /// [HttpSessionSecurityContextRepository] is built with session creation
  /// disabled for `never`.
  SecurityContextRepository get contextRepository =>
      _resolvedContextRepository ??= _resolveContextRepository();

  /// The authentication manager available to the chain, if any.
  ///
  /// The DSL-provided manager wins over a shared [AuthenticationManager].
  AuthenticationManager? get resolvedAuthenticationManager =>
      _authenticationManager ?? _sharedObjects.get<AuthenticationManager>();

  /// Restricts this chain to requests matching [matcher].
  ///
  /// ### Parameters
  /// - [matcher]: Predicate deciding whether the chain applies.
  ///
  /// ### Returns
  /// This builder for chaining.
  SecurityFilterChainBuilder securityMatcher(RequestMatcher matcher) {
    _requestMatcher = matcher;
    return this;
  }

  /// Configures CORS policy.
  ///
  /// ### Parameters
  /// - [configuration]: The CORS policy to apply.
  ///
  /// ### Returns
  /// This builder for chaining.
  SecurityFilterChainBuilder cors(CorsConfiguration configuration) {
    _corsConfig = configuration;
    return this;
  }

  /// Configures token-bucket rate limiting.
  ///
  /// ### Parameters
  /// - [config]: Bucket capacity, refill and key settings.
  ///
  /// ### Returns
  /// This builder for chaining.
  SecurityFilterChainBuilder rateLimit(RateLimitConfig config) {
    _rateLimitConfig = config;
    return this;
  }

  /// Configures security headers (pass `null` to disable).
  ///
  /// ### Parameters
  /// - [config]: Header values, or `null` to omit the filter.
  /// - [writers]: Optional explicit writers; when omitted they are derived from
  ///   [config].
  ///
  /// ### Returns
  /// This builder for chaining.
  SecurityFilterChainBuilder headers(SecurityHeadersConfig? config, [List<HeaderWriter>? writers]) {
    _headersConfig = config;
    _headerWriters = writers;
    return this;
  }

  /// Configures CSRF protection.
  ///
  /// ### Parameters
  /// - [config]: CSRF settings for the generated filter.
  /// - [tokenRepository]: Optional explicit token storage; when omitted it is
  ///   derived from [config].
  /// - [requestHandler]: Optional explicit token presentation strategy; when
  ///   omitted the masked default is used.
  ///
  /// ### Returns
  /// This builder for chaining.
  SecurityFilterChainBuilder csrf(
    CsrfConfiguration config, {
    CsrfTokenRepository? tokenRepository,
    CsrfTokenRequestHandler? requestHandler,
  }) {
    _csrfConfig = config;
    _csrfTokenRepository = tokenRepository;
    _csrfRequestHandler = requestHandler;
    return this;
  }

  /// Configures the [AuthenticationManager] and optional [converters].
  ///
  /// ### Parameters
  /// - [manager]: Manager verifying credentials.
  /// - [converters]: Optional credential extractor override.
  ///
  /// ### Returns
  /// This builder for chaining.
  SecurityFilterChainBuilder authenticationManager(AuthenticationManager manager, {
    List<AuthenticationConverter>? converters,
  }) {
    _authenticationManager = manager;
    _authenticationConverters = converters;
    return this;
  }

  /// Appends an [AuthorizationRule].
  ///
  /// ### Parameters
  /// - [rule]: The matcher/manager pair to append.
  ///
  /// ### Returns
  /// This builder for chaining.
  SecurityFilterChainBuilder addAuthorizationRule(AuthorizationRule rule) {
    _authorizationRules.add(rule);
    return this;
  }

  /// Configures [RoleHierarchy] for authorization checks.
  ///
  /// ### Parameters
  /// - [hierarchy]: Role implication rules applied at build time.
  ///
  /// ### Returns
  /// This builder for chaining.
  SecurityFilterChainBuilder roleHierarchy(RoleHierarchy hierarchy) {
    _roleHierarchy = hierarchy;
    return this;
  }

  /// Configures custom [AuthenticationEntryPoint] and [AccessDeniedHandler].
  ///
  /// ### Parameters
  /// - [entryPoint]: Overrides the 401 renderer when non-null.
  /// - [accessDeniedHandler]: Overrides the 403 renderer when non-null.
  ///
  /// ### Returns
  /// This builder for chaining.
  SecurityFilterChainBuilder exceptionHandling({
    AuthenticationEntryPoint? entryPoint,
    AccessDeniedHandler? accessDeniedHandler,
  }) {
    if (entryPoint != null) _entryPoint = entryPoint;
    if (accessDeniedHandler != null) _accessDeniedHandler = accessDeniedHandler;
    return this;
  }

  /// Configures session creation policy.
  ///
  /// ### Parameters
  /// - [policy]: The desired session behavior.
  ///
  /// ### Returns
  /// This builder for chaining.
  SecurityFilterChainBuilder sessionPolicy(SessionCreationPolicy policy) {
    _sessionPolicy = policy;
    return this;
  }

  /// The registry used for session tracking.
  ///
  /// A [SessionRegistry] published in [SharedObjects] wins over the direct DSL
  /// value, so an application Pod can replace tracking without rebuilding the
  /// chain.
  ///
  /// ### Returns
  /// The shared registry when present, otherwise the one configured through
  /// [sessionRegistry].
  SessionRegistry get resolvedSessionRegistry => _sharedObjects.get<SessionRegistry>() ?? _sessionRegistry;

  /// The configured per-principal session cap.
  ///
  /// ### Returns
  /// The maximum number of sessions, or a value less than or equal to zero when
  /// unlimited.
  int get configuredMaximumSessions => _maximumSessions;

  /// Replaces the [SessionRegistry] used for session tracking.
  ///
  /// A shared registry still wins at build time; see [resolvedSessionRegistry].
  ///
  /// ### Parameters
  /// - [registry]: the registry to use for subsequent builds.
  ///
  /// ### Returns
  /// This builder for chaining.
  SecurityFilterChainBuilder sessionRegistry(SessionRegistry registry) {
    _sessionRegistry = registry;
    return this;
  }

  /// Sets how many sessions a principal may keep.
  ///
  /// The concurrency-control strategy expires the oldest sessions beyond this
  /// cap, and the session-management filter terminates them on their next use.
  ///
  /// ### Parameters
  /// - [maximumSessions]: the cap; zero or less means unlimited.
  ///
  /// ### Returns
  /// This builder for chaining.
  SecurityFilterChainBuilder maximumSessions(int maximumSessions) {
    _maximumSessions = maximumSessions;
    return this;
  }

  /// Registers a custom [SecurityFilter].
  ///
  /// ### Parameters
  /// - [filter]: The filter to include; its own order determines placement.
  ///
  /// ### Returns
  /// This builder for chaining.
  SecurityFilterChainBuilder addFilter(SecurityFilter filter) {
    _customFilters.add(filter);
    return this;
  }

  /// Places [filter] immediately before the filter of type [anchor].
  ///
  /// ### Parameters
  /// - [filter]: The custom filter to insert.
  /// - [anchor]: A built-in type from `SecurityFilterOrders.byType`.
  ///
  /// ### Returns
  /// This builder for chaining.
  ///
  /// ### Throws
  /// An [IllegalArgumentException] when [anchor] is not a known built-in filter
  /// type.
  SecurityFilterChainBuilder addFilterBefore(SecurityFilter filter, Type anchor) {
    final base = SecurityFilterOrders.byType[anchor];
    if (base == null) {
      throw IllegalArgumentException('anchor: Unknown security filter type (got $anchor)');
    }
    _customFilters.add(_PositionedFilter(filter, base - 1));
    return this;
  }

  /// Places [filter] immediately after the filter of type [anchor].
  ///
  /// ### Parameters
  /// - [filter]: The custom filter to insert.
  /// - [anchor]: A built-in type from `SecurityFilterOrders.byType`.
  ///
  /// ### Returns
  /// This builder for chaining.
  ///
  /// ### Throws
  /// An [IllegalArgumentException] when [anchor] is not a known built-in filter
  /// type.
  SecurityFilterChainBuilder addFilterAfter(SecurityFilter filter, Type anchor) {
    final base = SecurityFilterOrders.byType[anchor];
    if (base == null) {
      throw IllegalArgumentException('anchor: Unknown security filter type (got $anchor)');
    }
    _customFilters.add(_PositionedFilter(filter, base + 1));
    return this;
  }

  /// Sets the selection order of this chain when several chains are registered.
  ///
  /// ### Parameters
  /// - [order]: Lower values are considered first.
  ///
  /// ### Returns
  /// This builder for chaining.
  SecurityFilterChainBuilder chainOrder(int order) {
    _chainOrder = order;
    return this;
  }

  /// Returns the configured [SessionCreationPolicy].
  ///
  /// ### Returns
  /// The policy currently held by this builder.
  SessionCreationPolicy get sessionCreationPolicy => _sessionPolicy;

  /// Builds the ordered `SecurityFilterChain`.
  ///
  /// Role hierarchy rules are rewritten to hierarchy-aware managers when a
  /// hierarchy is configured. Filters come from the contributor registry, so a
  /// configurer can replace any of them with [contributeFilter]. The resulting
  /// list is sorted by filter order when the chain is constructed.
  ///
  /// ### Parameters
  /// - [sharedObjects]: Collaborators that override the DSL defaults for this
  ///   build. When omitted the builder keeps its current set.
  /// - [objectPostProcessor]: Interception point applied to every constructed
  ///   object. When omitted the builder keeps its current processor.
  ///
  /// ### Returns
  /// A new [SecurityFilterChain] snapshot of the current configuration.
  ///
  /// ### Example
  /// ```dart
  /// final chain = builder.build();
  /// print(chain.filters.map((f) => f.order));
  /// ```
  SecurityFilterChain build({
    SharedObjects? sharedObjects,
    ObjectPostProcessor<Object>? objectPostProcessor,
  }) {
    if (sharedObjects != null) _sharedObjects = sharedObjects;
    if (objectPostProcessor != null) _objectPostProcessor = objectPostProcessor;
    _resetResolvedObjects();

    final filters = <SecurityFilter>[
      for (final factory in _filterContributors.values)
        if (factory() case final SecurityFilter filter) _postProcess(filter),
      ..._customFilters,
    ];

    return _postProcess(SecurityFilterChain(
      requestMatcher: _requestMatcher,
      filters: filters,
      order: _chainOrder,
    ));
  }

  /// Installs the default filter factories.
  ///
  /// Each factory reads the builder's current configuration when it runs, so
  /// later DSL calls and shared-object overrides are reflected without
  /// re-registering anything. [contributeFilter] can replace any entry.
  void _installDefaultFilterContributors() {
    contributeFilter(SecurityRequestFirewall, () => SecurityRequestFirewall());
    contributeFilter(CorsFilter, () => _corsConfig == null ? null : CorsFilter(_corsConfig!));
    contributeFilter(RateLimitingFilter, () => _rateLimitConfig == null ? null : RateLimitingFilter(config: _rateLimitConfig!));
    contributeFilter(SecurityHeadersFilter, () => _headersConfig == null
      ? null
      : SecurityHeadersFilter(_headersConfig!, _headerWriters));
    contributeFilter(CsrfFilter, () => CsrfFilter(
      configuration: _csrfConfig,
      accessDeniedHandler: accessDeniedHandler,
      tokenRepository: _csrfTokenRepository,
      requestHandler: _csrfRequestHandler,
    ));
    contributeFilter(ExceptionTranslationFilter, () => ExceptionTranslationFilter(
      authenticationEntryPoint: authenticationEntryPoint,
      accessDeniedHandler: accessDeniedHandler,
    ));
    contributeFilter(SecurityContextHolderFilter, () => SecurityContextHolderFilter(
      contextRepository: contextRepository,
    ));
    contributeFilter(SessionCreationFilter, () => _sessionPolicy == SessionCreationPolicy.always
      ? SessionCreationFilter()
      : null);
    contributeFilter(SessionManagementFilter, () => _sessionPolicy == SessionCreationPolicy.stateless
      ? null
      : SessionManagementFilter(
          sessionRegistry: resolvedSessionRegistry,
          trustResolver: trustResolver,
        ));
    contributeFilter(AuthenticationFilter, () {
      final manager = resolvedAuthenticationManager;
      if (manager == null) return null;
      // When the Basic configurer contributes its own filter it owns the
      // `Authorization: Basic` scheme; leaving the converter here would decode
      // the same header twice.
      final basicOwned = _filterContributors.containsKey(BasicAuthenticationFilter);
      return AuthenticationFilter(
        authenticationManager: manager,
        sessionAuthenticationStrategy: _sessionPolicy == SessionCreationPolicy.stateless
          ? const NullAuthenticatedSessionStrategy()
          : CompositeSessionAuthenticationStrategy([
              const ChangeSessionIdAuthenticationStrategy(),
              ConcurrentSessionControlAuthenticationStrategy(
                resolvedSessionRegistry,
                maximumSessions: _maximumSessions,
              ),
              RegisterSessionAuthenticationStrategy(resolvedSessionRegistry),
            ]),
        converters: _authenticationConverters ?? [
          const BearerTokenAuthenticationConverter(),
          if (!basicOwned) const BasicAuthenticationConverter(),
        ],
      );
    });
    contributeFilter(AnonymousAuthenticationFilter, () => AnonymousAuthenticationFilter());
    contributeFilter(AuthorizationFilter, () {
      final rules = _effectiveAuthorizationRules();
      return AuthorizationFilter(
        rules: rules,
        delegatingManager: _delegatingAuthorizationManager(rules),
        trustResolver: trustResolver,
      );
    });
  }

  /// Builds the request-matching authorization manager used by the DSL.
  ///
  /// Each [AuthorizationRule] becomes one entry, preserving declaration order
  /// and therefore first-match-wins semantics. When the rules do not end with an
  /// `anyRequest()` terminal, an explicit deny-all terminal is appended so an
  /// unmatched request can never be permitted implicitly.
  ///
  /// ### Parameters
  /// - [rules]: the effective rules, already hierarchy-aware.
  ///
  /// ### Returns
  /// A [RequestMatcherDelegatingAuthorizationManager] that fails closed.
  RequestMatcherDelegatingAuthorizationManager _delegatingAuthorizationManager(
    List<AuthorizationRule> rules,
  ) {
    final entries = <RequestAuthorizationEntry>[
      for (final rule in rules)
        RequestAuthorizationEntry(
          matches: rule.matcher.matches,
          manager: rule.manager,
        ),
    ];

    final hasTerminal = rules.isNotEmpty && rules.last.matcher is AnyRequestMatcher;
    if (!hasTerminal) {
      entries.add(RequestAuthorizationEntry(
        matches: (_) => true,
        manager: const DenyAllAuthorizationManager(),
      ));
    }

    return RequestMatcherDelegatingAuthorizationManager(entries);
  }

  /// Clears values memoized by the previous build.
  void _resetResolvedObjects() {
    _resolvedEntryPoint = null;
    _resolvedAccessDeniedHandler = null;
    _resolvedContextRepository = null;
    _resolvedTrustResolver = null;
  }

  /// Selects the repository for the current session policy.
  SecurityContextRepository _resolveContextRepository() {
    if (_sessionPolicy == SessionCreationPolicy.stateless) {
      return _postProcess(const NullSecurityContextRepository());
    }

    final shared = _sharedObjects.get<SecurityContextRepository>();
    if (shared != null) return shared;

    return _postProcess(HttpSessionSecurityContextRepository(
      allowSessionCreation: _sessionPolicy != SessionCreationPolicy.never,
      trustResolver: trustResolver,
    ));
  }

  /// Returns the authorization rules with the role hierarchy applied.
  List<AuthorizationRule> _effectiveAuthorizationRules() {
    final hierarchy = _roleHierarchy;
    if (hierarchy == null) return _authorizationRules;

    return [
      for (final rule in _authorizationRules)
        AuthorizationRule(
          matcher: rule.matcher,
          manager: _postProcess(_managerWithHierarchy(rule.manager, hierarchy)),
        ),
    ];
  }

  /// Rewrites [manager] so implied authorities are visible to it.
  ///
  /// Authority and expression managers carry their own hierarchy support. Any
  /// other manager - notably the `anyOf` composite produced by `hasAnyRole` and
  /// `hasAnyAuthority` - is wrapped: the authentication handed to it is expanded
  /// through [hierarchy]. Anonymous and remember-me tokens are passed through
  /// unwrapped so their runtime type, and therefore the trust resolver's
  /// classification, is preserved.
  ///
  /// ### Parameters
  /// - [manager]: the rule manager to make hierarchy-aware.
  /// - [hierarchy]: the configured role implication rules.
  ///
  /// ### Returns
  /// A manager equivalent to [manager] but evaluating expanded authorities.
  AuthorizationManager<RequestAuthorizationContext> _managerWithHierarchy(
    AuthorizationManager<RequestAuthorizationContext> manager,
    RoleHierarchy hierarchy,
  ) {
    if (manager is AuthorityAuthorizationManager<RequestAuthorizationContext>) {
      return manager.withHierarchy(hierarchy);
    }
    if (manager is ExpressionAuthorizationManager<RequestAuthorizationContext>) {
      return manager.withRoleHierarchy(hierarchy);
    }
    return _HierarchyAwareAuthorizationManager(
      manager,
      hierarchy,
      trustResolver,
    );
  }

  /// Passes [object] through the configured post-processor.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when the processor returns a value that does
  /// not satisfy the requested contract.
  T _postProcess<T extends Object>(T object) {
    final processed = _objectPostProcessor.postProcess(object);
    if (processed is T) return processed;
    throw IllegalArgumentException(
      'ObjectPostProcessor returned ${processed.runtimeType} for ${object.runtimeType}',
    );
  }
}

/// {@template security_filter_chain_builder.positioned_filter}
/// Wraps a filter with an explicit order for relative placement.
///
/// Used by `addFilterBefore` and `addFilterAfter` to give a custom filter a
/// synthetic order derived from a built-in anchor. The wrapper delegates all
/// request processing to [delegate].
///
/// ### Contract
/// - [positionedOrder] is the value used for sorting in the chain.
/// - Delegation is transparent: no headers or state are added by the wrapper.
/// {@endtemplate}
final class _PositionedFilter extends SecurityFilter {
  /// {@template security_filter_chain_builder.positioned_filter.delegate}
  /// The wrapped filter that performs the actual work.
  /// {@endtemplate}
  final SecurityFilter delegate;

  /// {@template security_filter_chain_builder.positioned_filter.positioned_order}
  /// Synthetic order computed from the anchor filter's position.
  /// {@endtemplate}
  final int positionedOrder;

  /// {@macro security_filter_chain_builder.positioned_filter}
  _PositionedFilter(this.delegate, this.positionedOrder);

  /// {@template security_filter_chain_builder.positioned_filter.order}
  /// Returns the synthetic order used to place the wrapped filter.
  /// {@endtemplate}
  @override
  int get order => positionedOrder;

  /// Contributes the runtime type, [delegate] and [positionedOrder] to equality
  /// and hashing.
  ///
  /// Without the delegate, two wrappers at the same synthetic order compared
  /// equal, which made whole [SecurityFilterChain]s compare equal even when they
  /// ran different filters.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [runtimeType, delegate, positionedOrder];

  /// Forwards [request], [response] and [chain] to [delegate] unchanged.
  ///
  /// ### Parameters
  /// - [request]: The incoming [ServerHttpRequest].
  /// - [response]: The outgoing [ServerHttpResponse].
  /// - [chain]: The remaining filter chain, passed through to the delegate.
  ///
  /// ### Returns
  /// The delegate's [Future].
  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) => delegate.doFilter(request, response, chain);
}

/// Adapts an [AuthenticationEntryPointResolver] to the
/// [AuthenticationEntryPoint] contract.
///
/// The builder uses this when a resolver is published as a shared object but no
/// entry point is: the resolver selects the challenge for the request and the
/// selected entry point writes it.
///
/// ### Contract
/// - [commence] resolves exactly once and delegates to the chosen entry point.
/// - The resolver must not write to the response itself.
final class _ResolverBackedEntryPoint implements AuthenticationEntryPoint {
  /// Resolver selecting the entry point per request.
  final AuthenticationEntryPointResolver resolver;

  /// Creates an adapter over [resolver].
  const _ResolverBackedEntryPoint(this.resolver);

  @override
  Future<void> commence(ServerHttpRequest request, ServerHttpResponse response, AuthenticationException exception) =>
      resolver.resolve(request).commence(request, response, exception);
}

/// Makes any [AuthorizationManager] hierarchy-aware by expanding the
/// authentication it passes to its delegate.
///
/// Composite managers such as the `anyOf` wrapper built by `hasAnyRole` cannot
/// be rebuilt from the outside because their delegates are private. Wrapping the
/// authentication supplier instead lets every delegate - including those
/// nested inside a composite - see the implied authorities.
///
/// ### Contract
/// - Anonymous and remember-me authentications are forwarded unchanged, so the
///   trust resolver still recognizes their concrete token types.
/// - Every other authentication is forwarded as a
///   [_HierarchyExpandedAuthentication].
/// - The decision is entirely the delegate's; this class only widens the
///   authorities that the delegate observes.
final class _HierarchyAwareAuthorizationManager<T> implements AuthorizationManager<T> {
  /// Manager whose decision is kept.
  final AuthorizationManager<T> _delegate;

  /// Role implication rules applied to the supplied authentication.
  final RoleHierarchy _hierarchy;

  /// Classifier that protects anonymous and remember-me token identity.
  final AuthenticationTrustResolver _trustResolver;

  /// Creates a wrapper around [_delegate].
  const _HierarchyAwareAuthorizationManager(
    this._delegate,
    this._hierarchy,
    this._trustResolver,
  );

  @override
  AuthorizationDecision check(AuthenticationSupplier authentication, T context) {
    return _delegate.check(() {
      final current = authentication();
      if (current == null) return null;
      if (_trustResolver.isAnonymous(current) || _trustResolver.isRememberMe(current)) {
        return current;
      }
      return _HierarchyExpandedAuthentication(current, _hierarchy);
    }, context);
  }
}

/// An [Authentication] view whose [authorities] include every role implied by a
/// [RoleHierarchy].
///
/// All other members delegate to the wrapped token, so principal, credentials,
/// details and trust are unchanged. The expanded authority set is computed once
/// on first access.
final class _HierarchyExpandedAuthentication implements Authentication {
  /// The token being viewed.
  final Authentication _delegate;

  /// Rules used to expand [_delegate]'s authorities.
  final RoleHierarchy _hierarchy;

  /// Creates a view of [_delegate] under [_hierarchy].
  _HierarchyExpandedAuthentication(this._delegate, this._hierarchy);

  @override
  Object? get principal => _delegate.principal;

  @override
  Object? get credentials => _delegate.credentials;

  @override
  late final Set<GrantedAuthority> authorities =
      _hierarchy.getReachableGrantedAuthorities(_delegate.authorities).toSet();

  @override
  Object? get details => _delegate.details;

  @override
  bool get isAuthenticated => _delegate.isAuthenticated;

  @override
  set isAuthenticated(bool value) => _delegate.isAuthenticated = value;

  @override
  String get name => _delegate.name;

  @override
  void eraseCredentials() => _delegate.eraseCredentials();
}