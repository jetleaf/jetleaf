---
title: API map: which package exports what
description: The post-split home of every public type, grouped by concern and barrel.
---

# API map: which package exports what

This page is the lookup for the security API after the split. `jetleaf_security`
holds the generic engine that does not depend on HTTP, and `jetleaf_web_security`
holds the HTTP enforcement layer built on top of it. Each table below lists the
public types exported by one barrel, so you can decide which import a file needs
before you write it.

Import the barrels at the root of each package's `lib/`, never a `src/` path.
Both aggregate barrels, `package:jetleaf_security/jetleaf_security.dart` and
`package:jetleaf_web_security/jetleaf_web_security.dart`, re-export every barrel
shown here. A declaration whose name starts with `_` is library-private and does
not appear in these tables.

## jetleaf_security

`jetleaf_security` is the generic engine: identity, authentication, authorization, tokens, password hashing and auto-configuration, with no dependency on a request object. The eight barrels below are its whole public surface.

### core

The identity and context foundation. It exports the `Authentication` contract, authorities, `SecurityContext` and `SecurityContextHolder`, user details, and the security exception hierarchy, plus the top-level `checkAuthenticationRevocation` function. Exported by `core.dart`.

| Type | Kind |
| --- | --- |
| `Authentication` | Interface |
| `RememberMeAuthentication` | Interface |
| `AuthenticationTrustResolver` | Interface |
| `AuthenticationTrustResolverImpl` | Class |
| `SecurityException` | Class |
| `AuthenticationException` | Class |
| `BadCredentialsException` | Class |
| `UsernameNotFoundException` | Class |
| `AccountStatusException` | Class |
| `DisabledException` | Class |
| `LockedException` | Class |
| `AccountExpiredException` | Class |
| `CredentialsExpiredException` | Class |
| `AccessDeniedException` | Class |
| `InsufficientAuthenticationException` | Class |
| `InvalidCsrfTokenException` | Class |
| `SecurityRequest` | Interface |
| `SecurityRequestContext` | Interface |
| `GrantedAuthority` | Interface |
| `InMemoryUserDetailsManager` | Class |
| `SecurityContext` | Class |
| `SecurityContextHolder` | Abstract class |
| `SimpleGrantedAuthority` | Class |
| `UserDetails` | Interface |
| `SecurityUser` | Class |
| `UserDetailsChecker` | Interface |
| `AccountStatusUserDetailsChecker` | Class |
| `CredentialsExpiredUserDetailsChecker` | Class |
| `UserCache` | Interface |
| `NullUserCache` | Class |
| `UserDetailsPasswordService` | Interface |
| `UserDetailsService` | Interface |
| `AuthenticationSupplier` | Typedef |

### authentication

The credential-checking pipeline. It exports authentication tokens, providers and managers, outcome events, remember-me and session-registry contracts, and the CAS, JAAS, LDAP, SAML 2.0 and X.509 mechanism families. Exported by `authentication.dart`.

| Type | Kind |
| --- | --- |
| `AnonymousAuthenticationToken` | Class |
| `AnonymousAuthenticationProvider` | Class |
| `AuthenticationEvent` | Sealed class |
| `AuthenticationSuccessEvent` | Class |
| `AuthenticationFailureEvent` | Class |
| `AuthenticationFailureBadCredentialsEvent` | Class |
| `AuthenticationFailureDisabledEvent` | Class |
| `AuthenticationFailureLockedEvent` | Class |
| `AuthenticationFailureExpiredEvent` | Class |
| `AuthenticationFailureCredentialsExpiredEvent` | Class |
| `AuthenticationEventPublisher` | Interface |
| `NoOpAuthenticationEventPublisher` | Class |
| `BusAuthenticationEventPublisher` | Class |
| `AuthenticationManager` | Interface |
| `AuthenticationProvider` | Interface |
| `DaoAuthenticationProvider` | Class |
| `ProviderManager` | Class |
| `RememberMeAuthenticationToken` | Class |
| `RememberMeToken` | Class |
| `PersistentTokenRepository` | Interface |
| `InMemoryTokenRepositoryImpl` | Class |
| `SessionInformation` | Class |
| `SessionRegistry` | Interface |
| `InMemorySessionRegistry` | Class |
| `UsernamePasswordAuthenticationToken` | Class |
| `CasPrincipal` | Class |
| `CasAssertion` | Class |
| `CasAuthoritiesPopulator` | Interface |
| `AttributeCasAuthoritiesPopulator` | Class |
| `CasAuthenticationProvider` | Class |
| `CasServiceTicketAuthenticationToken` | Class |
| `CasAuthenticationException` | Class |
| `CasResponseParser` | Interface |
| `JsonCasResponseParser` | Class |
| `CasProtocolVersion` | Enum |
| `CasTicketValidator` | Interface |
| `DefaultCasTicketValidator` | Class |
| `JaasAuthenticationProvider` | Class |
| `JaasControlFlag` | Enum |
| `JaasLoginModule` | Class |
| `LdapAuthenticationToken` | Class |
| `LdapUserSearch` | Interface |
| `FilterLdapUserSearch` | Class |
| `LdapUserDetailsMapper` | Interface |
| `AttributeLdapUserDetailsMapper` | Class |
| `LdapAuthenticationProvider` | Class |
| `LdapBerElement` | Class |
| `LdapBerReader` | Class |
| `LdapBerWriter` | Class |
| `LdapSearchScope` | Enum |
| `LdapEntry` | Class |
| `LdapConnection` | Interface |
| `LdapConnectionFactory` | Interface |
| `SocketLdapConnectionFactory` | Class |
| `SocketLdapConnection` | Class |
| `LdapException` | Class |
| `LdapProtocolException` | Class |
| `LdapBindException` | Class |
| `LdapSearchException` | Class |
| `LdapFilter` | Interface |
| `LdapEqualityFilter` | Class |
| `LdapPresenceFilter` | Class |
| `LdapAndFilter` | Class |
| `LdapOrFilter` | Class |
| `LdapNotFilter` | Class |
| `Saml2Assertion` | Class |
| `Saml2AuthenticationException` | Class |
| `Saml2AssertionValidator` | Interface |
| `Saml2AuthenticationToken` | Class |
| `Saml2AuthoritiesMapper` | Interface |
| `AttributeSaml2AuthoritiesMapper` | Class |
| `Saml2AuthenticationProvider` | Class |
| `Saml2RelyingPartyRegistration` | Class |
| `Saml2RelyingPartyRegistrationRepository` | Interface |
| `InMemorySaml2RelyingPartyRegistrationRepository` | Class |
| `Saml2ReplayCache` | Interface |
| `InMemorySaml2ReplayCache` | Class |
| `X509AuthenticationProvider` | Class |
| `X509AuthenticationToken` | Class |
| `X509AuthorityMapper` | Interface |
| `SubjectAttributeX509AuthorityMapper` | Class |
| `X509Certificate` | Class |
| `X509CertificateDecoder` | Interface |
| `Asn1X509CertificateDecoder` | Class |
| `X509CertificateException` | Class |
| `X509ObjectIdentifiers` | Abstract class |
| `X509NameAttribute` | Class |
| `X509DistinguishedName` | Class |
| `X509RevocationChecker` | Interface |
| `NoOpX509RevocationChecker` | Class |

### authorization

The decision engine, expression language, domain-object ACLs and method security. It exports `AuthorizationManager` and its implementations, the expression parser and handler, the ACL model, and the method-security metadata sources and interceptors, plus the top-level `bindMethodArguments` function. Exported by `authorization.dart`.

| Type | Kind |
| --- | --- |
| `Acl` | Class |
| `AclAdminService` | Interface |
| `DefaultAclAdminService` | Class |
| `AclAuditKind` | Enum |
| `AclAuditEvent` | Class |
| `AclAuditor` | Interface |
| `NoOpAclAuditor` | Class |
| `AclAuthorizationCheck` | Class |
| `AclCache` | Interface |
| `NoOpAclCache` | Class |
| `CachingAclService` | Class |
| `AccessControlEntry` | Interface |
| `AclEntry` | Class |
| `AclPermissionEvaluator` | Class |
| `AclRepository` | Interface |
| `InMemoryAclRepository` | Class |
| `AclService` | Interface |
| `InMemoryAclService` | Class |
| `ObjectIdentity` | Interface |
| `SimpleObjectIdentity` | Class |
| `ObjectIdentityResolver` | Interface |
| `DefaultObjectIdentityResolver` | Class |
| `Permission` | Interface |
| `BasicPermission` | Class |
| `CumulativePermission` | Class |
| `Sid` | Interface |
| `PrincipalSid` | Class |
| `AuthoritySid` | Class |
| `SidResolver` | Interface |
| `AuthenticationSidResolver` | Class |
| `AuthenticatedAuthorizationManager` | Class |
| `AuthorityAuthorizationManager` | Class |
| `AuthorizationDecision` | Class |
| `AuthorizationManager` | Interface |
| `AuthorizationManagers` | Abstract class |
| `PermitAllAuthorizationManager` | Class |
| `DenyAllAuthorizationManager` | Class |
| `SecurityExpressionPropertyResolver` | Interface |
| `SecurityExpressionPropertyResolvers` | Abstract class |
| `SecurityExpressionHandler` | Class |
| `ExpressionAuthorizationManager` | Class |
| `SecurityExpressionContext` | Class |
| `PermissionEvaluator` | Interface |
| `DenyAllPermissionEvaluator` | Class |
| `SecurityExpressionType` | Class |
| `SecurityExpressionParser` | Class |
| `EnablementAwareMethodSecurityMetadataSource` | Class |
| `MethodAuthorizationContext` | Class |
| `PreAuthorizeAuthorizationManager` | Class |
| `PostAuthorizeAuthorizationManager` | Class |
| `SecuredAuthorizationManager` | Class |
| `Jsr250AuthorizationManager` | Class |
| `MethodSecurityExpressionAuthorizationManager` | Class |
| `AuthorizationManagerBeforeMethodInterceptor` | Class |
| `AuthorizationManagerAfterMethodInterceptor` | Class |
| `MethodSecurityMetadataSource` | Interface |
| `PrePostAnnotationSecurityMetadataSource` | Class |
| `MethodSecurityInterceptor` | Class |
| `RoleHierarchy` | Class |
| `ExpressionContextFactory` | Typedef |
| `MethodInvocationSupplier` | Typedef |

### annotation

The declarative guards. It exports the method-security annotations and `EnableMethodSecurity`; web security enablement lives in `jetleaf_web_security`. Exported by `annotation.dart`.

| Type | Kind |
| --- | --- |
| `PreAuthorize` | Class |
| `PostAuthorize` | Class |
| `PreFilter` | Class |
| `PostFilter` | Class |
| `Secured` | Class |
| `RolesAllowed` | Class |
| `SecurityParameter` | Class |
| `AuthenticationPrincipal` | Class |
| `CurrentSecurityContext` | Class |
| `AuthorizeReturnObject` | Class |
| `EnableMethodSecurity` | Class |

### crypto

Password hashing. It exports `PasswordEncoder`, the concrete encoders, `DelegatingPasswordEncoder` and `PasswordEncoderFactories`. `constantTimeEquals`, a top-level function in the same file as `PasswordEncoder`, is exported too. Exported by `crypto.dart`.

| Type | Kind |
| --- | --- |
| `Argon2idPasswordEncoder` | Class |
| `BCryptPasswordEncoder` | Class |
| `DelegatingPasswordEncoder` | Class |
| `LdapShaPasswordEncoder` | Class |
| `Md5PasswordEncoder` | Class |
| `NoOpPasswordEncoder` | Class |
| `PasswordEncoder` | Interface |
| `PasswordEncoderFactories` | Abstract class |
| `Pbkdf2HashFormat` | Enum |
| `Pbkdf2PasswordEncoder` | Class |
| `SCryptPasswordEncoder` | Class |
| `Sha256PasswordEncoder` | Class |

### jwt

The JWT/JWS/JWE toolkit. It exports claims and authentication tokens, keys and algorithms, JWK and JWKS sources, encoders and decoders, validators, crypto primitives and `JwtTokenProvider`. Exported by `jwt.dart`.

| Type | Kind |
| --- | --- |
| `JweAlgorithms` | Abstract class |
| `JweCrypto` | Abstract class |
| `JweDecoder` | Interface |
| `DartJweDecoder` | Class |
| `JweEncoder` | Interface |
| `DartJweEncoder` | Class |
| `Jwk` | Class |
| `JwkSet` | Class |
| `JwkSource` | Interface |
| `JwkSetSource` | Interface |
| `RemoteJwkSetSource` | Class |
| `StaticJwkSetSource` | Class |
| `JwsAlgorithms` | Abstract class |
| `JwtAuthenticationToken` | Class |
| `JwtGrantedAuthoritiesConverter` | Interface |
| `DefaultJwtGrantedAuthoritiesConverter` | Class |
| `JwtAuthenticationConverter` | Interface |
| `DefaultJwtAuthenticationConverter` | Class |
| `JwtBase64Url` | Abstract class |
| `JwtClaimsSet` | Class |
| `JwtCrypto` | Abstract class |
| `JwtDecoder` | Interface |
| `DartJwtDecoder` | Class |
| `JwtEncoder` | Interface |
| `DartJwtEncoder` | Class |
| `JwtKey` | Sealed class |
| `JwtSecretKey` | Class |
| `JwtRsaKey` | Class |
| `JwtEcKey` | Class |
| `JwtTokenProvider` | Class |
| `JwtValidationException` | Class |
| `OAuth2Error` | Class |
| `OAuth2TokenValidatorResult` | Class |
| `OAuth2TokenValidator` | Interface |
| `DelegatingOAuth2TokenValidator` | Class |
| `JwtTimestampValidator` | Class |
| `JwtIssuerValidator` | Class |
| `JwtAudienceValidator` | Class |
| `JwtNonceValidator` | Class |
| `JwtValidators` | Abstract class |
| `JwtValidator` | Class |
| `ClaimsValidator` | Typedef |

### oauth2

OAuth2 and OIDC. It exports provider principals, the resource server, the client engine, and the Apple, GitHub and Google provider verifiers. Exported by `oauth2.dart`.

| Type | Kind |
| --- | --- |
| `OAuth2AccessTokenResponseClient` | Interface |
| `DefaultOAuth2AccessTokenResponseClient` | Class |
| `OAuth2AuthorizationException` | Class |
| `OAuth2AuthorizationState` | Class |
| `OAuth2AuthorizationStateStore` | Interface |
| `InMemoryOAuth2AuthorizationStateStore` | Class |
| `OAuth2AuthorizationRequest` | Class |
| `OAuth2AuthorizationRequestBuilder` | Class |
| `OAuth2AccessToken` | Class |
| `OAuth2RefreshToken` | Class |
| `OAuth2AuthorizedClient` | Class |
| `OAuth2AuthorizedClientRepository` | Interface |
| `InMemoryOAuth2AuthorizedClientRepository` | Class |
| `AuthorizationGrantType` | Enum |
| `OAuth2ClientAuthenticationMethod` | Enum |
| `OAuth2ProviderConfiguration` | Class |
| `OAuth2ClientRegistration` | Class |
| `OAuth2ClientRegistrationRepository` | Interface |
| `InMemoryOAuth2ClientRegistrationRepository` | Class |
| `OAuth2IdTokenValidator` | Interface |
| `DefaultOAuth2IdTokenValidator` | Class |
| `OAuth2TokenResponse` | Class |
| `OAuth2TokenRevocationClient` | Interface |
| `DefaultOAuth2TokenRevocationClient` | Class |
| `OAuth2TokenIntrospection` | Class |
| `OpaqueTokenIntrospector` | Interface |
| `DefaultOpaqueTokenIntrospector` | Class |
| `OpaqueTokenAuthenticationToken` | Class |
| `OpaqueTokenAuthenticationProvider` | Class |
| `PkceCode` | Class |
| `PkceGenerator` | Interface |
| `DefaultPkceGenerator` | Class |
| `OAuth2AuthenticationToken` | Class |
| `OAuth2ResourceServer` | Class |
| `OAuth2User` | Class |
| `OidcIdToken` | Class |
| `OidcIdTokenValidator` | Interface |
| `DefaultOidcIdTokenValidator` | Class |
| `OidcIdTokenVerifier` | Interface |
| `AppleOAuth2Provider` | Class |
| `GitHubUserInfoValidator` | Interface |
| `GitHubScopeValidator` | Class |
| `GitHubOAuth2Provider` | Class |
| `GoogleOAuth2Provider` | Class |

### config

Auto-configuration for the generic engine. It exports `SecurityAutoConfiguration`, `MethodSecurityAutoConfiguration`, their post-processors and `PodOverride`. Exported by `config.dart`.

| Type | Kind |
| --- | --- |
| `MethodSecurityAutoConfiguration` | Class |
| `MethodSecurityEnablementPodFactoryPostProcessor` | Class |
| `SecurityAutoConfiguration` | Class |
| `PodOverride` | Class |
| `SecurityPodOverridePostProcessor` | Class |

## jetleaf_web_security

`jetleaf_web_security` is the HTTP enforcement layer. It depends on `jetleaf_web`
for the request, response and filter contracts and on `jetleaf_security` for the
identity and decision model, and it never re-exports the generic layer. Its seven
barrels are the whole public surface.

### filter

The filter pipeline and browser protections. It exports the chain contracts and proxy, request matchers, the authentication and protection filters, the OAuth2 login filters with their session-backed repositories, the CSRF model, request caching, context binding, exception translation and authorization. Exported by `filter.dart`.

| Type | Kind |
| --- | --- |
| `AnonymousAuthenticationFilter` | Class |
| `AuthenticationConverter` | Interface |
| `BearerTokenAuthenticationConverter` | Class |
| `BasicAuthenticationConverter` | Class |
| `OpaqueTokenAuthenticationConverter` | Class |
| `AuthenticationFilter` | Class |
| `AuthenticationFilterOrders` | Abstract class |
| `AuthenticationSuccessHandler` | Interface |
| `AuthenticationFailureHandler` | Interface |
| `SimpleUrlAuthenticationSuccessHandler` | Class |
| `SavedRequestAwareAuthenticationSuccessHandler` | Class |
| `SimpleUrlAuthenticationFailureHandler` | Class |
| `AuthenticationEntryPointFailureHandler` | Class |
| `AuthorizationRule` | Class |
| `AuthorizationFilter` | Class |
| `BasicAuthenticationFilter` | Class |
| `CorsFilter` | Class |
| `CspNonceGenerator` | Typedef |
| `ContentSecurityPolicyHeaderWriter` | Class |
| `CsrfFilter` | Class |
| `CsrfToken` | Class |
| `CsrfTokenRepository` | Abstract class |
| `CookieCsrfTokenRepository` | Class |
| `SessionCsrfTokenRepository` | Class |
| `CsrfTokenRequestHandler` | Interface |
| `PlainCsrfTokenRequestHandler` | Class |
| `XorCsrfTokenRequestHandler` | Class |
| `CsrfTokenSigner` | Interface |
| `HmacCsrfTokenSigner` | Class |
| `DefaultLoginPageGeneratingFilter` | Class |
| `ExceptionTranslationFilter` | Class |
| `FilterChainProxy` | Class |
| `SecurityFilterOrders` | Abstract class |
| `HeaderWriter` | Interface |
| `StaticHeaderWriter` | Class |
| `HstsHeaderWriter` | Class |
| `LogoutHandler` | Interface |
| `LogoutSuccessHandler` | Interface |
| `SecurityContextLogoutHandler` | Class |
| `CookieClearingLogoutHandler` | Class |
| `CsrfLogoutHandler` | Class |
| `RememberMeLogoutHandler` | Class |
| `SimpleUrlLogoutSuccessHandler` | Class |
| `LogoutFilter` | Class |
| `OAuth2AuthorizationRequestRedirectFilter` | Class |
| `OAuth2AuthorizationRequestRepository` | Interface |
| `HttpSessionOAuth2AuthorizationRequestRepository` | Class |
| `HttpSessionOAuth2AuthorizationStateStore` | Class |
| `HttpSessionOAuth2AuthorizedClientRepository` | Class |
| `OAuth2FilterOrders` | Abstract class |
| `OAuth2LoginAuthenticationFilter` | Class |
| `OAuth2UserAuthoritiesMapper` | Interface |
| `SimpleOAuth2UserAuthoritiesMapper` | Class |
| `RateLimitConfig` | Class |
| `RateLimitBucket` | Class |
| `RateLimitPolicy` | Class |
| `RateLimitDecision` | Class |
| `RateLimitStore` | Interface |
| `InMemoryRateLimitStore` | Class |
| `ClientKeyResolver` | Interface |
| `TrustedProxyClientKeyResolver` | Class |
| `RateLimitingFilter` | Class |
| `RememberMeAuthenticationFilter` | Class |
| `SavedRequest` | Class |
| `RequestCache` | Interface |
| `NullRequestCache` | Class |
| `HttpSessionRequestCache` | Class |
| `RequestCacheAwareFilter` | Class |
| `UsernamePasswordAuthenticationFilter` | Class |
| `SecurityContextHolderFilter` | Class |
| `SecurityExceptionResolver` | Class |
| `SessionManagementFilter` | Class |
| `SecurityFilter` | Abstract class |
| `SecurityRequestFirewall` | Class |
| `RequestMatcher` | Interface |
| `AnyRequestMatcher` | Class |
| `PathPatternMatcher` | Class |
| `SecurityFilterChain` | Class |
| `SecurityHeadersConfig` | Class |
| `SecurityHeadersFilter` | Class |
| `ClientKeyExtractor` | Typedef |
| `ClockSupplier` | Typedef |

### config

The `HttpSecurity` DSL and its configurers. It exports the builder, the configurer registry, the policy values (`CorsConfiguration`, `CsrfConfiguration`, `SessionCreationPolicy`) and `WebSecurityAutoConfiguration`. Exported by `config.dart`.

| Type | Kind |
| --- | --- |
| `WebSecurityAutoConfiguration` | Class |
| `AnonymousConfigurer` | Class |
| `AuthenticationConfigurerOrders` | Abstract class |
| `FormLoginConfigurer` | Class |
| `HttpBasicConfigurer` | Class |
| `LogoutConfigurer` | Class |
| `RememberMeConfigurer` | Class |
| `RequestCacheConfigurer` | Class |
| `AuthorizeHttpRequestsConfigurer` | Class |
| `AuthorizedUrl` | Class |
| `CsrfConfigurer` | Class |
| `CorsConfigurer` | Class |
| `ExceptionHandlingConfigurer` | Class |
| `HeadersConfigurer` | Class |
| `RateLimitConfigurer` | Class |
| `AuthenticationManagerConfigurer` | Class |
| `OAuth2ResourceServerConfigurer` | Class |
| `OAuth2LoginConfigurer` | Class |
| `SessionManagementConfigurerDsl` | Extension |
| `HttpSecurity` | Class |
| `ObjectPostProcessor` | Interface |
| `ObjectPostProcessorImpl` | Class |
| `SecurityBuilder` | Interface |
| `SecurityConfigurer` | Abstract class |
| `SecurityConfigurerOrders` | Abstract class |
| `SecurityFilterChainBuilder` | Class |
| `SharedObjects` | Class |
| `Configurer` | Typedef |
| `CorsOriginMatcher` | Interface |
| `DefaultCorsOriginMatcher` | Class |
| `CorsConfiguration` | Class |
| `CsrfConfiguration` | Class |
| `SessionCreationPolicy` | Enum |
| `SessionManagementConfigurer` | Class |
| `SessionCreationFilter` | Class |

### web annotation

Web security enablement. The `annotation.dart` file declares `EnableWebSecurity` directly rather than re-exporting another file. Exported by `annotation.dart`.

| Type | Kind |
| --- | --- |
| `EnableWebSecurity` | Class |

### core

Web-bound context storage. It exports the `SecurityContextRepository` contract, its session and null implementations, `DeferredSecurityContext` and the `SecurityContextLoader` typedef. Exported by `core.dart`.

| Type | Kind |
| --- | --- |
| `HttpSessionSecurityContextRepository` | Class |
| `NullSecurityContextRepository` | Class |
| `DeferredSecurityContext` | Class |
| `SecurityContextRepository` | Interface |
| `SecurityContextLoader` | Typedef |

### authentication

Authentication pieces that need a request or response. It exports remember-me services, session authentication strategies and the client-certificate extractor. Exported by `authentication.dart`.

| Type | Kind |
| --- | --- |
| `RememberMeServices` | Interface |
| `AbstractRememberMeServices` | Abstract class |
| `TokenBasedRememberMeServices` | Class |
| `PersistentTokenBasedRememberMeServices` | Class |
| `SessionAuthenticationStrategy` | Interface |
| `NullAuthenticatedSessionStrategy` | Class |
| `CompositeSessionAuthenticationStrategy` | Class |
| `RegisterSessionAuthenticationStrategy` | Class |
| `ConcurrentSessionControlAuthenticationStrategy` | Class |
| `ChangeSessionIdAuthenticationStrategy` | Class |
| `SessionFixationProtectionStrategy` | Class |
| `ClientCertificateExtractor` | Interface |
| `HeaderClientCertificateExtractor` | Class |
| `StaticClientCertificateExtractor` | Class |

### authorization

Request-level authorization. It exports `RequestAuthorizationContext`, the `RequestPredicate` typedef, the matcher-delegating manager, entry points and denial handlers. Exported by `authorization.dart`.

| Type | Kind |
| --- | --- |
| `AccessDeniedHandler` | Interface |
| `JsonAccessDeniedHandler` | Class |
| `AuthenticationEntryPoint` | Interface |
| `BearerAuthenticationEntryPoint` | Class |
| `AuthenticationEntryPointResolver` | Interface |
| `EntryPointMatcher` | Typedef |
| `DelegatingAuthenticationEntryPoint` | Class |
| `BasicAuthenticationEntryPoint` | Class |
| `LoginUrlAuthenticationEntryPoint` | Class |
| `RequestAuthorizationEntry` | Class |
| `RequestMatcherDelegatingAuthorizationManager` | Class |
| `RequestAuthorizationContext` | Class |
| `ServerHttpSecurityRequest` | Class |
| `RequestPredicate` | Typedef |

## Types that moved in the split

Web security was extracted from `jetleaf_security` into `jetleaf_web_security`,
and `jetleaf_security` no longer depends on `jetleaf_web`. The generic contracts
stayed behind; the HTTP adapters, the DSL and the filter chain moved. The table
groups representative types by concern; the barrel column is exact, and the
type tables above are the full list.

| Concern | Representative types | Now in |
| --- | --- | --- |
| Filter pipeline | `SecurityFilter`, `SecurityFilterChain`, `FilterChainProxy`, `SecurityFilterOrders`, `SecurityRequestFirewall` | `filter.dart` |
| Request matching | `RequestMatcher`, `AnyRequestMatcher`, `PathPatternMatcher` | `filter.dart` |
| CSRF | `CsrfFilter`, `CsrfToken`, `CsrfTokenRepository`, `CsrfTokenRequestHandler`, `CsrfTokenSigner` | `filter.dart` |
| CORS and headers | `CorsFilter`, `SecurityHeadersFilter`, `HeaderWriter`, `ContentSecurityPolicyHeaderWriter` | `filter.dart` |
| Rate limiting | `RateLimitingFilter`, `RateLimitConfig`, `RateLimitStore`, `ClientKeyResolver` | `filter.dart` |
| Authentication filters | `AuthenticationFilter`, `UsernamePasswordAuthenticationFilter`, `BasicAuthenticationFilter`, `AnonymousAuthenticationFilter`, `LogoutFilter`, `RememberMeAuthenticationFilter` | `filter.dart` |
| Context and translation | `SecurityContextHolderFilter`, `ExceptionTranslationFilter`, `AuthorizationFilter` | `filter.dart` |
| DSL and configurers | `HttpSecurity`, `SecurityFilterChainBuilder`, `SharedObjects`, `SecurityConfigurer`, `CsrfConfigurer` | `config.dart` |
| Policy values | `CorsConfiguration`, `CsrfConfiguration`, `SessionCreationPolicy` | `config.dart` |
| Web auto-configuration | `WebSecurityAutoConfiguration` | `config.dart` |
| Session context | `SecurityContextRepository`, `HttpSessionSecurityContextRepository`, `NullSecurityContextRepository`, `DeferredSecurityContext`, `SecurityContextLoader` | `core.dart` |
| Request authorization | `RequestAuthorizationContext`, `RequestPredicate`, `RequestMatcherDelegatingAuthorizationManager`, `AuthenticationEntryPoint`, `AccessDeniedHandler` | `authorization.dart` |
| Web authentication adapters | `RememberMeServices`, `SessionAuthenticationStrategy`, `SessionFixationProtectionStrategy`, `X509CertificateExtractor` | `authentication.dart` |
| Enablement | `EnableWebSecurity` | `annotation.dart` |

If a type you imported from `jetleaf_security` before the split is missing, check
the `jetleaf_web_security` tables above before assuming it was removed.

## Types with the same name in jetleaf_web

`jetleaf_web` has its own CSRF and CORS implementations, and five names exist in
both packages as different declarations. Importing `package:jetleaf_web/jetleaf_web.dart`
and a `jetleaf_web_security` barrel together makes each unqualified name
ambiguous.

| Name | In `jetleaf_web` | In `jetleaf_web_security` | Difference |
| --- | --- | --- | --- |
| `CsrfToken` | `csrf.dart` | `filter.dart` | The web token exposes `getToken()`, `getHeaderName()` and `getParameterName()`; the security token has `token`, `headerName` and `parameterName` fields plus `withToken`. |
| `CsrfTokenRepository` | `csrf.dart` | `filter.dart` | Two unrelated repository contracts: the web request-attribute model and the security cookie/session model. |
| `CsrfFilter` | `csrf.dart` | `filter.dart` | The web filter is disabled unless `jetleaf.web.csrf.enabled=true`; the security filter is enabled by default with a cookie repository. |
| `CorsConfiguration` | `cors.dart` | `config.dart` | The web CORS model and the security policy value are separate classes. |
| `CorsFilter` | `cors.dart` | `filter.dart` | Two separate filters built on those separate configurations. |

:::caution
Both CSRF filters also use the `_csrf` request attribute. The security filter
leaves a request alone when another CSRF implementation has already set that
attribute, so running both can silently hand validation to the other one with a
different token model. Pick one implementation.
:::

## Import cheat sheet

The sample imports one barrel per concern. The `hide` on `jetleaf_web` is what
resolves the five shared names; drop it when you do not import `jetleaf_web`
directly, and keep only the names you actually reference.

```dart title="lib/security_imports.dart"
// Generic engine: identity, context and exceptions.
import 'package:jetleaf_security/core.dart';

// Credential checking: tokens, providers, managers and events.
import 'package:jetleaf_security/authentication.dart';

// Decisions, expressions, ACLs and method interception.
import 'package:jetleaf_security/authorization.dart';

// @PreAuthorize, @PostAuthorize, @Secured, @RolesAllowed.
import 'package:jetleaf_security/annotation.dart';

// Password hashing.
import 'package:jetleaf_security/crypto.dart';

// JWS/JWE codecs, keys, claims and JwtTokenProvider.
import 'package:jetleaf_security/jwt.dart';

// Resource server, OAuth2 client and provider verifiers.
import 'package:jetleaf_security/oauth2.dart';

// Auto-configuration classes.
import 'package:jetleaf_security/config.dart';

// HTTP enforcement: filters, the DSL, policies and authorization.
// Hide the jetleaf_web copies of the five colliding names.
import 'package:jetleaf_web/jetleaf_web.dart'
    hide CorsConfiguration,
        CorsFilter,
        CsrfFilter,
        CsrfToken,
        CsrfTokenRepository;
import 'package:jetleaf_web_security/jetleaf_web_security.dart';
```

When you need both copies, prefix one import instead of hiding:
`import 'package:jetleaf_web/jetleaf_web.dart' as web;` and refer to
`web.CsrfToken`.

The package maps are [The jetleaf_security package](../jetleaf-security/index.md)
and [The jetleaf_web_security package](../jetleaf-web-security/index.md); the
collision is covered in full in [CSRF protection](../jetleaf-web-security/csrf.md),
and the chain in [The security filter chain](../jetleaf-web-security/filter-chain.md)
and [The HttpSecurity DSL](../jetleaf-web-security/http-security-dsl.md).
