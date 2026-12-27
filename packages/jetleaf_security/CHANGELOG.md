# Changelog

## Unreleased

### Added

- **HTTP security architecture**: `SecurityConfigurer` with a two-phase `init`/`configure` lifecycle, `SharedObjects`, a configurer registry on `HttpSecurity` (`addConfigurer`, `replaceConfigurer`, `removeConfigurer`), and a public `ObjectPostProcessor` with a no-op default applied to every filter, chain, entry point, denial handler, context repository and authorization manager. Third parties can now add or replace configurers.
- **Web authentication**: form login (`UsernamePasswordAuthenticationFilter`, generated login page, pluggable success/failure handlers), HTTP Basic (`BasicAuthenticationFilter`, `BasicAuthenticationEntryPoint`), logout (`LogoutFilter` with session, context, CSRF, remember-me and cookie handlers), remember-me (hash-based and persistent-token services, `PersistentTokenRepository` with an in-memory default), request cache (`RequestCache`, `SavedRequest`, `HttpSessionRequestCache`, `RequestCacheAwareFilter`), per-scheme `AuthenticationEntryPointResolver`, and the `anonymous(...)` configurer including `disable()`. New `HttpSecurity` DSL: `formLogin`, `httpBasic`, `logout`, `rememberMe`, `requestCache`, `anonymous`.
- **CSRF**: `CsrfTokenRepository` (cookie double-submit default, session-bound, optional HMAC-signed tokens) and `CsrfTokenRequestHandler` (BREACH-resistant XOR masking by default, plain option); configurable parameter name and cookie path/domain/SameSite/HttpOnly/Secure/Max-Age; matcher-based exemptions; rotation and clear hooks; second-filter detection.
- **CORS and headers**: `allowedOriginPatterns` and a pluggable `CorsOriginMatcher`; `HeaderWriter` DSL; `ContentSecurityPolicyHeaderWriter` with a per-response nonce; default `Cache-Control`/`Pragma`/`Expires` writers.
- **Rate limiting**: `RateLimitStore`, `RateLimitBucket`, `RateLimitPolicy`, `RateLimitDecision`, `InMemoryRateLimitStore`, `ClientKeyResolver` and `TrustedProxyClientKeyResolver`.
- **OAuth2 resource server**: `oauth2ResourceServer(...)` DSL for JWT or opaque-token verification, `OpaqueTokenAuthenticationConverter` and `OpaqueTokenAuthenticationProvider`.
- **OAuth2 client engine**: client registration (Google/Apple/GitHub presets) and repositories, authorized-client model, PKCE S256, authorization-request builder with a one-time state store, token exchange/refresh, client-side OIDC ID-token validation, RFC 7662 introspection and RFC 7009 revocation.
- **JOSE**: JWE compact serialization (`RSA-OAEP-256`, `dir`, `A128KW`, `A256KW` with `A128GCM`/`A192GCM`/`A256GCM`), RSA-PSS (`PS256/384/512`), ES256K, OKP/Ed25519 JWK parsing and PEM import, a composable `OAuth2TokenValidator` chain (`JwtValidators`, timestamp/issuer/audience/nonce validators), `JwtAuthenticationConverter`/`JwtGrantedAuthoritiesConverter`, `JwkSource`/`JwkSet`, and JWKS `ETag`/`Cache-Control` handling.
- **Method security**: `@PreFilter`, `@PostFilter`, `@AuthenticationPrincipal`, `@CurrentSecurityContext`, `@SecurityParameter` (formerly `@P`), `@AuthorizeReturnObject`, `MethodSecurityExpressionHandler`/Root, `MethodSecurityArgumentResolver`, `PermissionEvaluator` wiring, meta-annotation and inherited/interface discovery with method-over-class precedence and per-method caching.
- **Domain-object ACLs**: object identity, SID, permission, ACL entry/ACL, repository/service contracts with in-memory defaults, a cache seam, audit, `AclPermissionEvaluator` (implements `PermissionEvaluator` plus an id-based form), an authorization-check helper and an admin service.
- **Additional authentication mechanisms**: X.509 certificate authentication (PEM/DER decoding, validity window, authority mapping, pluggable revocation), CAS 2.0/3.0 ticket validation (HTTP, service and proxy tickets, pluggable response parser), LDAP v3 bind/search over sockets with a BER codec, SAML 2.0 registration/assertion/replay orchestration with a validator contract, and a JAAS control-flag adapter.
- **User details**: `UserDetailsChecker` (`AccountStatusUserDetailsChecker`, `CredentialsExpiredUserDetailsChecker`), `UserCache`/`NullUserCache` and `UserDetailsPasswordService`.
- **Authentication events**: specialized failure events for bad credentials, disabled, locked, expired and credentials-expired accounts.
- **Password encoders**: `SCryptPasswordEncoder`, `NoOpPasswordEncoder`, `Sha256PasswordEncoder`, `Md5PasswordEncoder`, `LdapShaPasswordEncoder`, plus PBKDF2 hash formats and a pepper parameter.

### Changed

- `authenticated()` now accepts remember-me principals, `fullyAuthenticated()` rejects them, and `rememberMe()` accepts only remember-me principals.
- `DelegatingPasswordEncoder` rejects unprefixed hashes unless `defaultPasswordEncoderForMatches` is configured.
- BCrypt verification rejects stored costs above `maxStrength` (default 16); PBKDF2 defaults to 600,000 iterations; Argon2id defaults to parallelism 4 and a 256 MiB memory ceiling.
- `CsrfToken` and `CsrfTokenRepository` collide with `jetleaf_web`'s types of the same name; importers must `hide` one (documented in `lib/filter.dart`).
- The `lib/src` tree is organized into domain subfolders (no single-file folders); public barrels are unchanged. `resources/meta_config/resource_configure.yaml` now declares the security auto-configuration entry points.
- **Naming conventions**: static members use `SCREAMING_CAPS`, accessors are verb-style methods (`obtainContext()`, `updateAuthenticated()`) instead of getters/setters, and container vocabulary is `Pod`/`pod`/`Pods`/`pods` throughout, including `@pod` references in the expression language.
- **Web security extracted**: filters, `HttpSecurity`, policies, request authorization, session context repositories and web auto-configuration moved to the new `jetleaf_web_security` package, and `jetleaf_web` is no longer a dependency. `SecurityAutoConfiguration` now registers only generic Pods; `EnableWebSecurity`, `RequestAuthorizationContext`, `RequestPredicate` and `SecurityContextLoader` are exported from `jetleaf_web_security`.

### Fixed

- **Security context**: `SecurityContextHolder.clearContext()` now detaches the zone binding by repointing it at a fresh empty `SecurityContext` instead of nulling the authentication of the bound instance. A repository may store that same instance, so the persisted context kept a `null` authentication after the request.
- **Sessions and context**: `HttpSession` now shares storage with `dart:io`; the context repository no longer checks the servlet-style `JSESSIONID`; `allowSessionCreation: false` never creates a session; session fixation invalidates the real session and rotates the identifier when the transport can (otherwise the cookie is expired, never faked); `SecurityContextHolderFilter` is once-per-request, clears in `finally` and handles a failed save; `DeferredSecurityContext` memoizes its loader; `SecurityContextHolder` has a read-only unbound fallback, nested inheritance and documented Jetleaf exceptions; `SessionRegistry` prunes expired records and supports a maximum.
- **Method security metadata**: the per-method attribute caches now key on the declaring class as well as the method. `Method` identity in the core does not include its owner, so same-named methods on different controllers could receive each other's `@Secured`/`@RolesAllowed`/`@PostAuthorize` metadata.
- **Authentication core**: `ProviderManager` rejects unauthenticated provider results, erases attempted credentials, rethrows parent account-status exceptions and does not double-publish success; `DaoAuthenticationProvider` unwraps a `UserDetails` principal, runs a dummy hash for unknown users, upgrades hashes and consults a cache with injectable checkers; trust resolution is subclass-aware; token equality no longer depends on mutable flags; `InMemoryUserDetailsManager` returns defensive copies.
- **Authorization**: `hasAnyRole`/`hasAnyAuthority` added; `AuthorizationDecision` supports abstention; request variables resolve from the matched request; `AuthorizationFilter` returns 403 for remember-me and validates terminal rules; role hierarchies parse strictly and support siblings and commas.
- **Filter chain**: dispatch is once-per-request with async/error re-entry handled; chain selection is deterministic; unmatched requests are denied by default; the firewall validates the path before matching and covers encoded variants; context clearing covers every path; the proxy carries an external order; exception translation runs with a bound context, translates through the trust resolver and never rewrites a committed response.
- **JWT**: key-type-appropriate algorithm allowlists by default (asymmetric for JWKS); access-token type enforced; reserved claims cannot be overridden; `crit`/`b64`/`typ` validated; EC points checked on-curve and in-subgroup; JWK filtering never throws; JWKS timeouts, backoff and `ETag`; multiple keys per `kid`; consolidated validators; key-length checks; canonical base64url; generic error messages.
- **OAuth2/OIDC**: nonce required when present (and vice versa), Apple's hashed nonce accepted, `azp` enforced (required for multi-audience tokens), `email_verified` accepts `"true"`, GitHub scope validation and safe email handling, empty `scope` no longer shadows `scp`, explicit asymmetric allowlists and required `iss`/`aud`/`exp`.
- **CORS and headers**: disallowed origins are rejected with 403; wildcard origins with credentials fail fast; `Vary` is appended; HSTS is HTTPS-only; application headers are not overwritten by default.
- **Rate limiting**: buckets key on the transport peer; `X-Forwarded-For` is honored only from trusted proxies (rightmost untrusted hop, validated IPs); configuration is validated; eviction is O(1); `Retry-After` is accurate; preflight is documented as exempt.
- **Crypto**: PBKDF2 bounds salt and derived-key lengths; `matchesAsync` uses exactly the same parameters as `matches`; BCrypt salt decoding fails cleanly instead of dividing by zero.

### Known limitations

- **EdDSA/Ed25519 signing is not implemented**: pointycastle 4.0 ships no Ed25519 primitive, and hand-rolled variable-time arithmetic would leak the signing scalar. OKP keys are parsed, filtered and retained, but cannot sign or verify.
- **SAML 2.0** ships no XML parser or XML-DSig implementation, so `Saml2AssertionValidator` has no default implementation. **CAS 2.0 XML** responses require a user-supplied parser (JSON is bundled). **X.509** has no certificate-chain, CRL or OCSP validation. **LDAP** supports LDAPS and simple bind but not StartTLS or SASL.

## 1.0.3 - 2026-12-23

### Documentation

- **README rewrite**: the security guide was rewritten and condensed.

### Changed

- **Examples**: the example authentication and OAuth2 controllers were updated to the current web API.
- **Dependency alignment**: `jetleaf_core ^2.1.0` and `jetleaf_web ^2.1.2` (compatible with the current workspace versions).

## 1.0.2

### Changed

- **Dependency bump**: Bumped `jetleaf_web: ^2.1.2` alignment release.

## 1.0.1

### Changed

- **Dependency bump**: `jetleaf_web: ^2.1.2`, which updates `jetson: ^2.1.1` to fix response serialization failures (`Incomplete JSON` / `HttpMessageNotWritableException`).

## 1.0.0

Initial stable release of **Jetleaf Security**—bringing Spring-inspired authentication, authorization, session management, and cryptographic security primitives to the Jetleaf framework.

### Features
- **In-House JWT & JWS Engine:** Zero third-party JWT dependencies, powered by a built-in base64url, JWK, and HMAC/RSA/ECDSA JWS engine and validator chain built on `pointycastle` and `crypto`.
- **Typed Authorization Model:** `AuthorizationManager<T>` for fine-grained request and method-level access control.
- **Method Security Interceptors:** `AuthorizationManagerBeforeMethodInterceptor` and `AuthorizationManagerAfterMethodInterceptor` registered automatically as Jetleaf pods (requires `jl build` generated proxies on non-final secured classes).
- **Auto-Configuration:** `SecurityAutoConfiguration` and `MethodSecurityAutoConfiguration` with `@ConditionalOnMissingPod` defaults for out-of-the-box setup and seamless overrides.
- **Multi-Chain Request Filtering:** `FilterChainProxy` supporting ordered multi-chain security selection.
- **Session & Context Management:** Complete `SecurityContextRepository` family, `SessionCreationPolicy` enforcement, `SessionAuthenticationStrategy` implementations, `SessionRegistry`, and `AuthenticationTrustResolver`.
- **Password Encoding:** `DelegatingPasswordEncoder` supporting `{id}` prefix routing and asynchronous hashing APIs.
- **OAuth2 & OIDC Hardening:** Built-in OIDC `nonce` validation (including Google `azp` verification) and strict verified-email checks for GitHub authentication.
- **CSRF & Immutable Auth Primitives:** JSON `403` responses on CSRF denials, immutable `Authentication.authorities` sets, and revoke-only trust semantics.
- **Modular Exports & Test Suite:** Ten focused `lib/` barrel files for selective imports, backed by published cryptographic test vectors and adversarial security tests.

See `README.md` for configuration examples and API conventions.