---
title: Authentication and authorization
description: Add username/password login, JWT access and refresh tokens, stateless filter chains, method security, and security auditing to a Jetleaf API.
---

# Authentication and authorization

This guide adds authentication and authorization to the blog API from the previous tutorial. Users log in with a username and password, receive a short-lived JWT access token and a longer-lived refresh token, and call protected endpoints with `Authorization: Bearer <token>`.

The guide covers:

1. Password hashing and user storage
2. JWT issuing and verification
3. Login, refresh, and current-user endpoints
4. Separate public and protected filter chains
5. Method-level authorization with roles

For the complete API surface, see the [Security module reference](../ecosystem/security.md).

## 1. Add the security annotations

Add `jetleaf_security` to `pubspec.yaml`:

```yaml title="pubspec.yaml"
dependencies:
  jetleaf: ^2.1.2
  jetleaf_web: ^2.1.2
  jetleaf_security: ^1.0.2
```

```bash
dart pub get
```

Enable web security and method security on the application class:

```dart title="lib/src/blog_application.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

@EnableWebSecurity()
@EnableMethodSecurity()
@JetleafApplicationStarter()
class BlogApplication {}
```

- `@EnableWebSecurity()` installs the filter-chain infrastructure. Your `@Pod SecurityFilterChain` beans are discovered automatically by the framework's `FilterChainProxy`.
- `@EnableMethodSecurity()` activates `@PreAuthorize`, `@PostAuthorize`, `@Secured`, and `@RolesAllowed` on pod methods.
- Run `jl build` after adding or changing security annotations so generated proxies include the intercepted methods.

## 2. Wire passwords, users, and tokens

Create a `SecurityConfig` configuration class. It exposes the `PasswordEncoder`, the `UserDetailsService`, a `JwtTokenProvider`, and the `AuthenticationManager` that ties them together.

```dart title="lib/src/config/security_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/value.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/config.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class SecurityConfig {
  @Pod()
  PasswordEncoder passwordEncoder() =>
      PasswordEncoderFactories.createDelegatingPasswordEncoder();

  @Pod()
  UserDetailsService userDetailsService(PasswordEncoder encoder) =>
      InMemoryUserDetailsManager([
        SecurityUser.withRoles(
          username: 'alice',
          password: encoder.encode('correct horse battery staple'),
          roles: const ['ADMIN'],
        ),
        SecurityUser.withRoles(
          username: 'bob',
          password: encoder.encode('hunter2'),
          roles: const ['AUTHOR'],
        ),
      ]);

  @Pod()
  JwtTokenProvider jwtTokenProvider(
    @Value('#{security.jwt.secret}') String secret,
  ) =>
      JwtTokenProvider.hmac(
        secret: secret,
        issuer: 'https://auth.example.com',
        audience: 'blog-api',
        accessTokenExpiration: const Duration(minutes: 15),
        refreshTokenExpiration: const Duration(days: 7),
      );

  @Pod()
  AuthenticationManager authenticationManager(
    UserDetailsService users,
    PasswordEncoder encoder,
    JwtTokenProvider jwt,
    AuthenticationEventPublisher events,
  ) =>
      ProviderManager(
        [
          DaoAuthenticationProvider(
            userDetailsService: users,
            passwordEncoder: encoder,
          ),
          // Handles `Authorization: Bearer <token>` requests.
          jwt,
        ],
        eventPublisher: events,
      );
}
```

### Password hashing

`PasswordEncoderFactories.createDelegatingPasswordEncoder()` produces `{id}`-prefixed hashes so algorithms can be upgraded over time:

```dart
final encoder = PasswordEncoderFactories.createDelegatingPasswordEncoder();

final hash = encoder.encode('correct horse battery staple'); // {bcrypt}...

encoder.matches('correct horse battery staple', hash); // true
encoder.matches('wrong', hash);                         // false
```

Supported algorithms include Argon2id, BCrypt, and PBKDF2. Use `encodeAsync` and `matchesAsync` when hashing on the request path to keep expensive derivation off the main isolate.

### Loading users from a database

`InMemoryUserDetailsManager` is convenient for local development and tests. For real applications, implement `UserDetailsService` against your repository:

```dart
@Service()
class DatabaseUserDetailsService implements UserDetailsService {
  final UserAccountRepository _users;

  DatabaseUserDetailsService(this._users);

  @override
  Future<UserDetails> loadUserByUsername(String username) async {
    final account = await _users.findByUsername(username);
    if (account == null) {
      throw UsernameNotFoundException(username);
    }

    return SecurityUser.withRoles(
      username: account.username,
      password: account.passwordHash,
      roles: account.roles,
      isAccountNonLocked: !account.locked,
    );
  }
}
```

Return a `SecurityUser` carrying the stored hash; `DaoAuthenticationProvider` verifies the submitted password against it with the configured `PasswordEncoder`.

### JWT signing

`JwtTokenProvider.hmac` signs and verifies tokens with HS256. Issuer and audience are enforced on every verification, so tokens minted for another service or environment are rejected. Keep the signing secret out of source control; inject it through configuration (for example, an environment variable mapped to `security.jwt.secret`).

## 3. Issue and refresh tokens

Create a `TokenService` that wraps token issuance and rotation.

```dart title="lib/src/services/token_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class TokenService {
  final JwtTokenProvider _provider;
  final UserDetailsService _users;

  TokenService(this._provider, this._users);

  Map<String, Object?> issue({
    required String subject,
    required List<String> authorities,
    Map<String, Object?> additionalClaims = const {},
  }) =>
      {
        'access_token': _provider.generateAccessToken(
          subject: subject,
          roles: authorities,
          additionalClaims: additionalClaims,
        ),
        'refresh_token': _provider.generateRefreshToken(
          subject: subject,
          additionalClaims: additionalClaims,
        ),
        'token_type': 'Bearer',
        'expires_in': 900,
      };

  Future<Map<String, Object?>> refresh(String refreshToken) async {
    final claims = await _provider.verifyToken(refreshToken);
    if (claims.getClaim<String>('type') != 'refresh') {
      throw BadCredentialsException('Provided token is not a refresh token');
    }

    final subject = claims.subject;
    if (subject == null) {
      throw BadCredentialsException('Refresh token has no subject');
    }

    // Reload roles from the current user record rather than trusting stale claims.
    final user = await _users.loadUserByUsername(subject);
    return issue(
      subject: user.username,
      authorities: user.authorities.map((a) => a.authority).toList(),
      additionalClaims: {
        if (claims.getClaim<String>('organizationId') != null)
          'organizationId': claims.getClaim<String>('organizationId'),
      },
    );
  }
}
```

- Access tokens include a `type: access` claim and expire after 15 minutes.
- Refresh tokens include a `type: refresh` claim. Rejecting any other token type on the refresh endpoint prevents an access token from being exchanged for a new pair.
- Roles are reloaded from the user store on refresh, so role revocations take effect within one access-token lifetime.

## 4. Expose login, refresh, and current-user endpoints

```dart title="lib/src/controllers/auth_controller.dart"
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_validation/jetleaf_validation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';

import '../services/token_service.dart';

class LoginRequest {
  @NotBlank()
  final String username;

  @NotBlank()
  final String password;

  const LoginRequest({required this.username, required this.password});
}

class RefreshRequest {
  @NotBlank()
  final String refreshToken;

  const RefreshRequest({required this.refreshToken});
}

@RestController()
class AuthController {
  final AuthenticationManager _authenticationManager;
  final TokenService _tokens;

  AuthController(this._authenticationManager, this._tokens);

  @PostMapping(path: '/auth/login')
  Future<Map<String, Object?>> login(
    @RequestBody() @Validated() LoginRequest request,
  ) async {
    final authentication = await _authenticationManager.authenticate(
      UsernamePasswordAuthenticationToken.unauthenticated(
        principal: request.username,
        credentials: request.password,
      ),
    );

    return _tokens.issue(
      subject: authentication.name,
      authorities: authentication.authorities.map((a) => a.authority).toList(),
    );
  }

  @PostMapping(path: '/auth/refresh')
  Future<Map<String, Object?>> refresh(
    @RequestBody() @Validated() RefreshRequest request,
  ) =>
      _tokens.refresh(request.refreshToken);

  @GetMapping(path: '/api/auth/me')
  Map<String, Object?> me() {
    final authentication = SecurityContextHolder.getContext().authentication;
    if (authentication == null || !authentication.isAuthenticated) {
      throw UnauthorizedException('Not authenticated');
    }

    return {
      'name': authentication.name,
      'authorities': authentication.authorities.map((a) => a.authority).toList(),
    };
  }
}
```

`AuthenticationManager.authenticate` throws a `BadCredentialsException` (rejected as `401`) when the password is wrong, the user does not exist, or the account is locked. You do not need to check credentials manually.

## 5. Define separate filter chains

Keep public authentication endpoints and the protected API in separate chains. Each chain declares a `securityMatcher` and `order`; the `FilterChainProxy` dispatches each request to the first matching chain.

```dart title="lib/src/config/security_config.dart (continued)"
import 'package:jetleaf_security/config.dart';
import 'package:jetleaf_security/filter.dart';

@Configuration()
class SecurityChains {
  @Pod()
  SecurityFilterChain publicAuthChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/auth/**'))
        ..order(-1)
        ..csrf((csrf) => csrf.disable())
        ..sessionManagement(
          (session) => session.sessionCreationPolicy(SessionCreationPolicy.stateless),
        )
        ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
      .build();

  @Pod()
  SecurityFilterChain apiChain(AuthenticationManager manager) => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..order(0)
        ..csrf((csrf) => csrf.disable())
        ..sessionManagement(
          (session) => session.sessionCreationPolicy(SessionCreationPolicy.stateless),
        )
        ..authenticationManager(manager)
        ..exceptionHandling((exceptions) {
          exceptions.authenticationEntryPoint(
            const BearerAuthenticationEntryPoint(realm: 'blog-api'),
          );
          exceptions.accessDeniedHandler(const JsonAccessDeniedHandler());
        })
        ..authorizeHttpRequests((auth) => auth
            .requestMatchers(['/api/public/**']).permitAll()
            .requestMatchers(['/api/admin/**']).hasRole('ADMIN')
            .anyRequest().authenticated()))
      .build();
}
```

How requests are handled:

| Request | Matching chain | Result |
| --- | --- | --- |
| `POST /auth/login` | `publicAuthChain` (`/auth/**`, order `-1`) | Permitted; handler authenticates credentials itself. |
| `POST /auth/refresh` | `publicAuthChain` | Permitted; handler validates the refresh token. |
| `GET /api/articles` with a valid bearer token | `apiChain` (`/api/**`, order `0`) | Token verified; request proceeds with an authentication. |
| `GET /api/articles` without a token | `apiChain` | `401` from `BearerAuthenticationEntryPoint`. |
| `DELETE /api/admin/users/1` as `bob` (`AUTHOR`) | `apiChain` | `403` from `JsonAccessDeniedHandler`. |
| `DELETE /api/admin/users/1` as `alice` (`ADMIN`) | `apiChain` | Allowed by `hasRole('ADMIN')`. |

Notes:

- `csrf` is disabled because these endpoints are token-only and no cookies are used. For browser cookie sessions, keep CSRF enabled.
- `hasRole('ADMIN')` checks for the `ROLE_ADMIN` authority. Use `hasAuthority('REPORT_READ')` for exact authority strings.
- For browser clients on another origin, add `cors` configuration to the chain. See [Security — Filter chains](../ecosystem/security.md#filter-chains).
- Add health checks or public read endpoints under `/api/public/**`, or give them their own chain with an earlier order.

## 6. Protect service methods

Web-level rules gate entire URL groups. Use method security for business rules that depend on the authenticated user or method arguments.

```dart title="lib/src/services/blog_service.dart (updated)"
import 'package:jetleaf_security/annotation.dart';

@Service()
class BlogService {
  // ...

  @PreAuthorize("hasAnyRole('AUTHOR', 'ADMIN')")
  @Transactional()
  Future<Article> create(CreateArticle draft) async {
    // ...
  }

  @PreAuthorize("hasAnyRole('AUTHOR', 'ADMIN')")
  @Transactional()
  Future<Article> update(String slug, UpdateArticle draft) async {
    // ...
  }

  @PreAuthorize("hasRole('ADMIN')")
  @Transactional()
  Future<void> delete(String slug) async {
    // ...
  }
}
```

- `@PreAuthorize` runs before the method. If the expression is false, `AccessDeniedException` is thrown and the handler responds with `403`.
- Expressions can read method parameters as `#param`, the `principal`, `authentication`, and (for `@PostAuthorize`) `returnObject`.
- Combine with `@Transactional`: the authorization check runs first; a denied call never opens a transaction.
- `@Secured(['ROLE_ADMIN'])` and `@RolesAllowed(['ADMIN'])` are alternatives; enable them if you prefer via `@EnableMethodSecurity(securedEnabled: true, jsr250Enabled: true)`.

## 7. Access the current user

`SecurityContextHolder` holds the authenticated identity for the current request:

```dart
final authentication = SecurityContextHolder.getContext().authentication;
final username = authentication?.name;
final isAdmin = authentication?.authorities.any((a) => a.authority == 'ROLE_ADMIN') ?? false;
```

Outside a request (for example, in a scheduled task or message consumer), bind the context explicitly:

```dart
await SecurityContextHolder.runWithContext(securityContext, () async {
  await _reports.generate();
});
```

## 8. Audit authentication events

`ProviderManager` publishes success and failure events through the injected `AuthenticationEventPublisher`. Listen for them on any pod:

```dart
@Component()
class LoginAudit {
  final Log _log = LogFactory.getLog('login-audit');

  @EventListener()
  void onSuccess(AuthenticationSuccessEvent event) {
    _log.info('login succeeded: ${event.authentication.name}');
  }

  @EventListener()
  void onFailure(AuthenticationFailureEvent event) {
    _log.warn('login failed: ${event.exception.message}');
  }
}
```

Never log passwords, raw tokens, or full credential objects.

## 9. Exercise the flow

Set the JWT secret (for example, through the environment variable or command line mapping for `security.jwt.secret`) and start the application:

```bash
jl dev
```

Log in as `alice`:

```bash
curl -s -X POST http://localhost:8080/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"username":"alice","password":"correct horse battery staple"}'
```

```json
{
  "access_token": "eyJ...",
  "refresh_token": "eyJ...",
  "token_type": "Bearer",
  "expires_in": 900
}
```

Use the access token:

```bash
TOKEN="eyJ..."

curl -s http://localhost:8080/api/auth/me \
  -H "Authorization: Bearer $TOKEN"
# {"name":"alice","authorities":["ROLE_ADMIN"]}

curl -i -X POST http://localhost:8080/api/articles \
  -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' \
  -d '{"title":"Protected post","slug":"protected-post","body":"Only authors and admins."}'
```

A request without a token returns `401`; a valid `AUTHOR` token attempting an admin-only delete returns `403`.

Refresh the token pair:

```bash
curl -s -X POST http://localhost:8080/auth/refresh \
  -H 'Content-Type: application/json' \
  -d '{"refreshToken":"eyJ..."}'
```

## 10. Production checklist

- **Use strong, environment-specific signing secrets.** Never reuse the development placeholder secret in production.
- **Store refresh tokens securely.** For server-side revocation or rotation-on-use, persist refresh token IDs (`jti`) or hashes and reject reused tokens.
- **Choose the right session policy.** Stateless chains with `SessionCreationPolicy.stateless` suit bearer-token APIs; use `ifRequired` or `always` with CSRF enabled for cookie sessions.
- **Keep access tokens short-lived.** Minutes, not days. Refresh tokens can live longer and should be rotated.
- **Use HTTPS only.** Terminate TLS at a reverse proxy or load balancer so tokens never travel in plaintext.
- **Customize error responses** with `authenticationEntryPoint` and `accessDeniedHandler` to match your API's error envelope.
- **Rebuild metadata** with `jl build` after changing annotations so proxies and intercepted methods stay in sync.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `@PreAuthorize` has no effect | Target has no generated proxy or is `final`/`sealed` | Make it an annotated pod class, avoid `final`, and run `jl build`. |
| Every API request returns `401` | `JwtTokenProvider` is not in `ProviderManager`, or secret/issuer/audience differs | Add the provider to the manager and align validation settings. |
| Requests to `/auth/login` are blocked before reaching the handler | The API chain matched first | Give the public chain a lower `order` and a matching `securityMatcher`. |
| `/api/auth/me` always sees `null` authentication | Session policy is `stateless` with session-backed authentication | Use bearer tokens with `JwtTokenProvider` in the manager, or use a session-backed policy. |
| Role checks fail for a user with role `ADMIN` | `hasAuthority('ADMIN')` was used instead of `hasRole` | Use `hasRole('ADMIN')` (adds `ROLE_`) or pass the full authority. |
| Refresh fails with `BadCredentialsException` | Access token sent to `/auth/refresh` | Send the token with `type: refresh` and ensure refresh-token rotation logic is correct. |

## Next steps

- [Security module reference](../ecosystem/security.md)
- [Testing](./testing.md) — test authentication and authorization end to end.
- [Deployment](./deployment.md) — secrets, TLS, and reverse proxies in production.
- [Blog API tutorial](./build-a-blog-api.md) — the domain model protected in this guide.
