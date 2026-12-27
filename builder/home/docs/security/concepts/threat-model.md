---
title: Threat modeling for web applications
description: "Assets, actors, trust boundaries and the web threats a security stack is meant to stop."
---

# Threat modeling for web applications

A threat model is a short, durable list of what you protect, from whom, through which doors, and what stops each attempt. It is not a document you write once; it is the reasoning you repeat when a route, a dependency or a trust relationship changes.

This page gives the vocabulary, the recurring web threats and a worksheet you can fill in. It stays framework-agnostic: the controls are named here and described in the linked concept pages.

## Assets, actors and entry points

Four lists start every model.

**Assets** are the things whose loss, change or disclosure matters.

| Asset | Example | Harm if lost |
| --- | --- | --- |
| Confidential data | Reports, messages, health records | Disclosure, legal liability |
| Identity | Credentials, sessions, signing keys | Account takeover, impersonation |
| Integrity | Balances, orders, audit logs | Fraud, false records |
| Availability | The API, the database, the queue | Outage, lost revenue |
| Capability | Admin actions, deploy keys, cloud roles | Full compromise |
| Reputation | Customer trust, brand | Churn, incident cost |

**Actors** are anyone or anything that can act on an entry point.

| Actor | Capability | Motivation |
| --- | --- | --- |
| Anonymous internet client | Sends arbitrary requests | Curiosity, scanning, abuse |
| Authenticated customer | Valid session, own data | Accidental error, or curiosity about others' data |
| Privileged operator | Admin console, broad data access | Error, coercion, malice |
| Automated bot | Volume, parallelism, credential lists | Spam, scraping, stuffing |
| Attacker with a stolen token | Everything the victim could do | Impersonation, fraud |
| Compromised dependency | Code inside your process | Anything your process can do |
| Insider | Legitimate access plus knowledge | Data theft, sabotage |

**Entry points** are every place input or control enters. Enumerate them from the route table and the deployment, not from memory:

- HTTP method and path, including path parameters;
- query string, headers, cookies, body fields, multipart files;
- webhooks and third-party callbacks;
- redirect targets and return URLs;
- outbound requests your server makes on a user's behalf;
- queue messages, scheduled jobs and admin consoles;
- configuration, environment variables and secrets;
- the database connection itself, when a query is built from user input.

**Trust boundaries** are the lines between regions with different assumptions. The attack surface is the union of entry points reachable by an untrusted actor. Every entry point on the untrusted side of a boundary needs a control that the attacker cannot skip.

In Jetleaf, entry points are the routes a `SecurityFilterChain` matches with a `RequestMatcher` such as `PathPatternMatcher`. `FilterChainProxy` validates the raw request target with `SecurityRequestFirewall` before matching, and a request that matches no chain is denied.

The chain below scopes the whole `/api/**` surface and states which paths are public. Everything else under it needs an authenticated principal, and anything outside it matches no chain.

```dart title="lib/security/entry_point_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_web_security/annotation.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
@EnableWebSecurity()
class EntryPointConfig {
  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..authorizeHttpRequests((auth) {
          auth.requestMatchers(['/api/public/**']).permitAll();
          auth.anyRequest().authenticated();
        }))
      .build();
}
```

Web-layer samples on this page use `jetleaf_web_security`.

## STRIDE in one table

STRIDE is a brainstorming checklist. It names six ways an attacker can act against an asset, and each way points at a property that must hold.

| Category | Threat | Property violated | Web example | First control |
| --- | --- | --- | --- | --- |
| Spoofing | Pretending to be another identity | Authentication | Stolen cookie, forged token, credential stuffing | MFA, signature verification, session binding |
| Tampering | Changing data or code | Integrity | Parameter tampering, mass assignment, SQL injection | Server-side validation, parameterized queries |
| Repudiation | Denying an action | Non-repudiation | "I never transferred that" | Audit logs with trusted time and identity |
| Information disclosure | Reading what should be hidden | Confidentiality | IDOR, verbose errors, cached private pages | Object authorization, scoped queries, error hygiene |
| Denial of service | Making the service unusable | Availability | ReDoS, zip bomb, unbounded uploads | Limits, timeouts, quotas |
| Elevation of privilege | Gaining more power than granted | Authorization | Missing object check, role confusion | Deny by default, object checks, least privilege |

Use STRIDE per asset and per entry point, not once for the whole system. "Spoofing" against a session cookie is a different threat from "spoofing" against a webhook signature, and they need different controls.

STRIDE does not rate risk. After you list threats, decide which are plausible and which are expensive, and record the residual risk you accept.

Jetleaf maps the six categories to concrete controls: `Authentication` and `ProviderManager` for spoofing, `CsrfFilter` for tampering of state-changing requests, `AuthenticationEventPublisher` for repudiation, `AuthorizationManager` and scoped queries for information disclosure, `RateLimitingFilter` for denial of service, and `AuthorityAuthorizationManager` plus method-security interceptors for elevation of privilege.

The configuration below supplies the spoofing and elevation controls for one application: a password encoder, a user store with roles, a provider manager that publishes outcomes for the audit trail, and a role policy.

```dart title="lib/security/authentication_pods.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class AuthenticationPods {
  @Pod()
  PasswordEncoder passwordEncoder() =>
      PasswordEncoderFactories.createDelegatingPasswordEncoder();

  @Pod()
  UserDetailsService userDetailsService(PasswordEncoder encoder) =>
      InMemoryUserDetailsManager([
        SecurityUser.withRoles(
          username: 'alice',
          password: encoder.encode('correct horse battery staple'),
          roles: ['CUSTOMER'],
        ),
      ]);

  @Pod()
  AuthenticationEventPublisher eventPublisher() =>
      const NoOpAuthenticationEventPublisher();

  @Pod()
  AuthenticationManager authenticationManager(
    UserDetailsService users,
    PasswordEncoder encoder,
    AuthenticationEventPublisher events,
  ) =>
      ProviderManager(
        [
          DaoAuthenticationProvider(
            userDetailsService: users,
            passwordEncoder: encoder,
          ),
        ],
        eventPublisher: events,
      );

  @Pod()
  AuthorizationManager<Object?> customerPolicy() =>
      AuthorityAuthorizationManager<Object?>.hasRole('CUSTOMER');
}
```

## The recurring web threats

The categories below are the threats that appear in almost every web application. Each entry says what the attack is, how it lands, and which controls address it.

### Credential stuffing and password attacks

These attacks all target the same asset, an account, but differ in technique.

| Attack | What the attacker does | What it looks like |
| --- | --- | --- |
| Credential stuffing | Replays username/password pairs leaked from other breaches | Many accounts, few attempts each, high success against reused passwords |
| Password spraying | Tries a few common passwords against many accounts | "Summer2026" against thousands of usernames |
| Brute force | Tries many passwords against one account | One account, many attempts |
| Credential cracking | Attacks a stolen password database offline | No requests to your server at all |
| Phishing | Tricks the user into giving the credential or code | Looks like your login page |

Stuffing works because people reuse passwords; your own password policy cannot prevent it. Spraying works because weak passwords are common. Cracking works because a fast hash makes each guess cheap.

Controls, in rough order of value:

- **Multi-factor authentication** for every account that can cause harm, with phishing-resistant factors for administrators.
- **Breached-password screening** at registration and reset, so a known-compromised password is refused before it is stored.
- **Slow, memory-hard password hashing** so that a stolen database is expensive to crack. See [Password storage](./password-storage.md).
- **Rate limits and backoff** keyed by account, source address and subnet, not by one dimension alone, so distribution does not evade them. See [Abuse prevention](./abuse-prevention.md).
- **Uniform responses and timing**, so a failure never reveals whether the account exists.
- **Notification and revocation**: tell the user about new devices, and let them end sessions.
- **Lockout with care**: a hard lockout converts an attack into a denial of service against the account owner. Prefer exponential delay, challenges and alerts.

Jetleaf implements these in layers. `DaoAuthenticationProvider` masks an unknown username as `BadCredentialsException` and still performs a dummy hash so timing does not reveal the account, `PasswordEncoderFactories` defaults to Argon2id for storage, `RateLimitingFilter` bounds request volume, and `ProviderManager` publishes success and failure events through `AuthenticationEventPublisher`.

### Session hijacking and fixation

A session is server-side state keyed by a cookie or token. Hijacking is stealing that key; fixation is making the victim use a key the attacker already knows.

| Variant | How it works | Control |
| --- | --- | --- |
| Cookie theft via XSS | Script reads `document.cookie` or issues requests as the user | `HttpOnly`, output encoding, CSP |
| Token leakage | Token in a URL, Referer header, logs, analytics | Never put tokens in URLs; redact logs |
| Shared device | The next person uses the open session | Short idle timeout, explicit logout |
| Session fixation | Attacker plants a session id, victim logs in, id stays | Issue a new id on login and on privilege change |
| Session puzzling | Different components interpret the same id differently | One session authority; consistent attributes |
| Cookie tossing | A subdomain sets a cookie the parent trusts | `__Host-` prefix, scoped domains |
| Sidejacking | Network attacker reads a plaintext cookie | TLS everywhere |

A session id must be a high-entropy value generated by the server, accepted only from the cookie (not from a URL parameter), and rotated when the authentication level changes. Logout, password change and "sign out everywhere" must invalidate server-side state, not only clear the cookie in the browser. [Sessions, cookies and tokens](./sessions-cookies-and-tokens.md) covers lifetimes and storage.

Jetleaf models the session policy explicitly with `SessionCreationPolicy` (`always`, `ifRequired`, `never`, `stateless`) and rotates the identifier on login with `ChangeSessionIdAuthenticationStrategy`. Under `stateless`, the context repository is `NullSecurityContextRepository`, so an inbound session cookie is ignored.

### CSRF and XSS

These two are linked: XSS defeats most CSRF defenses, so fixing CSRF without fixing XSS leaves a hole.

**Cross-site request forgery (CSRF)** makes the victim's browser send a state-changing request with the victim's ambient credentials. The attacker cannot read the response, but the side effect is enough. It requires ambient credentials that the browser attaches automatically (usually cookies), a predictable request, and no check that the request was intentional.

Controls:

- `SameSite=Lax` or `Strict` cookies, which stop most cross-site sends;
- a synchronizer token or double-submit token bound to the session;
- `Origin` and `Referer` validation for state-changing requests;
- no state changes on `GET`;
- re-authentication for sensitive operations.

Content-type checks help but are not a substitute: a form can post `text/plain`, and some parsers are lenient.

**Cross-site scripting (XSS)** injects attacker-controlled code into a page. It comes in three shapes: reflected (the input is echoed in the response), stored (the input is saved and served later) and DOM-based (client code writes untrusted data into a dangerous sink). The impact is the attacker's code running with the victim's origin: it can read the DOM, send requests as the victim, and exfiltrate data. `HttpOnly` protects the cookie value but does not stop the script from making authenticated requests.

Controls:

- context-aware output encoding (HTML, attribute, JavaScript, CSS, URL are different contexts);
- auto-escaping template engines, and sanitization only where HTML input is genuinely required;
- a Content Security Policy with nonces or hashes, and no `unsafe-inline`;
- avoiding dangerous sinks such as `innerHTML` with untrusted input;
- `HttpOnly`, `Secure` and `SameSite` cookies to reduce the blast radius.

See [Browser security](./browser-security.md) for the cookie and header details.

Jetleaf provides `CsrfFilter` with cookie or session repositories and XOR-masked tokens, and `SecurityHeadersFilter` with a CSP writer that injects a per-response nonce. CSRF is enabled by default on a chain; a bearer-token API disables it explicitly with `csrf((csrf) => csrf.disable())`.

The browser chain below keeps CSRF enabled, adds a CSP, bounds request volume and pins the session policy. A state-changing request from another origin has to carry the token, and an injected script is constrained by the CSP.

```dart title="lib/security/browser_chain.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/annotation.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
@EnableWebSecurity()
class BrowserChainConfig {
  @Pod()
  SecurityFilterChain browserChain(AuthenticationManager manager) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/app/**'))
            ..authenticationManager(manager)
            ..headers(const SecurityHeadersConfig(
              contentSecurityPolicy: "default-src 'self'",
            ))
            ..rateLimit(const RateLimitConfig(
              capacity: 60,
              refillTokens: 60,
              refillPeriod: Duration(minutes: 1),
            ))
            ..sessionManagement((session) => session
                .sessionCreationPolicy(SessionCreationPolicy.ifRequired))
            ..authorizeHttpRequests((auth) {
              auth.requestMatchers(['/app/login']).permitAll();
              auth.anyRequest().authenticated();
            }))
          .build();
}
```

### Broken object-level authorization (IDOR)

Insecure direct object reference is the name for a missing object-level check: the caller controls an identifier, and the handler verifies who they are but not whether they may act on that object.

```text
GET /api/reports/43      # logged in as alice, report 43 belongs to bob
HTTP/1.1 200 OK
{"id":43,"ownerId":"bob","totalCents":800}
```

Variants to look for:

- **Horizontal**: same role, different user's object.
- **Vertical**: a lower-privileged caller reaches an administrative function.
- **Identifier in any location**: path, query, body, header, GraphQL node id, file name, batch list.
- **Mass assignment**: the body contains `ownerId` and the binder writes it.
- **Secondary objects**: the main object is checked, but a related attachment, comment or invoice is not.
- **Enumeration**: sequential ids let an attacker walk the space; unguessable ids slow them down but are not authorization.

Controls: a policy check per object, performed on the loaded object; queries scoped to the caller's tenant or ownership; deny by default; and tests that exercise two principals against each other's data. [Access control models](./access-control-models.md) covers the policy shapes.

Jetleaf applies object checks with `AuthorizationManager` rules and method security. `@PreAuthorize` can inspect method arguments and `@PostAuthorize` can inspect the returned object, so the check runs on the loaded object rather than on the route alone. `AuthorizationDecision` records an explicit denial, which the request boundary turns into 403.

### Token replay, algorithm confusion and key confusion

Bearer tokens are credentials: whoever holds one can use one. Three failure families matter.

**Replay.** An attacker who obtains a token reuses it, and the server cannot tell the difference. Controls include short lifetimes, audience restriction, revocation lists or `jti` replay caches, secure storage, and sender-constrained tokens (mutual TLS or DPoP) where the risk justifies them.

**Algorithm confusion.** The verifier trusts the `alg` header from the token. The classic attack sets `alg` to `HS256` and signs with the server's RSA public key, which the server then uses as an HMAC secret. Another sets `alg` to `none`. Controls: an allowlist of algorithms on the verifier, a library API that takes the expected algorithm rather than reading it from the token, and a rejection of `none`.

**Key confusion.** The verifier resolves a key from attacker-influenced data: a `kid` used in a file path or query, a `jku` or `x5u` header pointing at an attacker's key set, or a key set that contains both symmetric and asymmetric keys. Controls: resolve keys only from the configured issuer's key set, ignore key URLs unless explicitly allowlisted, validate `kid` against known values, and separate keys by purpose.

Every one of these is made worse by skipping claim checks. Verify the signature, then verify `iss`, `aud`, `exp`, `nbf` and the token type. [JWT and JOSE](./jwt-and-jose.md) and [OAuth 2 and OpenID Connect](./oauth2-and-oidc.md) go deeper.

Jetleaf closes the algorithm-confusion family by construction. `DartJwtDecoder` verifies with a configured key and a closed algorithm allowlist, `JwtValidator` checks issuer, audience and expiry with a clock skew, and `JwtTokenProvider.hmac` only issues HS256 and only accepts HS256 on verification.

The service below injects a configured provider and trusts a token only after `verifyToken` has checked the signature and claims. `obtainSubject` and `obtainAudience` read the validated claims.

```dart title="lib/security/token_verification_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class JwtPods {
  @Pod()
  JwtTokenProvider jwtTokenProvider() => JwtTokenProvider.hmac(
        secret: 'a-long-random-signing-secret',
        issuer: 'https://issuer.example.com',
        audience: 'orders-api',
      );
}

@Service()
class TokenVerificationService {
  final JwtTokenProvider _tokens;

  const TokenVerificationService(this._tokens);

  Future<void> verify(String compactJwt) async {
    final claims = await _tokens.verifyToken(compactJwt);
    print('${claims.obtainSubject()} for ${claims.obtainAudience()}');
  }
}
```

### SSRF, injection, open redirect

**Server-side request forgery (SSRF)** is the server fetching a URL chosen by the caller. The target is often not the public internet but the server's own network: cloud metadata endpoints, localhost admin services, internal dashboards.

Controls: allowlist schemes, hosts and ports; resolve the host and check the resulting IP against private ranges, then connect to that resolved address to avoid DNS rebinding; disable redirects or revalidate each hop; apply network egress policy; require authentication on internal services; and do not return the fetched body to the caller unless it is needed.

**Injection** happens when data is concatenated into an interpreter: SQL, NoSQL, shell, LDAP, template, header or log. The root cause is the same in each case, a boundary between data and code that the program does not preserve.

Controls: parameterized queries or safe query builders; no shell with user input; allowlists for identifiers that cannot be parameterized; context-specific encoding; least-privilege database and OS users; and error messages that do not echo the interpreter's input.

**Open redirect** takes a caller-supplied target such as `?next=` and redirects there after login. It enables phishing on your domain, leaks tokens through the `Referer`, and undermines OAuth `redirect_uri` checks.

Controls: allow only relative paths, or map opaque keys to a server-side allowlist of exact destinations. For OAuth, compare `redirect_uri` exactly against registered values, with no prefix or substring matching and no wildcard subdomains.

No framework control replaces input handling here. Jetleaf adds `SecurityRequestFirewall`, which rejects a request target that is ambiguous for the router before any chain matches, and the data layer binds query parameters instead of concatenating them.

### Abuse: enumeration, brute force, scraping

Abuse is not always a memory-safety bug; often it is the application working exactly as designed, at scale.

- **Enumeration** learns which accounts, ids or resources exist from differences in response, status or timing: "user not found" versus "wrong password", a registration form that rejects an existing email, a reset form that responds faster for unknown accounts.
- **Brute force** guesses secrets; distributed sources defeat per-IP limits.
- **Scraping** harvests content, prices or user lists. It is sometimes legitimate; the control is a policy and a quota, not a wall.

Controls: uniform messages and comparable timing, rate limits keyed by multiple dimensions, authenticated access to non-public data, pagination caps, anomaly detection, and challenges (CAPTCHA, proof of work) as a last resort because they tax real users too. [Abuse prevention](./abuse-prevention.md) covers the trade-offs.

Jetleaf's `RateLimitingFilter` is a bounded token bucket. `RateLimitConfig` sets capacity, refill tokens, refill period and trusted proxies. A rejected request gets HTTP 429 with `Retry-After` and `X-RateLimit-Remaining: 0`, and the chain does not continue.

## Drawing the trust boundaries

Draw the system before you list threats. Use boxes for components, arrows for data flow, and a dashed line wherever the answer to "do we control this?" changes.

```mermaid
flowchart LR
  B[Browser] --> W[CDN or WAF]
  W --> A[Application]
  A --> I[Identity provider]
  A --> D[(Database)]
  A --> T[Third-party API]
  O[Operator] --> M[Admin console]
  M --> A
```

Every arrow is a boundary to label with the protocol, the data and who controls each end.

For each crossing, answer:

| Question | Why it matters |
| --- | --- |
| Do we operate both ends? | If not, the other end can change or lie. |
| Who can influence the data? | Attacker-controlled input needs a control on the receiving side. |
| Where does identity change? | The point where a request becomes a principal is the authentication boundary. |
| Where does data leave our control? | Logs, analytics, third parties and backups are disclosure paths. |
| What is the weakest crossing? | Effort should follow the weakest boundary, not the most interesting one. |

Some boundaries are inside one process. Two tenants share a database; a plugin runs in the same isolate as the core; an admin endpoint and a public endpoint share a connection pool. "Same process" is not "same trust".

Jetleaf's boundary is the `FilterChainProxy`: every request enters through it, it runs the firewall first, and it clears the `SecurityContextHolder` context in a `finally` block on every path.

A complete application declares the starter, enables web security, contributes a chain, and runs through `JetleafApplication.run`. The proxy the framework installs is the boundary every request crosses.

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/annotation.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@JetleafApplicationStarter()
@EnableWebSecurity()
class ReportsApplication {}

@Configuration()
class FilterChainConfig {
  @Pod()
  SecurityFilterChain apiChain(AuthenticationManager manager) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..authenticationManager(manager)
            ..authorizeHttpRequests(
              (auth) => auth.anyRequest().authenticated(),
            ))
          .build();
}

void main(List<String> args) async {
  await JetleafApplication.run(ReportsApplication(), args);
}
```

## From threat to control

A threat without a control is a note; a control without a threat is decoration. The mapping chain is:

1. **Asset**: what you protect.
2. **Actor**: who wants it.
3. **Entry point**: how they reach it.
4. **Threat**: what they do, expressed in STRIDE plus a concrete technique.
5. **Control**: what stops, detects or corrects it.
6. **Verification**: the test, monitor or alert that proves the control works.
7. **Residual risk**: what remains, and whether you accept it.

One threat often needs several controls, and one control covers several threats. A control must sit where it can observe the attack: a length limit at the edge cannot stop a missing object check in the domain, and an object check cannot stop a request body from exhausting memory.

Two errors are common enough to name.

**Authentication is not authorization.** A request can carry a perfectly valid principal and still be an attack, because the principal asks for someone else's object. Every request must answer both questions: who is this, and may they do this to that.

**A valid signature does not mean the token was meant for your service.** A signature proves that the bytes were produced by someone holding the key and were not altered. It does not prove that the token was issued to you, for this purpose, at this time, for this subject. If two services share an issuer or a key, a token minted for one verifies at the other until the audience check rejects it. Check `iss`, `aud`, `exp`, `nbf` and the token type, and take keys only from the issuer you trust.

The table below maps each threat to its primary controls and to the page that explains them.

| Threat | Control | Page |
| --- | --- | --- |
| Credential stuffing | MFA, breached-password screening, multi-dimensional rate limits | [Credentials and factors](./credentials-and-factors.md), [Abuse prevention](./abuse-prevention.md) |
| Stolen password database | Argon2id or another slow hash, per-password salts | [Password storage](./password-storage.md) |
| Session hijacking | `HttpOnly`, `Secure`, `SameSite`, rotation, short lifetime | [Sessions, cookies and tokens](./sessions-cookies-and-tokens.md), [Browser security](./browser-security.md) |
| Session fixation | New session id on login and privilege change | [Sessions, cookies and tokens](./sessions-cookies-and-tokens.md) |
| CSRF | `SameSite`, synchronizer token, `Origin` check | [Browser security](./browser-security.md) |
| XSS | Context-aware encoding, sanitization, CSP | [Browser security](./browser-security.md) |
| IDOR | Per-object policy, scoped queries, two-principal tests | [Access control models](./access-control-models.md), [Security fundamentals](./security-fundamentals.md) |
| JWT algorithm confusion | Verifier algorithm allowlist, expected key type | [JWT and JOSE](./jwt-and-jose.md) |
| Token replay | Short TTL, audience check, sender-constrained tokens | [JWT and JOSE](./jwt-and-jose.md) |
| OAuth redirect abuse | Exact `redirect_uri` allowlist, PKCE, `state` | [OAuth 2 and OpenID Connect](./oauth2-and-oidc.md) |
| Cleartext traffic | TLS with certificate verification, HSTS | [Transport security](./transport-security.md) |
| Enumeration and scraping | Uniform responses, quotas, authenticated access | [Abuse prevention](./abuse-prevention.md) |
| SSRF | Egress allowlist, post-resolution IP checks, no redirects | This page, above |
| Injection | Parameterized queries, least privilege | This page, above |

In Jetleaf terms, the control column is usually an `AuthorizationManager` (a decision), an `AuthenticationProvider` (a credential check), or a filter such as `CsrfFilter` (a request guard). `AuthorizationDecision` makes the outcome explicit, and `AuthenticationTrustResolver` keeps a remembered login from counting as a full one.

The service below evaluates both parts of a control: it refuses a remembered login for a sensitive action, then asks the policy about the loaded resource. Both collaborators are injected.

```dart title="lib/security/access_control_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';

@Configuration()
class AccessControlPods {
  @Pod()
  AuthenticationTrustResolver trustResolver() =>
      const AuthenticationTrustResolverImpl();
}

@Service()
class AccessControlService {
  final AuthorizationManager<Object?> _reports;
  final AuthenticationTrustResolver _trust;

  const AccessControlService(this._reports, this._trust);

  void check(Authentication authentication, Object resource) {
    // A remembered login is authenticated but not fully trusted.
    if (!_trust.isFullyAuthenticated(authentication)) {
      throw InsufficientAuthenticationException(
        'Re-authenticate before acting on this resource.',
      );
    }

    if (!_reports.check(() => authentication, resource).isGranted()) {
      throw AccessDeniedException('The caller may not act on this resource.');
    }
  }
}
```

## A threat worksheet you can fill in

Keep the worksheet next to the code, one entry per feature or entry point, and update it when a route is added. The JSON below is a valid starting point.

```json title="security/threat-worksheet.json"
{
  "feature": "GET /api/reports/{id}",
  "assets": ["report contents", "owner identity", "tenant isolation"],
  "actors": ["anonymous caller", "signed-in customer", "support staff"],
  "entryPoints": [
    "path parameter id",
    "Authorization header",
    "query string"
  ],
  "threats": [
    {
      "id": "T1",
      "stride": "Information disclosure",
      "threat": "A customer changes the id and reads another customer's report.",
      "control": "Load the report, then check ownership or tenant before writing the body.",
      "verify": "As alice, request bob's report id; expect 403 or 404."
    },
    {
      "id": "T2",
      "stride": "Elevation of privilege",
      "threat": "A token without report:read reaches the handler because the route rule is missing.",
      "control": "Deny by default; declare each route's required permission explicitly.",
      "verify": "Remove the route rule in a test and expect 403."
    },
    {
      "id": "T3",
      "stride": "Spoofing",
      "threat": "A token signed with the wrong key or algorithm is accepted.",
      "control": "Allowlist the algorithm, verify with the issuer's key, check iss and aud.",
      "verify": "Send an HS256 token signed with the public key; expect 401."
    },
    {
      "id": "T4",
      "stride": "Denial of service",
      "threat": "An oversized path or query exhausts parsing.",
      "control": "Bound path, header and query length at the edge.",
      "verify": "Send a 1 MB path; expect 414, not a timeout."
    }
  ]
}
```

| Field | Holds | Rule |
| --- | --- | --- |
| `feature` | The unit being modeled | One route, screen or integration |
| `assets` | What the feature touches | Name data and capability, not vague categories |
| `actors` | Who can reach it | Include anonymous, authenticated, privileged and automated |
| `entryPoints` | Where input enters | Include headers and query strings, not only the body |
| `threats[].id` | Stable label | Referenced by tests and commits |
| `threats[].stride` | The STRIDE category | One primary category per row |
| `threats[].threat` | The concrete attack | Specific enough that a reviewer can reproduce it |
| `threats[].control` | What stops or detects it | A mechanism, not an intention |
| `threats[].verify` | How you know it works | A test with an expected status, or a monitor with an expected signal |

A worksheet is finished when every row has a `verify` you could run and a control you could point to in code or configuration. Rows with "validate input" as the control are unfinished; rows with "test that alice cannot read bob's report" are not.

Row T1 is the object-level check. The controller below pairs a route rule with an object rule: `@PreAuthorize` requires `report:read` before the handler runs, and `@PostAuthorize` compares the loaded object's owner with the caller before the result is returned. Dropping the second annotation is exactly the IDOR bug.

```dart title="lib/security/report_controller.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@Configuration()
@EnableMethodSecurity(prePostEnabled: true)
class MethodSecurityConfig {}

@Service()
class ReportStore {
  final Map<int, Map<String, Object?>> _rows = {
    42: {'id': 42, 'ownerId': 'alice', 'totalCents': 1200},
    43: {'id': 43, 'ownerId': 'bob', 'totalCents': 800},
  };

  Map<String, Object?>? findById(int id) => _rows[id];
}

@RestController('/api/reports')
class ReportController {
  final ReportStore _store;

  const ReportController(this._store);

  @GetMapping(path: '/{id}')
  @PreAuthorize("hasAuthority('report:read')")
  @PostAuthorize("returnObject.ownerId == authentication.name")
  Map<String, Object?> read(@PathVariable(value: 'id') int id) =>
      _store.findById(id) ?? {'error': 'not_found'};
}
```

The `@PostAuthorize` expression resolves `ownerId` from the returned map and `name` from the authentication. When the map has no `ownerId`, the comparison cannot resolve and the decision is a denial, so a missing object becomes 403 unless you deliberately map it to 404. Method security is applied by a proxy generated at `jl build`, so the annotations are inert on a class that was not proxied.

For the vocabulary these threats assume, read [Security fundamentals](./security-fundamentals.md). For the mechanisms behind the controls, see [Credentials and factors](./credentials-and-factors.md), [Sessions, cookies and tokens](./sessions-cookies-and-tokens.md), [Transport security](./transport-security.md), [Access control models](./access-control-models.md), [JWT and JOSE](./jwt-and-jose.md), [OAuth 2 and OpenID Connect](./oauth2-and-oidc.md), [Browser security](./browser-security.md), [Password storage](./password-storage.md) and [Abuse prevention](./abuse-prevention.md).
