---
title: Custom authentication
description: Design a token and a provider for a credential Jetleaf does not ship, and wire them into a manager.
---

# Custom authentication

Jetleaf ships providers for passwords, certificates, CAS tickets, LDAP, SAML,
JWT and OAuth2. When your application authenticates with something else, such as
an API key, you add two pieces: a token that implements `Authentication` and a
provider that implements `AuthenticationProvider`. This page builds both for an
API key and wires them into a `ProviderManager`. It is for you when no shipped
provider handles your credential.

The token contract is covered in
[Authentication, tokens and trust](./authentication-model.md); this page follows
one custom credential from its token to a manager that accepts it.

## Designing the token

A token is a value object with four parts: a principal, credentials, a set of
authorities, and optional request details. It also carries a trust flag that
answers `isAuthenticated()`. Design the token so trust can only be established
when the object is constructed, never afterwards.

The token below holds an API key until it is verified, then holds the loaded
user and its authorities instead. It is page-local and not part of Jetleaf.

```dart title="lib/security/api_key_authentication_token.dart"
import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;
import 'package:jetleaf_security/core.dart';

// Not part of Jetleaf: a page-local token for an API key credential.
final class ApiKeyAuthenticationToken with EqualsAndHashCode
    implements Authentication {
  ApiKeyAuthenticationToken.unauthenticated({
    required String apiKey,
    this.details,
  })  : _apiKey = apiKey,
        principal = null,
        authorities = const {},
        _isAuthenticated = false;

  ApiKeyAuthenticationToken.authenticated({
    required this.principal,
    required Set<GrantedAuthority> authorities,
    this.details,
  })  : _apiKey = null,
        authorities = Set.unmodifiable(authorities),
        _isAuthenticated = true;

  final Object? principal;
  final Set<GrantedAuthority> authorities;
  final Object? details;
  String? _apiKey;
  bool _isAuthenticated;

  @override
  Object? obtainPrincipal() => principal;

  @override
  Object? obtainCredentials() => _apiKey;

  @override
  Set<GrantedAuthority> obtainAuthorities() => authorities;

  @override
  Object? obtainDetails() => details;

  @override
  String obtainName() {
    final identity = principal;
    if (identity is UserDetails) {
      return identity.obtainUsername();
    }
    return identity?.toString() ?? '';
  }

  @override
  bool isAuthenticated() => _isAuthenticated;

  @override
  void updateAuthenticated(bool value) {
    checkAuthenticationRevocation(value);
    _isAuthenticated = false;
  }

  @override
  void eraseCredentials() {
    _apiKey = null;
  }

  @override
  List<Object?> equalizedProperties() => [
        runtimeType,
        principal,
        authorities,
        details,
      ];
}
```

### Unauthenticated and authenticated factories

Two named constructors make the trust boundary explicit:

- `unauthenticated` keeps the raw credential, leaves the principal `null`, uses
  an empty authority set, and sets the trust flag to `false`. A filter or a
  controller creates this form from the incoming request.
- `authenticated` takes a verified principal and its authorities, copies the
  authorities into an unmodifiable set, drops the raw credential, and sets the
  trust flag to `true`. Only a provider that finished verification calls it.

Do not add a general constructor that takes a trust flag, and do not expose a
setter. The authenticated factory is the only way to produce a trusted token.

### Invariants: revoke-only, erase credentials

Every token follows two rules that the rest of the framework depends on:

- **Revoke-only trust.** `updateAuthenticated` accepts only `false`. The call
  goes through `checkAuthenticationRevocation`, which throws an
  `IllegalArgumentException` when asked to grant trust. This is the same guard
  used by the shipped tokens, so a token cannot be promoted after construction.
- **Credential erasure.** `eraseCredentials` drops the secret and leaves the
  principal, authorities, details and trust flag intact. `ProviderManager` calls
  it after an attempt, and application code can call it once the token reaches
  the security context.

Equality excludes the mutable credential and the trust flag, so revoking a
token does not change its hash while it is stored in a set or map. That is why
`equalizedProperties` lists only the stable fields.

## Implementing supports

`supports` is a type check, nothing more. It answers whether this provider knows
the token's shape, and the manager calls it before `authenticate`:

```dart title="lib/security/api_key_authentication_provider.dart"
@override
bool supports(Authentication authentication) =>
    authentication is ApiKeyAuthenticationToken;
```

Use `is` rather than an exact runtime-type comparison so subclasses of your token
are accepted. Keep the method cheap and free of side effects: it can be called
for every token that enters the manager, including tokens meant for other
providers.

## Implementing authenticate

`authenticate` receives the request token and has three allowed outcomes:

- Return `null` when the provider does not support the token. This is the only
  decline path.
- Return a new, fully authenticated token when verification succeeds.
- Throw an `AuthenticationException` when the token is supported but cannot be
  verified.

Never return the request token unchanged. It is unauthenticated by
construction, and `ProviderManager` rejects a returned token whose
`isAuthenticated()` is `false`.

The provider also needs a lookup seam. This page-local interface stands in for
your key store:

```dart title="lib/security/api_key_store.dart"
// Not part of Jetleaf: the lookup seam the provider depends on.
abstract interface class ApiKeyStore {
  Future<String?> findUsername(String apiKey);
}
```

The provider resolves the key to a username, loads the user, and builds a trusted
token. It is page-local and not part of Jetleaf.

```dart title="lib/security/api_key_authentication_provider.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';

import 'api_key_authentication_token.dart';
import 'api_key_store.dart';

// Not part of Jetleaf: a page-local provider for the API key token.
@Service()
final class ApiKeyAuthenticationProvider implements AuthenticationProvider {
  ApiKeyAuthenticationProvider(this._keys, this._users);

  final ApiKeyStore _keys;
  final UserDetailsService _users;

  @override
  bool supports(Authentication authentication) =>
      authentication is ApiKeyAuthenticationToken;

  @override
  Future<Authentication?> authenticate(Authentication authentication) async {
    if (authentication is! ApiKeyAuthenticationToken) {
      return null;
    }

    final apiKey = authentication.obtainCredentials()?.toString();
    if (apiKey == null || apiKey.isEmpty) {
      throw BadCredentialsException('API key is missing');
    }

    final username = await _keys.findUsername(apiKey);
    if (username == null) {
      throw BadCredentialsException('Invalid API key');
    }

    final user = await _users.loadUserByUsername(username);
    if (!user.isEnabled()) {
      throw DisabledException();
    }

    return ApiKeyAuthenticationToken.authenticated(
      principal: user,
      authorities: user.obtainAuthorities(),
      details: authentication.obtainDetails(),
    );
  }
}
```

The second type check keeps the provider correct when it is called directly
instead of through a manager. Reject a missing or unknown key with
`BadCredentialsException`, and use an `AccountStatusException` such as
`DisabledException` when the account itself is unusable; the manager treats the
two families differently.

## Wiring into ProviderManager

`ProviderManager` takes an ordered list of providers and, optionally, a parent
manager and an event publisher. Register your provider and the manager as pods:

```dart title="lib/security/api_key_security_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';

import 'api_key_authentication_provider.dart';
import 'audit_authentication_event_publisher.dart';

@Configuration()
class ApiKeySecurityConfiguration {
  @Pod()
  AuthenticationManager authenticationManager(
    ApiKeyAuthenticationProvider apiKeys,
    AuditAuthenticationEventPublisher audit,
  ) =>
      ProviderManager([apiKeys], eventPublisher: audit);
}
```

The list order is the only ordering mechanism. Put the provider that should be
authoritative first. A provider that does not support the token is skipped, and
a provider that throws a non-account `AuthenticationException` lets the search
continue with the next one.

Application code depends on the `AuthenticationManager` interface and receives
the manager through constructor injection:

```dart title="lib/security/api_client_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';

import 'api_key_authentication_token.dart';

@Service()
class ApiClientService {
  ApiClientService(this._manager);

  final AuthenticationManager _manager;

  Future<String> callerName(String apiKey) async {
    final result = await _manager.authenticate(
      ApiKeyAuthenticationToken.unauthenticated(apiKey: apiKey),
    );
    return result.obtainName();
  }
}
```

`@Component()` works wherever `@Service()` does; both mark a class as a pod.
The consumer never inspects the token type, because choosing the provider is the
manager's job. See
[Authentication managers and providers](./managers-and-providers.md) for the
full manager algorithm and parent-manager setup.

## Details and auditing

`details` carries request context that is not identity: a remote address, a
session id, or the id of the key that was used. It is not trusted. Copy it from
the request token to the result only when downstream code needs it, and never put
the credential itself in it. The provider above passes
`authentication.obtainDetails()` through unchanged, as the shipped X.509 and
DAO providers do.

For auditing, `ProviderManager` reports outcomes through an
`AuthenticationEventPublisher`. It calls the publisher after a success and
before throwing a failure, and it swallows publisher errors so an audit outage
cannot change whether a login succeeded. Implement the interface when you want
your own sink:

```dart title="lib/security/audit_authentication_event_publisher.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';

// Not part of Jetleaf: replace with your audit sink.
abstract interface class AuditLog {
  void record(String message);
}

@Service()
class AuditAuthenticationEventPublisher
    implements AuthenticationEventPublisher {
  AuditAuthenticationEventPublisher(this._auditLog);

  final AuditLog _auditLog;

  @override
  void publishAuthenticationSuccess(Authentication authentication) {
    _auditLog.record('login ${authentication.obtainName()}');
  }

  @override
  void publishAuthenticationFailure(
    Authentication authentication,
    AuthenticationException exception,
  ) {
    _auditLog.record(
      'rejected ${authentication.obtainName()}: ${exception.message}',
    );
  }
}
```

By the time the failure event is published, the attempted token's credentials
have already been erased, so the audit record can name the principal without
holding the key. When you want application listeners instead of a custom sink,
register `BusAuthenticationEventPublisher` as the pod and listen for
`AuthenticationSuccessEvent` and `AuthenticationFailureEvent` on the
application event bus.

## Testing the provider

Test the three outcomes directly: a supported token that succeeds, a supported
token that fails, and an unsupported token that is declined. A fake key store
and the real in-memory user manager keep the test free of I/O:

```dart title="test/api_key_authentication_provider_test.dart"
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:test/test.dart';

import 'package:my_app/api_key_authentication_provider.dart';
import 'package:my_app/api_key_authentication_token.dart';
import 'package:my_app/api_key_store.dart';

final class _FakeKeyStore implements ApiKeyStore {
  _FakeKeyStore(this._keys);

  final Map<String, String> _keys;

  @override
  Future<String?> findUsername(String apiKey) async => _keys[apiKey];
}

void main() {
  late ApiKeyAuthenticationProvider provider;

  setUp(() {
    provider = ApiKeyAuthenticationProvider(
      _FakeKeyStore({'key-123': 'alice'}),
      InMemoryUserDetailsManager(<UserDetails>[
        SecurityUser.withRoles(username: 'alice', roles: ['USER']),
      ]),
    );
  });

  test('supports only the API key token', () {
    final attempt = ApiKeyAuthenticationToken.unauthenticated(apiKey: 'x');
    expect(provider.supports(attempt), isTrue);
    expect(
      provider.supports(
        UsernamePasswordAuthenticationToken.unauthenticated(
          principal: 'alice',
          credentials: 'secret',
        ),
      ),
      isFalse,
    );
  });

  test('returns a trusted token for a valid key', () async {
    final result = await provider.authenticate(
      ApiKeyAuthenticationToken.unauthenticated(apiKey: 'key-123'),
    );

    expect(result, isNotNull);
    final trusted = result!;
    expect(trusted.isAuthenticated(), isTrue);
    expect(trusted.obtainName(), 'alice');
    expect(trusted.obtainCredentials(), isNull);
  });

  test('throws for an unknown key', () {
    expect(
      () => provider.authenticate(
        ApiKeyAuthenticationToken.unauthenticated(apiKey: 'unknown'),
      ),
      throwsA(isA<BadCredentialsException>()),
    );
  });

  test('declines a token it does not support', () async {
    final result = await provider.authenticate(
      UsernamePasswordAuthenticationToken.unauthenticated(
        principal: 'alice',
        credentials: 'secret',
      ),
    );

    expect(result, isNull);
  });
}
```

The success test checks `isAuthenticated()` and that the credential is gone, not
only that the principal is right. The decline test separates `null` from a
thrown exception, which is the distinction the manager relies on. For the
manager contract that calls this provider see
[Authentication managers and providers](./managers-and-providers.md), and for
the failure types see [Security exceptions](./exceptions.md).
