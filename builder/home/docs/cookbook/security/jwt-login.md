---
title: Add a JWT login
description: Authenticate credentials through the manager, issue access and refresh tokens, and protect the API with a stateless chain.
---

# Add a JWT login

**The problem.** A client posts a user name and password and receives a token. Protected endpoints accept `Authorization: Bearer <token>`.

**What you need.** `jetleaf`, `jetleaf_web`, `jetleaf_security`, a `UserDetailsService` and a `PasswordEncoder`.

## The solution

```dart title="lib/auth_controller.dart"
class LoginRequest {
  @NotBlank()
  final String username;

  @NotBlank()
  final String password;

  const LoginRequest({required this.username, required this.password});
}

@RestController('/auth')
class AuthController {
  final AuthenticationManager _manager;
  final JwtTokenProvider _jwt;

  AuthController(this._manager, this._jwt);

  @PostMapping(path: '/login')
  Future<Map<String, String>> login(
    @RequestBody() @Validated() LoginRequest request,
  ) async {
    final auth = await _manager.authenticate(
      UsernamePasswordAuthenticationToken.unauthenticated(
        principal: request.username,
        credentials: request.password,
      ),
    );

    return {
      'access_token': _jwt.generateAccessToken(
        subject: auth.name,
        roles: auth.authorities.map((a) => a.authority).toList(),
      ),
      'refresh_token': _jwt.generateRefreshToken(subject: auth.name),
      'token_type': 'Bearer',
    };
  }
}
```

```dart title="lib/security_config.dart"
@Pod()
JwtTokenProvider jwtTokenProvider() => JwtTokenProvider.hmac(
      secret: Env<String>('JWT_SECRET').value(),
      issuer: 'https://auth.example.com',
      audience: 'orders-api',
    );

@Pod()
AuthenticationManager authenticationManager(
  UserDetailsService users,
  PasswordEncoder encoder,
  JwtTokenProvider jwt,
) =>
    ProviderManager([
      DaoAuthenticationProvider(
        userDetailsService: users,
        passwordEncoder: encoder,
      ),
      jwt,
    ]);

@Pod()
SecurityFilterChain apiChain(AuthenticationManager manager) =>
    (HttpSecurity()
          ..securityMatcher(PathPatternMatcher('/api/**'))
          ..csrf((csrf) => csrf.disable())
          ..sessionManagement((session) =>
              session.sessionCreationPolicy(SessionCreationPolicy.stateless))
          ..authenticationManager(manager)
          ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
        .build();
```

```bash title="terminal"
curl -s -X POST http://localhost:8080/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"username":"alice","password":"secret"}'
```

## Why it works

- The `AuthenticationManager` verifies the password through the provider and the encoder. Do not compare hashes yourself.
- `auth.authorities` is already the granted set, including `ROLE_` prefixes.
- The JWT provider is also an authentication provider, which is what makes bearer requests authenticate.
- The chain is `stateless`, so no session is created. The token is the credential.
- Access tokens are short-lived. Refresh tokens are long-lived and must be handled more carefully.

## Variation: refresh

```dart title="lib/auth_controller.dart"
@PostMapping(path: '/refresh')
Future<Map<String, String>> refresh(
  @RequestBody() RefreshRequest request,
) async {
  final claims = await _jwt.verifyToken(request.refreshToken);

  if (claims.getClaim<String>('type') != 'refresh') {
    throw BadCredentialsException('Not a refresh token');
  }

  return {
    'access_token': _jwt.generateAccessToken(subject: claims.subject!),
    'refresh_token': _jwt.generateRefreshToken(subject: claims.subject!),
  };
}
```

Reload the user's current roles instead of trusting stale claims, and rotate the refresh token on use if you need revocation.

## When it still fails

| Symptom | Cause | Fix |
| --- | --- | --- |
| Login returns 401 | Bad password, unknown user, or no supporting provider | Check the user store and the manager |
| API returns 401 with a token | The JWT provider is not in the manager | Add it |
| Roles are missing | Authorities were not put in the token | Pass `roles` |
| Refresh returns 401 | An access token was sent | Check the token `type` claim |
| Login endpoint is blocked | The API chain matches first | Give the auth chain a lower order |
| Token works after logout | Stateless tokens cannot be revoked | Short lifetimes or a revocation list |

For the provider model see [Authentication](../../security/authentication.md), and for token details see [JWT](../../security/jwt.md).
