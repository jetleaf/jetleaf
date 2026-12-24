---
title: JWT login end to end
description: Issue access and refresh tokens on login, protect the API with a resource chain, and rotate refresh tokens.
---

# JWT login end to end

This page wires a complete JWT login for an API: a controller that exchanges a
username and password for tokens, a stateless chain that verifies bearer
tokens, and refresh rotation with revocation. It assumes you already have a
user store, a password encoder, and the basics from [JWT](../jwt.md) and
[Authentication](../authentication.md).

## The login endpoint

The login endpoint is not protected by the token chain it issues. The caller
has no access token yet, so the endpoint must accept a username and password
and stay reachable without a bearer credential. When the endpoint lives under
the same path prefix as the API, add a `permitAll()` rule for the login and
refresh paths before the catch-all rule. Authorization rules use
first-match-wins ordering, so a later `anyRequest().authenticated()` cannot
undo an earlier permit.

The endpoint does not reuse the bearer authentication filter either.
`AuthenticationManager` verifies the password through
`DaoAuthenticationProvider`; the JWT provider is used later, when the client
presents the token.

```dart title="lib/auth_controller.dart"
import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

import 'token_service.dart';

@RestController('/api/auth')
class AuthController {
  const AuthController(this._manager, this._tokens);

  final AuthenticationManager _manager;
  final TokenService _tokens;

  @PostMapping(path: '/login')
  Future<Map<String, Object?>> login(
    @RequestBody() LoginRequest request,
  ) async {
    final authentication = await _manager.authenticate(
      UsernamePasswordAuthenticationToken.unauthenticated(
        principal: request.username,
        credentials: request.password,
      ),
    );
    return _tokens.issue(authentication);
  }

  @PostMapping(path: '/refresh')
  Future<Map<String, Object?>> refresh(
    @RequestBody() RefreshRequest request,
  ) => _tokens.rotate(request.refreshToken);
}

class LoginRequest {
  final String username;
  final String password;

  const LoginRequest({required this.username, required this.password});
}

class RefreshRequest {
  final String refreshToken;

  const RefreshRequest({required this.refreshToken});
}
```

The controller has two responsibilities: turn the request body into an
authentication attempt, and delegate token creation. It never compares the
password itself. `LoginRequest` and `RefreshRequest` are application types, not
Jetleaf API.

## Issuing tokens

`JwtTokenProvider` issues both token kinds. `generateAccessToken` writes the
subject, the `type: access` claim, the audience when configured, and the roles
under the authorities claim (`roles` by default). `generateRefreshToken`
writes the subject and `type: refresh`, with no roles.

Keep access tokens short and refresh tokens long. The defaults are 15 minutes
and 7 days. A short access token limits what a leaked credential can do, and a
long refresh token keeps the user signed in without asking for the password
again. The refresh token is exchanged at one endpoint, so that endpoint can
consult server state before it issues a new pair.

```dart title="lib/token_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

import 'refresh_token_store.dart';

@Service()
class TokenService {
  TokenService(this._jwt, this._users, this._refreshTokens);

  final JwtTokenProvider _jwt;
  final UserDetailsService _users;
  final RefreshTokenStore _refreshTokens;

  Map<String, Object?> issue(Authentication authentication) {
    final subject = authentication.obtainName();
    final roles = authentication
        .obtainAuthorities()
        .map((authority) => authority.obtainAuthority())
        .toList();

    final refreshToken = _jwt.generateRefreshToken(subject: subject);
    _refreshTokens.remember(refreshToken);

    return {
      'access_token': _jwt.generateAccessToken(
        subject: subject,
        roles: roles,
      ),
      'refresh_token': refreshToken,
      'token_type': 'Bearer',
    };
  }
}
```

Both lifetimes are defaults on the provider. Override them in the provider
constructor or per call with `expiresIn`.

## The API chain

The API chain is a resource-server chain. `oauth2ResourceServer` installs a
`ProviderManager` containing the JWT provider and a bearer-token converter. A
request with `Authorization: Bearer <access-token>` becomes an authenticated
`JwtAuthenticationToken`. The chain is `stateless`, so no session is created,
and CSRF is disabled because the browser does not send the bearer credential
automatically.

The login controller is under `/api/auth`, so this chain matches it too. The
`permitAll()` rule for the auth paths comes first; `anyRequest().authenticated()`
covers everything else. Without that rule the login request would receive a
401 before the controller ran.

The JWT provider also enforces the token type here: `authenticate` accepts only
a token whose `type` is `access`. A refresh token presented to the API is
rejected with `BadCredentialsException`.

```dart title="lib/security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
@EnableWebSecurity()
class SecurityConfig {
  @Pod()
  JwtTokenProvider jwtTokenProvider() => JwtTokenProvider.hmac(
        secret: Env<String>('JWT_SECRET').value(),
        issuer: 'https://auth.example.com',
        audience: 'orders-api',
        accessTokenExpiration: const Duration(minutes: 15),
        refreshTokenExpiration: const Duration(days: 7),
      );

  @Pod()
  AuthenticationManager authenticationManager(
    UserDetailsService users,
    PasswordEncoder encoder,
  ) =>
      ProviderManager([
        DaoAuthenticationProvider(
          userDetailsService: users,
          passwordEncoder: encoder,
        ),
      ]);

  @Pod()
  SecurityFilterChain apiChain(JwtTokenProvider jwt) => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..order(0)
        ..csrf((csrf) => csrf.disable())
        ..sessionManagement((session) => session
            .sessionCreationPolicy(SessionCreationPolicy.stateless))
        ..oauth2ResourceServer((rs) => rs.jwtTokenProvider(jwt))
        ..exceptionHandling((exceptions) {
          exceptions.authenticationEntryPoint(
            const BearerAuthenticationEntryPoint(realm: 'orders-api'),
          );
          exceptions.accessDeniedHandler(const JsonAccessDeniedHandler());
        })
        ..authorizeHttpRequests((auth) {
          auth
              .requestMatchers(['/api/auth/login', '/api/auth/refresh'])
              .permitAll();
          auth.requestMatchers(['/api/admin/**']).hasRole('ADMIN');
          auth.anyRequest().authenticated();
        }))
      .build();
}
```

The authentication manager for the login endpoint contains only the password
provider. The resource chain builds its own manager around the JWT provider, so
password authentication and bearer authentication stay separate.

A whole application starts the same way as any other Jetleaf web application:

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

@JetleafApplicationStarter()
class OrdersApplication {}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(OrdersApplication(), args);
  if (context != null) {
    print('Orders API started: ${context.getDisplayName()}');
  }
}
```

## Refresh and rotation

`verifyToken` checks the signature and the time claims, but it does not enforce
the token type. An access token is a valid JWT, so a refresh endpoint that only
calls `verifyToken` accepts it. Check `type` against
`JwtTokenProvider.REFRESH_TOKEN_TYPE` before you load the user or issue
anything.

Rotation makes each refresh token single-use. Consume the old token from server
state, issue a new pair, and store the new refresh token. A replay of a consumed
token then fails. A replay can also mean theft: when a consumed token appears
again, revoke every refresh token for that user.

Reload the user's current authorities instead of trusting the roles in the old
token. A role removed since login must not survive a refresh. Add the rotation
method to `TokenService`:

```dart title="lib/token_service.dart"
  Future<Map<String, Object?>> rotate(String refreshToken) async {
    final claims = await _jwt.verifyToken(refreshToken);

    if (claims.getClaim<String>('type') !=
        JwtTokenProvider.REFRESH_TOKEN_TYPE) {
      throw BadCredentialsException('Not a refresh token');
    }
    if (!_refreshTokens.consume(refreshToken)) {
      throw BadCredentialsException('Refresh token is not active');
    }

    final subject = claims.obtainSubject();
    if (subject == null) {
      throw BadCredentialsException('Refresh token has no subject');
    }

    final user = await _users.loadUserByUsername(subject);
    return issue(
      UsernamePasswordAuthenticationToken.authenticated(
        principal: user,
        authorities: user.obtainAuthorities(),
      ),
    );
  }
```

The store is application state, not a Jetleaf type. A single instance can keep
the active set in memory; an application with several instances needs a shared,
persistent store.

```dart title="lib/refresh_token_store.dart"
import 'package:jetleaf/jetleaf.dart';

/// Application state: the refresh tokens that may still be exchanged.
@Component()
class RefreshTokenStore {
  final Set<String> _active = {};

  void remember(String token) => _active.add(token);

  bool consume(String token) => _active.remove(token);

  void revoke(String token) => _active.remove(token);
}
```

## Revocation

An access token is self-contained. The resource chain verifies its signature
and expiry and never asks the server whether the token is still wanted. That is
why logout cannot revoke an access token by itself. Revocation needs server
state: either a denylist consulted on every request, or a short lifetime that
bounds the damage.

Refresh tokens are revocable because rotation already consults the store.
Add `revoke` to `TokenService` and a logout route to `AuthController`; logout
removes the refresh token, and the next rotation attempt fails:

```dart title="lib/token_service.dart"
  void revoke(String refreshToken) => _refreshTokens.revoke(refreshToken);
```

```dart title="lib/auth_controller.dart"
  @PostMapping(path: '/logout')
  Future<void> logout(
    @RequestParam(value: 'refresh_token') String refreshToken,
  ) async {
    _tokens.revoke(refreshToken);
  }
```

An access token stays valid until it expires. To revoke one immediately, add a
`jti` claim when it is issued and check a denylist in a custom provider or
filter before authorization. Every request then pays for a lookup. Keeping
access tokens at 15 minutes avoids that cost for most applications.

## Client storage

Store the refresh token where JavaScript cannot read it: an `HttpOnly`,
`Secure`, `SameSite=Strict` cookie scoped to the refresh path. Keep the access
token in memory and send it in the `Authorization` header. Do not put either
token in `localStorage`, where one cross-site scripting flaw exposes both.
Native clients use the platform keystore instead of a cookie.

```dart title="lib/refresh_cookie.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

/// Builds the Set-Cookie value for the refresh token.
@Component()
class RefreshCookie {
  static const String NAME = 'refresh_token';

  ResponseCookie create(String token) => ResponseCookie(
        name: NAME,
        value: token,
        path: '/api/auth',
        httpOnly: true,
        secure: true,
        sameSite: 'Strict',
        maxAge: const Duration(days: 7),
      );

  ResponseCookie clear() => create('');
}
```

When the client is a browser, change the login response to set the cookie with
`response.getHeaders().set(HttpHeaders.SET_COOKIE, cookie.create(token).toString())`
and return only the access token in the body. The refresh endpoint reads it back
with `request.getCookies().get(RefreshCookie.NAME)?.getValue()` and passes it to
`rotate`.

## Testing

Test the token rules without a server. A real `JwtTokenProvider`, an in-memory
user store, and the store are enough to cover the type check and rotation.

```dart title="test/token_service_test.dart"
import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:test/test.dart';

import 'package:my_app/refresh_token_store.dart';
import 'package:my_app/token_service.dart';

void main() {
  late JwtTokenProvider jwt;
  late InMemoryUserDetailsManager users;
  late TokenService tokens;

  setUp(() {
    users = InMemoryUserDetailsManager([
      SecurityUser.withRoles(username: 'alice', roles: ['USER']),
    ]);
    jwt = JwtTokenProvider.hmac(
      secret: 'test-secret-at-least-32-bytes-long!',
    );
    tokens = TokenService(jwt, users, RefreshTokenStore());
  });

  test('a rotated refresh token cannot be used twice', () async {
    final user = await users.loadUserByUsername('alice');
    final issued = tokens.issue(UsernamePasswordAuthenticationToken.authenticated(
      principal: user,
      authorities: user.obtainAuthorities(),
    ));
    final refresh = issued['refresh_token']! as String;

    final rotated = await tokens.rotate(refresh);
    expect(rotated['access_token'], isA<String>());

    await expectLater(
      tokens.rotate(refresh),
      throwsA(isA<BadCredentialsException>()),
    );
  });

  test('an access token is rejected by the refresh endpoint', () async {
    final access = jwt.generateAccessToken(subject: 'alice');

    await expectLater(
      tokens.rotate(access),
      throwsA(isA<BadCredentialsException>()),
    );
  });
}
```

The first test proves single use; the second proves the type check, because the
access token is otherwise valid. Both tests use the same provider type that
the API chain trusts, so a change to the token format fails here first.

For the surrounding model see [Authorization](../authorization.md), the chain
details in [The HttpSecurity DSL](../jetleaf-web-security/http-security-dsl.md),
and password handling in [Passwords](../passwords.md).
