---
title: Credentials and factors
description: Passwords, tokens, certificates and the factors behind them, plus how credentials are stored.
---

# Credentials and factors

A credential is the evidence a client presents to act as a subject. A factor
is the category of evidence behind it. This page explains what credentials are
made of, how each kind must be stored, and how attackers obtain them, so you
can pick an authentication mechanism on purpose instead of by habit.

## Something you know, have and are.

Authentication asks one question: can this request prove it belongs to that
subject? The proof is a credential. The kind of proof is a factor. Three
categories have been in use for decades, and a fourth group of signals is
often mixed in with them.

| Category | Examples | What the credential actually is |
| --- | --- | --- |
| Something you know | Password, PIN, passphrase, security answer | A secret the subject can reproduce |
| Something you have | Phone, hardware key, smart card, certificate | An object or key the subject can use |
| Something you are | Fingerprint, face, iris | A biometric trait measured at the device |

A password is a shared secret: both you and the server know the same string.
A certificate or hardware key is a proof of possession: the private key never
leaves the device, and the device signs a challenge that the server verifies
with the public key. That difference matters for storage, because a shared
secret must be kept by the server in some form, while a private key must not
reach the server at all.

In Jetleaf, the knowledge factor is carried by
`UsernamePasswordAuthenticationToken` and checked by `DaoAuthenticationProvider`
against a `UserDetails` record and a `PasswordEncoder`. Possession factors are
separate `AuthenticationProvider` implementations: `X509AuthenticationProvider`
for a client certificate, `Saml2AuthenticationProvider` for a signed assertion,
`CasAuthenticationProvider` for a service ticket and `OAuth2ResourceServer` for a
bearer token. A biometric check happens on the device; the server receives its
outcome through one of these mechanisms, never as raw biometric data.

The knowledge factor is wired from three pods: a `PasswordEncoder`, a
`UserDetailsService`, and an `AuthenticationManager` built over
`DaoAuthenticationProvider`.

```dart title="lib/security/authentication_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class AuthenticationConfig {
  @Pod()
  PasswordEncoder passwordEncoder() =>
      PasswordEncoderFactories.createDelegatingPasswordEncoder();

  @Pod()
  UserDetailsService userDetailsService(PasswordEncoder encoder) =>
      InMemoryUserDetailsManager(<UserDetails>[
        SecurityUser.withRoles(
          username: 'ada',
          password: encoder.encode('correct horse battery staple'),
          roles: ['USER'],
        ),
      ]);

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
}
```

`DaoAuthenticationProvider` supports `UsernamePasswordAuthenticationToken`.
`ProviderManager` asks each registered provider in turn and returns the first
trusted token.

Signals such as the network address, the device fingerprint, the time of day
or the speed of typing are not factors. They are context. They can raise or
lower risk, but an attacker who already holds the right credential can often
copy them, so a decision that rests only on context is a weak decision.

Two credentials are not two factors if they come from the same category. A
password plus a security question is still "something you know" twice. A
password plus a code from an app on your phone crosses from "know" to "have",
which is why it resists a stolen password database in a way a second password
does not.

## Single factor, multi-factor, passkeys.

Single-factor authentication presents one credential from one category. It is
the simplest model and the most fragile, because one leak, one reuse or one
phish is enough.

Multi-factor authentication (MFA) combines at least two independent
categories. The usual shape is a password first, then a possession proof:

```mermaid
flowchart LR
  U[You] -->|know| P[Password]
  U -->|have| D[Device or key]
  U -->|are| B[Biometric]
  P --> L[Login]
  D --> L
  B --> L
  L --> S[Session or token]
```

The diagram shows three paths into one login; a real deployment uses two of
them from different categories.

The order and the interaction matter:

- Ask for the knowledge factor first, then the possession factor. The second
  step can then be tied to the account the first step identified.
- Each factor should be verified against the same pending login, not against a
  fresh request. Otherwise an attacker can complete the steps separately.
- MFA decides who the subject is. It does not decide what the subject may do;
  that is authorization, covered in
  [Access control models](./access-control-models.md).
- Codes delivered by SMS are a possession factor in theory and a phone-number
  factor in practice. A number can be ported or swapped.

A passkey is a credential created by WebAuthn and kept by an authenticator, such
as a platform keychain, a phone or a hardware key. The server registers a public
key; the private key stays in the authenticator. On each login the
authenticator signs a server challenge bound to the origin, and the server
verifies the signature. This design makes passkeys phishing-resistant: a
lookalike site at a different origin receives an assertion that does not verify
for the real site, so the copied page cannot replay it.

A passkey usually combines two categories in one gesture: possession of the
authenticator, unlocked by a biometric or a device PIN. That is why it can count
as multi-factor even though the user does one thing. Whether it does depends on
the authenticator's policy, which the relying party records in the registration.

| Combination | Factors | Resists a stolen password | Resists phishing |
| --- | --- | --- | --- |
| Password only | Know | No | No |
| Password + SMS code | Know + Have (weak) | Yes | Partly |
| Password + TOTP | Know + Have | Yes | No |
| Password + hardware key | Know + Have | Yes | Yes |
| Passkey | Have + local unlock | Yes | Yes |

MFA raises the cost of takeover; it does not remove the need for recovery
planning, rate limits or session hygiene. See
[Sessions, cookies and tokens](./sessions-cookies-and-tokens.md) for what
happens after the factors pass.

Jetleaf has no separate MFA orchestrator. Each mechanism is an
`AuthenticationProvider`, and `ProviderManager` tries the registered providers
in order until one returns a trusted token. A multi-step login is an application
flow assembled from those providers and the web filter chain, so the order and
the binding between steps are yours to enforce.

A service consumes the manager and issues the token after the factors pass. A
second factor is another verified step you insert before the token is issued;
Jetleaf does not bind the steps for you.

```dart title="lib/security/sign_in_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class SignInService {
  SignInService(this._manager, this._tokens);

  final AuthenticationManager _manager;
  final JwtTokenProvider _tokens;

  Future<String> signIn(String username, String password) async {
    final attempt = UsernamePasswordAuthenticationToken.unauthenticated(
      principal: username,
      credentials: password,
    );
    final authenticated = await _manager.authenticate(attempt);
    return _tokens.generateAccessToken(
      subject: authenticated.obtainName(),
      roles: authenticated
          .obtainAuthorities()
          .map((authority) => authority.obtainAuthority())
          .toList(),
    );
  }
}
```

## Credential storage: hash, encrypt, or never store.

The server's job is to check a credential, not to remember it. How you store it
follows from two questions: can the attacker guess the secret, and do you ever
need the original back?

- **Hash** when you only need equality and the secret is guessable. A
  cryptographic hash is one-way; a slow, salted password hash makes each guess
  expensive. This is the rule for passwords and recovery codes.
- **Encrypt** when you must reproduce the secret and the threat is a stolen
  database. Encryption is reversible, so the key becomes the thing to protect.
  This is an option for tokens you must send back to a third party.
- **Never store** when the secret must not be readable by the server at all.
  Private keys, and signed tokens you can verify without keeping, belong here.

The reasoning differs for a password and a token, and the difference is worth
stating precisely.

A password is chosen by a person. It has low entropy, it is reused across
sites, and it appears in dictionaries and breach lists. If an attacker steals
the stored value and can reverse it, every account with that password falls at
once. If the stored value is a fast hash, the attacker can try billions of
candidates per second offline. A deliberately slow, salted hash caps that rate,
so each account must be attacked separately and each guess costs real work.
You hash a password because you never need the original and because guessing
must be made expensive.

A bearer token is generated by a machine with enough randomness that guessing
is not a strategy. There is no dictionary of plausible tokens, so a slow work
factor buys nothing. If you persist a token, you still hide it from anyone who
reads the store, using a fast hash or encryption, but the goal is limiting the
damage of a disclosure, not slowing a guess. A signed token can be verified
without being stored at all. The common mistake is treating a token like a
password (slow hash, no lookup) or a password like a token (fast hash, no
salt).

| Secret | Guessable | Store as | Server can recover it |
| --- | --- | --- | --- |
| User password | Yes, low entropy | Salted, slow hash | No |
| Recovery code | Sometimes | Salted, slow hash | No |
| Session token | No, high entropy | Fast hash, or encrypted | Only if encrypted |
| API key | No | Fast hash, keep a short prefix for lookup | No |
| Signed access token | No | Nothing; verify the signature | Not needed |
| Client private key | Not applicable | Never on the server | Not applicable |

Jetleaf's `PasswordEncoder` contract is the server side of this rule.
`PasswordEncoderFactories.createDelegatingPasswordEncoder()` returns a
`DelegatingPasswordEncoder` that writes `{argon2id}` hashes and can still verify
`{bcrypt}`, `{pbkdf2}`, `{scrypt}`, `{sha256}`, `{md5}`, `{ldap-sha}` and `{noop}`
hashes, so an existing store can move to a stronger algorithm without a
coordinated rewrite. `Argon2idPasswordEncoder`, `BCryptPasswordEncoder` and
`Pbkdf2PasswordEncoder` are the concrete algorithms. `upgradeEncoding` reports a
stored hash that should be re-encoded, and `constantTimeEquals` is the shared
comparison primitive used during verification.

```dart title="lib/security/password_hashing_service.dart"
import 'dart:convert';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class PasswordHashingConfiguration {
  @Pod()
  PasswordEncoder passwordEncoder() =>
      PasswordEncoderFactories.createDelegatingPasswordEncoder();
}

@Service()
class PasswordHashingService {
  PasswordHashingService(this._encoder);

  final PasswordEncoder _encoder;

  Future<String> hash(String rawPassword) =>
      _encoder.encodeAsync(rawPassword);

  Future<bool> verify(String rawPassword, String storedHash) =>
      _encoder.matchesAsync(rawPassword, storedHash);

  /// Returns a replacement hash when the stored value is outdated.
  Future<String?> upgrade(String rawPassword, String storedHash) async {
    if (!_encoder.upgradeEncoding(storedHash)) return null;
    return _encoder.encodeAsync(rawPassword);
  }

  /// Constant-time comparison for two secrets of equal length.
  bool sameSecret(String presented, String stored) =>
      constantTimeEquals(utf8.encode(presented), utf8.encode(stored));
}
```

A comparison that returns at the first mismatched byte leaks, through timing,
how much of a guess was correct. `constantTimeEquals` walks the whole input.
Derive a password candidate with the stored algorithm first; compare directly
only for values that are already the stored secret.

If an existing store has hashes without an `{id}` prefix, build the delegating
encoder yourself and give it a fallback. The fallback is used only for
unprefixed values; a hash whose id is unknown still fails instead of being
checked with the wrong algorithm.

```dart title="lib/security/legacy_password_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class LegacyPasswordConfiguration {
  @Pod()
  PasswordEncoder passwordEncoder() => DelegatingPasswordEncoder(
        PasswordEncoderFactories.ARGON2_ID,
        {
          PasswordEncoderFactories.ARGON2_ID: Argon2idPasswordEncoder(),
          PasswordEncoderFactories.BCRYPT_ID: BCryptPasswordEncoder(),
          PasswordEncoderFactories.PBKDF2_ID: Pbkdf2PasswordEncoder(),
        },
        // Applied only to hashes without an `{id}` prefix.
        defaultPasswordEncoderForMatches: Pbkdf2PasswordEncoder(),
      );
}
```

The defaults are chosen so that a new deployment is safe without tuning:

| Encoder | Constructor | Default cost |
| --- | --- | --- |
| `Argon2idPasswordEncoder` | `Argon2idPasswordEncoder({memoryKiB, iterations, parallelism})` | 64 MiB, 3 iterations, 4 lanes |
| `BCryptPasswordEncoder` | `BCryptPasswordEncoder({strength})` | strength 12 |
| `Pbkdf2PasswordEncoder` | `Pbkdf2PasswordEncoder({iterations})` | 600000 iterations, HMAC-SHA256 |

For the algorithms, parameters and migration of password hashes, see
[Password storage](./password-storage.md). For the structure and verification
of signed tokens, see [JWT and JOSE](./jwt-and-jose.md).

## Credential stuffing, breach lists and spraying.

Most account takeover does not break cryptography. It reuses a credential that
already leaked somewhere else.

- **Credential stuffing** takes username and password pairs from one breach and
  tries them on another service. It works because people reuse passwords, and it
  looks like normal traffic: a few attempts per account, many accounts.
- **Password spraying** tries one common password, such as a seasonal phrase
  plus a year, against many accounts. It stays under per-account lockout
  thresholds by spreading attempts.
- **Breach lists** are collections of known-compromised passwords. Checking a
  new password against one at registration or change time stops the worst
  choices before they are stored.

| Attack | What it exploits | Effective mitigation |
| --- | --- | --- |
| Credential stuffing | Password reuse across sites | MFA, breached-password checks, per-IP limits |
| Password spraying | Weak common passwords | Backoff, MFA, anomaly detection |
| Offline cracking | A stolen hash dump | Slow salted hashes, unique salts |
| Online guessing | Predictable passwords | Rate limits, lockout with care |
| Phishing | A person typing the secret into a lookalike origin | Passkeys, origin checks |

Rate limiting and lockout need care. A hard lockout after five failures lets an
attacker deny service to every account by name. Prefer increasing delays,
per-account and per-address budgets, and a challenge instead of a lock. Details
are in [Abuse prevention](./abuse-prevention.md).

On the server, `DaoAuthenticationProvider` hides unknown-user failures by
default (`hideUserNotFoundExceptions`) and reports `BadCredentialsException`, so
an unknown name and a wrong password produce the same answer.
`InMemoryUserDetailsManager` or your own `UserDetailsService` decides which
accounts exist, and the rate-limit filter configured through
`HttpSecurity.rateLimit` bounds online guessing in the web layer.

```dart title="lib/security/login_chain.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_web_security/authorization.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class LoginChainConfiguration {
  @Pod()
  SecurityFilterChain loginChain(AuthenticationManager manager) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/login'))
            ..csrf((csrf) => csrf.disable())
            ..rateLimit(const RateLimitConfig(
              capacity: 10,
              refillTokens: 10,
              refillPeriod: Duration(minutes: 1),
            ))
            ..authenticationManager(manager)
            ..exceptionHandling((exceptions) {
              exceptions.authenticationEntryPoint(
                const BearerAuthenticationEntryPoint(realm: 'login'),
              );
              exceptions.accessDeniedHandler(
                const JsonAccessDeniedHandler(),
              );
            })
            ..authorizeHttpRequests(
              (auth) => auth.anyRequest().permitAll(),
            ))
          .build();
}
```

`HttpSecurity` and `SecurityFilterChain` are web-layer types from
`jetleaf_web_security`.

Enumeration is the quiet companion of these attacks. A login form that answers
"no such user" or takes visibly longer for unknown accounts tells an attacker
which names are real, shrinking the search. Return the same message and
comparable timing for unknown users and wrong passwords.

## Account recovery is part of authentication.

Recovery exists because people lose credentials. It is also the part of the
system that most often decides whether an account survives an attack, because
an attacker who cannot pass the factors can try to make the system forget them.

Recovery is an attack surface for one structural reason: it accepts a
different, usually weaker proof than login, and it grants the same outcome. The
security of the account is therefore the weaker of the two paths. A strong
password and a hardware key are worth little if a support agent resets the
password after a convincing phone call, or if a reset link lands in an email
account protected by an old password.

Common weaknesses:

- Security questions, whose answers are often public or findable.
- Email reset without any additional check, which moves the account's security
  to the email account.
- SMS reset, exposed to SIM swapping and number porting.
- Support-desk resets decided by a person under time pressure.
- Reset flows that reveal whether an address exists.

A recovery flow worth using looks like this:

```mermaid
flowchart LR
  R[Forgot credential] --> I[Identify account]
  I --> V[Verify a channel]
  V --> T[Issue short-lived reset token]
  T --> C[Set new credential]
  C --> K[Revoke every session]
  K --> N[Notify the account owner]
```

Design rules that follow from the diagram:

- Verify at least as much as a login would, or add a delay and a human review
  for high-value accounts.
- Keep the reset token short-lived, single-use and bound to the account.
- Revoke all sessions and tokens after a reset. An attacker who already had a
  session should not keep it.
- Notify the owner through a channel that was not used for the reset.
- Offer pre-generated recovery codes, stored hashed, as a fallback that does not
  depend on a phone number.
- Answer the same way for known and unknown accounts.

In Jetleaf terms, a reset token is a credential you hash with a
`PasswordEncoder`, the sessions to revoke are the records a `SessionRegistry`
tracks, and remembered devices are removed with
`PersistentTokenRepository.removeUserTokens`. `RememberMeServices.logout`
clears the remember-me cookie and its server-side record.

```dart title="lib/security/account_recovery_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/crypto.dart';

@Service()
class AccountRecoveryService {
  AccountRecoveryService(this._encoder, this._sessions, this._remembered);

  final PasswordEncoder _encoder;
  final SessionRegistry _sessions;
  final PersistentTokenRepository _remembered;

  /// Hashes a single-use reset token before it is stored.
  Future<String> protectResetToken(String rawToken) =>
      _encoder.encodeAsync(rawToken);

  /// Revokes every session and remembered device after a reset.
  Future<void> revokeAfterReset(String username) async {
    for (final session in _sessions.obtainAllSessions(username)) {
      session.expire();
      _sessions.removeSessionInformation(session.sessionId);
    }
    await _remembered.removeUserTokens(username);
  }
}
```

## Credentials in transit.

Every credential must cross the network at least once, and each crossing is a
chance to leak it. The baseline is TLS for every request that carries a secret,
with HSTS so a first plaintext request cannot be downgraded. The details of
certificates, versions and pinning are in
[Transport security](./transport-security.md).

Beyond TLS:

- Send credentials in the request body or an `Authorization` header, never in
  the URL. URLs end up in access logs, proxy logs, browser history and the
  `Referer` header.
- Mark cookies `Secure` so they are never sent over plaintext. See
  [Sessions, cookies and tokens](./sessions-cookies-and-tokens.md).
- Do not log headers or bodies that contain credentials. Redact at the
  serializer, not at the call site.
- Avoid credentials in redirects and in error messages.

The session transport in `jetleaf_web` writes the session cookie, and
`RememberMeServices` writes the remember-me cookie as `HttpOnly` and
`SameSite=Lax`, adding `Secure` when the request is HTTPS.
`HttpSessionSecurityContextRepository` stores the security context inside that
session under `JETLEAF_SECURITY_CONTEXT`.

```dart title="lib/security/transport_chain.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class TransportSecurityConfiguration {
  @Pod()
  SecurityFilterChain transportChain(AuthenticationManager manager) =>
      (HttpSecurity()
            ..securityMatcher(const AnyRequestMatcher())
            ..authenticationManager(manager)
            ..headers(const SecurityHeadersConfig(
              strictTransportSecurity:
                  'max-age=31536000; includeSubDomains',
              contentSecurityPolicy: "default-src 'self'",
            ))
            ..csrf((csrf) {
              csrf.secure(true);
              csrf.cookieSameSite('Lax');
            })
            ..sessionManagement((session) => session
                .sessionCreationPolicy(SessionCreationPolicy.ifRequired))
            ..authorizeHttpRequests(
              (auth) => auth.anyRequest().authenticated(),
            ))
          .build();
}
```

`HttpSecurity` is a web-layer type from `jetleaf_web_security`.

A login exchange makes the choices visible. The same form can answer with a
cookie or with a token:

```http title="POST /login (cookie variant)"
POST /login HTTP/1.1
Host: app.example.com
Content-Type: application/x-www-form-urlencoded
```

```http title="200 OK (cookie variant)"
HTTP/1.1 200 OK
Content-Type: application/json
Set-Cookie: __Host-session=8f14e45fceea167a5a36dedd4bea2543; Path=/; Secure; HttpOnly; SameSite=Lax; Max-Age=3600
Cache-Control: no-store

{"subject":"user-1042","displayName":"Ada"}
```

```http title="POST /token (bearer variant)"
POST /token HTTP/1.1
Host: api.example.com
Content-Type: application/json

{"grant_type":"password","email":"ada@example.com","password":"correct-horse-battery-staple"}
```

```http title="200 OK (bearer variant)"
HTTP/1.1 200 OK
Content-Type: application/json
Cache-Control: no-store

{"access_token":"eyJhbGciOiJIUzI1NiJ9...","token_type":"Bearer","expires_in":900,"refresh_token":"rt_9c1f4a"}
```

The token variant is used by sending it back on each request:

```http title="GET /me (bearer variant)"
GET /me HTTP/1.1
Host: api.example.com
Authorization: Bearer eyJhbGciOiJIUzI1NiJ9...
```

The password crosses the wire in both variants; only the response differs. The
cookie is set by the server and sent automatically by the browser, while the
token is handed to the client, which must store it and attach it. That
difference is the whole subject of
[Sessions, cookies and tokens](./sessions-cookies-and-tokens.md).

## Choosing a mechanism

Start from the subject, the client and the threat, then pick the mechanism.

| Situation | First choice | Fallback |
| --- | --- | --- |
| Consumer web sign-in | Passkey | Password plus TOTP |
| First-party web session | HttpOnly cookie session | Access token in memory plus refresh cookie |
| Public API for third parties | OAuth 2.0 and OIDC | Hashed API keys |
| Service to service | mTLS or signed workload identity | Client credentials, short-lived |
| Mobile app | Platform keystore plus refresh token | One password login, then tokens |
| Admin console | Passkey or hardware key | Password plus TOTP, never SMS alone |
| Account recovery | Recovery codes plus verified email | Support review with a delay |

A short set of rules covers most decisions:

- Prefer a credential the client cannot copy: a passkey over a password, a
  certificate over a shared key.
- If you must accept a password, add a second factor and check it against
  breach lists.
- Keep the lifetime of any credential as short as the use case allows, and
  rotate what you can.
- Store each secret in the form its threat requires: slow hash for passwords,
  fast hash or encryption for tokens, nothing for private keys.
- Treat recovery and logout as part of the mechanism, not as afterthoughts.

The rows map onto Jetleaf mechanisms: `OAuth2ResourceServer` and
`JwtTokenProvider` for API tokens, `X509AuthenticationProvider` for
certificates, and `HttpSessionSecurityContextRepository` for the cookie
session. Passkeys and one-time codes are application-level flows.

A web security application opts in at the entry point. `@EnableWebSecurity`
installs the filter chain, `@EnableMethodSecurity` activates authorization
annotations, and `@JetleafApplicationStarter` marks the application for
scanning.

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_web_security/annotation.dart';

@EnableWebSecurity()
@EnableMethodSecurity(prePostEnabled: true)
@JetleafApplicationStarter()
class SecurityApplication {}

void main(List<String> args) async {
  await JetleafApplication.run(SecurityApplication(), args);
}
```

For the foundation these ideas rest on, read
[Security fundamentals](./security-fundamentals.md) and
[Threat model](./threat-model.md). For what happens after a credential is
accepted, read [Sessions, cookies and tokens](./sessions-cookies-and-tokens.md).
For federated identity with third parties, read
[OAuth 2 and OIDC](./oauth2-and-oidc.md).
