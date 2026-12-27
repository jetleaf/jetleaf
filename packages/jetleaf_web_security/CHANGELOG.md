## 1.0.0

### Added

- Initial release: web security extracted from `jetleaf_security`, depending on
  `jetleaf_web` and `jetleaf_security`.
- Filter pipeline: `SecurityFilter`, `SecurityFilterChain`, `FilterChainProxy`
  and the authentication, CSRF, CORS, header, rate-limiting, request-cache,
  session and exception-translation filters.
- HTTP security DSL and configurers (`HttpSecurity`, `SecurityFilterChainBuilder`,
  form login, HTTP basic, anonymous, logout, remember-me, request cache).
- Policies: `CorsConfiguration`, `CsrfConfiguration`, `SessionCreationPolicy`
  and the session management filter.
- Request-bound authorization: `RequestAuthorizationContext`,
  `RequestPredicate`, `RequestMatcherDelegatingAuthorizationManager`, entry
  points and access-denied handlers.
- Session context repositories and `SecurityContextLoader`.
- Remember-me services, session authentication strategies and the X.509
  certificate extractor.
- `WebSecurityAutoConfiguration` with the default context repository, filter
  chain, proxy, entry point, denial handler, exception resolver and its Pod
  override post-processor.
- OAuth2/OIDC login: `OAuth2AuthorizationRequestRedirectFilter` starts a login
  at `/oauth2/authorization/{registrationId}` with state, PKCE and an OIDC
  nonce, and `OAuth2LoginAuthenticationFilter` completes it at
  `/login/oauth2/code/{registrationId}` by consuming the state once, redeeming
  the code, validating the ID token, mapping authorities and establishing an
  `OAuth2AuthenticationToken`. Wire it with `HttpSecurity.oauth2Login(...)`;
  session-backed defaults exist for the pending request, the PKCE/nonce state
  and authorized clients, and every collaborator is replaceable.
- Source follows the project conventions: `SCREAMING_CAPS` static members,
  verb-style accessor methods, and `Pod` terminology throughout.

### Fixed

- **Session context persistence**: `SecurityContextHolderFilter` now saves the
  context still bound to the zone before clearing it, and
  `SecurityContextHolder.clearContext()` detaches the binding instead of
  mutating the stored instance. Session-backed authentication now survives both
  a successful request and one that throws.
