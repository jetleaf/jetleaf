import 'package:jetleaf_core/annotation.dart';

import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';
import 'package:jetleaf_web_security/authorization.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

import '../filter/app_header_filter.dart';
import '../filter/csrf_masked_token_filter.dart';
import '../filter/portal_marker_filter.dart';
import '../domain/portal_documents.dart';
import '../support/fake_servers.dart';
import '../support/portal_constants.dart';
import 'portal_login_configurer.dart';
import 'portal_logout_success_handler.dart';

/// Security wiring for the secure document portal.
///
/// Every area of the application is guarded by its own filter chain, and the
/// chains are ordered from the most specific (administration) to the least
/// (shared entry-point demo). A request that matches no chain is denied by
/// `FilterChainProxy` rather than passed through.
@Configuration()
class PortalSecurityConfig {
  /// Stores the CSRF token in a double-submit cookie.
  CsrfTokenRepository csrfTokenRepository() => CookieCsrfTokenRepository(
    cookieName: PortalConstants.CSRF_COOKIE,
    headerName: PortalConstants.CSRF_HEADER,
  );

  /// Backs `hasPermission` with the ACL service.
  ///
  /// The catalog's ACLs are seeded here: each document is owned by its author,
  /// who receives the `read` permission. Another user has no entry and is
  /// denied.
  @Pod(value: 'portal.permissionEvaluator')
  PermissionEvaluator permissionEvaluator(AclService aclService) {
    for (final document in PortalDocuments.ALL) {
      final identity = SimpleObjectIdentity(type: 'PortalDocument', identifier: document);
      final owner = PrincipalSid(document.owner);
      aclService.createAcl(identity, owner);
      aclService.insertEntry(
        identity,
        AclEntry.grant(sid: owner, permission: const BasicPermission('read')),
      );
    }
    return AclPermissionEvaluator(aclService: aclService);
  }

  /// Browser chain: form login, remember-me, session, CSRF and default headers.
  ///
  /// Specific rules are declared before `anyRequest()` so the first matching
  /// rule wins.
  @Pod(value: 'portal.portalChain')
  SecurityFilterChain portalChain(UserDetailsService users, AuthenticationManager manager, RoleHierarchy hierarchy) {
    final csrfRepository = csrfTokenRepository();
    return (HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/portal/**'))
    ..order(10)
    ..roleHierarchy(hierarchy)
    ..sessionManagement((session) => session.sessionCreationPolicy(SessionCreationPolicy.ifRequired))
    ..csrf((csrf) {
      csrf.cookieName(PortalConstants.CSRF_COOKIE);
      csrf.headerName(PortalConstants.CSRF_HEADER);
      csrf.ignoringRequestMatchers(['/portal/webhook']);
      csrf.tokenRepository(csrfRepository);
    })
    ..headers(const SecurityHeadersConfig())
    ..formLogin((form) {
      form.loginPage('/portal/login');
      form.loginProcessingUrl('/portal/login');
      form.defaultSuccessUrl('/portal/home');
      form.failureUrl('/portal/login?error');
      form.permitAll();
    })
    ..addConfigurer(PortalLoginConfigurer(
      loginProcessingUrl: '/portal/login',
      defaultSuccessUrl: '/portal/home',
      failureUrl: '/portal/login?error',
      csrfTokenRepository: csrfRepository,
    ))
    ..rememberMe((remember) {
      remember.key(PortalConstants.REMEMBER_ME_KEY);
      remember.userDetailsService(users);
      remember.tokenValidity(const Duration(days: 2));
    })
    ..logout((logout) {
      logout.logoutUrl('/portal/logout');
      logout.logoutSuccessUrl('/portal/goodbye');
      logout.logoutSuccessHandler(const PortalLogoutSuccessHandler('/portal/goodbye'));
      logout.deleteCookies(['remember-me']);
    })
    ..authenticationManager(manager)
    ..addFilterBefore(AppHeaderFilter(), SecurityHeadersFilter)
    ..addFilterAfter(CsrfMaskedTokenFilter(), CsrfFilter)
    ..authorizeHttpRequests((auth) {
      auth.requestMatchers(['/portal/public/**']).permitAll();
      auth.requestMatcher('/portal/remembered/**').authenticated();
      auth.requestMatcher('/portal/secure/**').access('isFullyAuthenticated()');
      auth.requestMatcher('/portal/admin/**').hasRole('ADMIN');
      auth.requestMatcher('/portal/member/**').hasAuthority('documents:read');
      auth.requestMatcher('/portal/any-role/**').hasAnyRole(['ADMIN', 'AUDITOR']);
      auth.requestMatcher('/portal/any-authority/**').hasAnyAuthority(['documents:read', 'reports:read']);
      auth.requestMatcher('/portal/hierarchy/**').hasRole('USER');
      auth.requestMatcher('/portal/denied/**').denyAll();
      auth.requestMatcher('/portal/access/**').access("hasRole('USER') and hasAuthority('documents:read')");
      auth.anyRequest().authenticated();
    }))
  .build();
  }

  /// Stateless API chain: JWT bearer tokens, CORS, rate limiting and no session.
  @Pod(value: 'portal.apiChain')
  SecurityFilterChain apiChain(JwtTokenProvider jwt, RoleHierarchy hierarchy) => (HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/api/**'))
    ..order(5)
    ..roleHierarchy(hierarchy)
    ..csrf((csrf) => csrf.disable())
    ..cors((cors) => cors.configuration(const CorsConfiguration(
      allowedOrigins: ['https://portal.example.com'],
      allowedMethods: ['GET', 'POST', 'OPTIONS'],
      allowedHeaders: ['Authorization', 'Content-Type', 'X-XSRF-TOKEN'],
      allowCredentials: true,
      maxAgeSeconds: 1800,
    )))
    ..headers(const SecurityHeadersConfig(contentSecurityPolicy: "default-src 'none'"))
    ..sessionManagement((session) => session.sessionCreationPolicy(SessionCreationPolicy.stateless))
    ..exceptionHandling((exceptions) {
      exceptions.authenticationEntryPoint(const BearerAuthenticationEntryPoint(realm: 'portal-api'));
      exceptions.accessDeniedHandler(const JsonAccessDeniedHandler());
    })
    ..oauth2ResourceServer((rs) => rs.jwtTokenProvider(jwt))
    ..authorizeHttpRequests((auth) {
      auth.requestMatchers(['/api/public/**']).permitAll();
      auth.requestMatcher('/api/admin/**').hasRole('ADMIN');
      auth.requestMatcher('/api/reports/**').hasAnyRole(['ADMIN', 'AUDITOR']);
      auth.requestMatcher('/api/authority/**').hasAuthority('documents:read');
      auth.requestMatcher('/api/any-authority/**').hasAnyAuthority(['documents:read', 'reports:read']);
      auth.requestMatcher('/api/access/**').access("hasRole('USER') and hasAuthority('documents:read')");
      auth.requestMatcher('/api/deny/**').denyAll();
      auth.requestMatcher('/api/user-zone/**').hasRole('USER');
      auth.requestMatcher('/api/me').authenticated();
      auth.anyRequest().authenticated();
    }))
  .build();

  /// HTTP Basic chain for the administration console.
  @Pod(value: 'portal.adminChain')
  SecurityFilterChain adminChain(AuthenticationManager manager) => (HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/admin/**'))
    ..order(3)
    ..csrf((csrf) => csrf.disable())
    ..sessionManagement((session) => session.sessionCreationPolicy(SessionCreationPolicy.ifRequired))
    ..headers(const SecurityHeadersConfig())
    ..httpBasic((basic) => basic.realm('portal-admin'))
    ..authenticationManager(manager)
    ..exceptionHandling((exceptions) => exceptions.authenticationEntryPoint(const BasicAuthenticationEntryPoint(realm: 'portal-admin')))
    ..authorizeHttpRequests((auth) => auth.anyRequest().hasRole('ADMIN')))
  .build();

  /// Chain with the framework's delegating entry point, so each request kind
  /// receives its own challenge.
  @Pod(value: 'portal.entryPointChain')
  SecurityFilterChain entryPointChain() => (HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/entrypoint/**'))
    ..order(35)
    ..csrf((csrf) => csrf.disable())
    ..exceptionHandling((exceptions) => exceptions.authenticationEntryPoint(
      DelegatingAuthenticationEntryPoint(
        defaultEntryPoint: const BearerAuthenticationEntryPoint(),
        entryPoints: {
          ((request) => request.getHeaders().getFirst('Accept')?.contains('text/html') ?? false):
              const LoginUrlAuthenticationEntryPoint('/login'),
          ((request) {
            final header = request.getHeaders().getFirst('Authorization');
            if (header == null) return false;
            final separator = header.indexOf(RegExp(r'\s'));
            return separator > 0 && header.substring(0, separator).toLowerCase() == 'basic';
          }): const BasicAuthenticationEntryPoint(),
        },
      ),
    ))
    ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
  .build();

  /// Webhook chain: CSRF exempt for the signed GitHub path only.
  @Pod(value: 'portal.webhookChain')
  SecurityFilterChain webhookChain() => (HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/webhooks/**'))
    ..order(20)
    ..csrf((csrf) {
      csrf.cookieName('XSRF-TOKEN');
      csrf.ignoringRequestMatchers(['/webhooks/github']);
    })
    ..headers(const SecurityHeadersConfig())
    ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
  .build();

  /// Chain that always creates a session, to contrast with `ifRequired`.
  @Pod(value: 'portal.alwaysChain')
  SecurityFilterChain alwaysChain() => (HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/always/**'))
    ..order(25)
    ..csrf((csrf) => csrf.disable())
    ..sessionManagement((session) => session.sessionCreationPolicy(SessionCreationPolicy.always))
    ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
  .build();

  /// Rate-limited chain whose peer is a trusted proxy.
  @Pod(value: 'portal.trustedLimitChain')
  SecurityFilterChain trustedLimitChain() => (HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/limited/trusted/**'))
    ..order(30)
    ..csrf((csrf) => csrf.disable())
    ..rateLimit(const RateLimitConfig(
      capacity: 2,
      refillTokens: 2,
      refillPeriod: Duration(hours: 1),
      trustedProxies: {'127.0.0.1'},
    ))
    ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
  .build();

  /// Rate-limited chain whose peer is not a trusted proxy.
  @Pod(value: 'portal.untrustedLimitChain')
  SecurityFilterChain untrustedLimitChain() => (HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/limited/untrusted/**'))
    ..order(31)
    ..csrf((csrf) => csrf.disable())
    ..rateLimit(const RateLimitConfig(
      capacity: 2,
      refillTokens: 2,
      refillPeriod: Duration(hours: 1),
      trustedProxies: {'10.9.8.7'},
    ))
    ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
  .build();

  /// Header-focused chain using explicit writers.
  @Pod(value: 'portal.headersChain')
  SecurityFilterChain headersChain() => (HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/headers/**'))
    ..order(15)
    ..csrf((csrf) => csrf.disable())
    ..headers(
      const SecurityHeadersConfig(),
      writers: [
        const HstsHeaderWriter('max-age=31536000; includeSubDomains'),
        const StaticHeaderWriter('X-Content-Type-Options', 'nosniff'),
        const StaticHeaderWriter('X-Frame-Options', 'DENY'),
        const StaticHeaderWriter('Referrer-Policy', 'no-referrer'),
        ContentSecurityPolicyHeaderWriter(
          "default-src 'self'; script-src 'nonce-{nonce}'",
          nonceGenerator: () => 'fixed-nonce-value',
        ),
        const StaticHeaderWriter('X-Portal-Writer', 'default-writer'),
      ],
    )
    ..addFilterBefore(AppHeaderFilter(), SecurityHeadersFilter)
    ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
  .build();

  /// Public chain: everything under `/public/**` is open and still receives
  /// the default security headers.
  @Pod(value: 'portal.publicChain')
  SecurityFilterChain publicChain() => (HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/public/**'))
    ..order(50)
    ..csrf((csrf) => csrf.disable())
    ..headers(const SecurityHeadersConfig())
    ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
  .build();

  /// Chain that keeps the default session-id rotation after login.
  ///
  /// Used to prove that the pre-login identifier is rejected afterwards.
  @Pod(value: 'portal.rotationChain')
  SecurityFilterChain rotationChain(AuthenticationManager manager) => (HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/rotation/**'))
    ..order(11)
    ..csrf((csrf) => csrf.disable())
    ..formLogin((form) {
      form.loginPage('/rotation/login');
      form.loginProcessingUrl('/rotation/login');
      form.defaultSuccessUrl('/rotation/who');
      form.permitAll();
    })
    ..authenticationManager(manager)
    ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
  .build();

  /// Chain used by the custom-filter checks.
  @Pod(value: 'portal.filterChain')
  SecurityFilterChain filterChain(AuthenticationManager manager) => (HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/filters/**'))
    ..order(40)
    ..csrf((csrf) => csrf.disable())
    ..authenticationManager(manager)
    ..addFilterBefore(PortalMarkerFilter('before-auth', 'X-Marker-Before'), AuthenticationFilter)
    ..addFilterAfter(PortalMarkerFilter('after-auth', 'X-Marker-After'), AuthenticationFilter)
    ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
  .build();

  /// Opaque-token resource server chain backed by a local introspection endpoint.
  @Pod(value: 'portal.opaqueChain')
  SecurityFilterChain opaqueChain() => (HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/opaque/**'))
    ..order(6)
    ..csrf((csrf) => csrf.disable())
    ..sessionManagement((session) => session.sessionCreationPolicy(SessionCreationPolicy.stateless))
    ..exceptionHandling((exceptions) {
      exceptions.authenticationEntryPoint(const BearerAuthenticationEntryPoint(realm: 'portal-opaque'));
      exceptions.accessDeniedHandler(const JsonAccessDeniedHandler());
    })
    ..oauth2ResourceServer((rs) {
      rs.opaqueToken(DefaultOpaqueTokenIntrospector(
        introspectionUri: FakeServerHolder.introspectionUri ?? Uri.parse('http://127.0.0.1:1/oauth2/introspect'),
        clientId: 'portal-client',
        clientSecret: 'portal-secret',
      ));
      rs.scopeAuthorityPrefix('SCOPE_');
    })
    ..authorizeHttpRequests((auth) {
      auth.requestMatcher('/opaque/public/**').permitAll();
      auth.requestMatcher('/opaque/admin/**').hasRole('ADMIN');
      auth.anyRequest().authenticated();
    }))
  .build();

  /// OAuth2 login chain backed by a local fake authorization server.
  @Pod(value: 'portal.oauth2LoginChain')
  SecurityFilterChain oauth2LoginChain() => (HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/oauth/**'))
    ..order(12)
    ..csrf((csrf) {
      csrf.cookieName(PortalConstants.CSRF_COOKIE);
      csrf.headerName(PortalConstants.CSRF_HEADER);
    })
    ..headers(const SecurityHeadersConfig())
    ..oauth2Login((oauth2) {
      oauth2.clientRegistrationRepository(InMemoryOAuth2ClientRegistrationRepository([
        OAuth2ClientRegistration(
          registrationId: 'portal',
          clientId: 'portal-oauth-client',
          clientSecret: 'portal-oauth-secret',
          redirectUri: Uri.parse('http://127.0.0.1:${FakeServerHolder.appPort}/oauth/login/oauth2/code/portal'),
          scopes: const {'openid', 'profile', 'email'},
          provider: OAuth2ProviderConfiguration(
            name: 'portal',
            authorizationUri: FakeServerHolder.authorizationUri ?? Uri.parse('http://127.0.0.1:1/oauth2/authorize'),
            tokenUri: FakeServerHolder.tokenUri ?? Uri.parse('http://127.0.0.1:1/oauth2/token'),
            issuerUri: FakeServerHolder.issuerUri?.toString(),
          ),
        ),
      ]));
      oauth2.defaultRegistrationId('portal');
      oauth2.authorizationRequestBaseUri('/oauth/authorization');
      oauth2.redirectionEndpointBaseUri('/oauth/login/oauth2/code');
    })
    ..authorizeHttpRequests((auth) {
      auth.requestMatcher('/oauth/public/**').permitAll();
      auth.anyRequest().authenticated();
    }))
  .build();

  /// Session-concurrency chain: only one session per principal.
  @Pod(value: 'portal.concurrencyChain')
  SecurityFilterChain concurrencyChain(AuthenticationManager manager) => (HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/concurrency/**'))
    ..order(13)
    ..csrf((csrf) => csrf.disable())
    ..sessionManagement((session) {
      session.sessionCreationPolicy(SessionCreationPolicy.ifRequired);
      session.maximumSessions(1);
    })
    ..formLogin((form) {
      form.loginPage('/concurrency/login');
      form.loginProcessingUrl('/concurrency/login');
      form.defaultSuccessUrl('/concurrency/who');
      form.permitAll();
    })
    ..authenticationManager(manager)
    ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
  .build();
}
