---
title: Security fundamentals
description: "Authentication, authorization and the trust boundaries they protect, explained without framework specifics."
---

# Security fundamentals

Every request that reaches a web application forces two decisions: who is making it, and whether that caller may do what it asks. This page defines the vocabulary and the trust boundaries behind those decisions. It is for anyone who writes, reviews or operates a web service and needs the model before the mechanisms. The mechanisms themselves live in the pages linked throughout.

## The two questions: who are you and may you

An access decision is a triple: a **subject**, an **action** and a **resource**.

> May `bob` `read` `report 42`?

Authentication answers the first part. Authorization answers the rest. They are separate steps because they fail differently, are performed by different components, and produce different responses when they fail.

### Authentication establishes identity

Authentication is the process of verifying a claim of identity. The caller says "I am bob", presents evidence, and the application checks that evidence against something it trusts: a stored password hash, a public key, a one-time code, a certificate, or a signed token from an identity provider.

The result is an **authenticated principal**: a local representation of the caller with an identifier and whatever attributes survived verification. The result is not "bob is trustworthy" or "bob may read reports". It is only "the caller controls the credential that was issued to bob".

Authentication has several shapes:

| Shape | Evidence | Typical use |
| --- | --- | --- |
| Knowledge | Password, PIN, recovery phrase | Human login |
| Possession | One-time code, hardware key, device certificate | Second factor, service identity |
| Inherence | Fingerprint, face | Unlocking a local device |
| Delegation | Signed token from an identity provider | Single sign-on, API calls |
| Channel | Mutual TLS certificate | Service-to-service calls |

Two or more independent shapes make **multi-factor** authentication. Two passwords are not two factors; they are two instances of the same factor. The details of factors and how they combine are in [Credentials and factors](./credentials-and-factors.md).

An application can also have an **anonymous principal**. It is still a principal, with no identity and no authorities. Treating "no principal" as a special case everywhere is error-prone; a first-class anonymous principal lets the same policy code handle every request.

Authentication says nothing about intent. A stolen credential authenticates the thief exactly as well as the owner. That is why authentication is followed by authorization, and why the rest of this page is mostly about what authentication does not cover.

In Jetleaf, an authenticated caller is an `Authentication`. The interface carries a principal, credentials, a set of authorities and an `isAuthenticated()` method. `UsernamePasswordAuthenticationToken` represents a form or basic credential, and `JwtAuthenticationToken` represents a bearer principal. Credentials are verified by an `AuthenticationProvider` driven by `ProviderManager`; `DaoAuthenticationProvider` verifies them against a `UserDetailsService` and a `PasswordEncoder`.

### Authorization decides permission

Authorization evaluates a policy over the principal, the action, the resource and often additional context such as tenant, time or network.

```text
decision = policy(principal, action, resource, context)
```

The decision is **allow** or **deny**, and a production system usually records **why**. Policies come in several families:

| Model | The policy is expressed as | Fits when |
| --- | --- | --- |
| Role-based (RBAC) | The principal holds roles, roles hold permissions | Responsibilities are stable and job-shaped |
| Attribute-based (ABAC) | Rules over attributes of principal, resource and environment | Decisions depend on many facts |
| Relationship-based (ReBAC) | The resource's relationships, such as owner or shared-with | Sharing graphs are the core |
| Capability-based | The principal presents an unforgeable grant | Delegation is explicit and narrow |

Most systems mix them: a role gates the route, and an ownership check gates the object. [Access control models](./access-control-models.md) covers the trade-offs.

Authorization has two granularities, and you need both:

- **Coarse**: may this caller use this endpoint at all? It depends on the route, not on which row is requested.
- **Fine**: may this caller act on this particular object? It depends on the row, the tenant, or the relationship.

A route check that passes says nothing about the object. The most common authorization bug is a correct coarse check and a missing fine one.

Jetleaf expresses a policy as an `AuthorizationManager<T>`. Its `check` method receives a lazy `AuthenticationSupplier` and a context, and returns an `AuthorizationDecision` that is granted, denied or abstained. `AuthorityAuthorizationManager` checks roles and authorities, and `RequestMatcherDelegatingAuthorizationManager` applies request rules first-match-wins.

### Why 401 and 403 are different

The HTTP status codes encode the difference between the two questions.

| Status | Name | Meaning | Client reaction |
| --- | --- | --- | --- |
| 401 | Unauthorized | The request has no valid authentication credentials, or they failed. | Obtain credentials, refresh them, or prompt the user to sign in. |
| 403 | Forbidden | The caller is authenticated, but the policy denies the action. | Do not retry the same request with the same identity; request access or use another identity. |

The names are historical: 401 is about authentication despite being called "Unauthorized". A 401 response is a **challenge** and carries `WWW-Authenticate` describing the scheme the server expects:

```text
HTTP/1.1 401 Unauthorized
WWW-Authenticate: Bearer realm="reports", error="invalid_token"
```

Returning 401 when the caller is authenticated but not permitted is a defect. It tells the client to re-authenticate, which cannot help, and it hides the policy denial from dashboards that count 401s as login failures. Returning 403 for a missing credential is the mirror defect: the client learns that the identity is fine and only the permission is missing.

There is a deliberate exception. When revealing that a resource exists is itself a leak, an object-level denial may return **404** instead of 403. The caller cannot distinguish "not yours" from "not there". Choose one convention per API and document it; mixing the two leaks the existence of resources through the difference.

In Jetleaf, `ExceptionTranslationFilter` turns these outcomes into responses. An `AuthenticationException`, or an `AccessDeniedException` for an anonymous or remembered principal, becomes a 401 challenge from an `AuthenticationEntryPoint`. A denial for a trusted principal goes to the `AccessDeniedHandler` that writes the 403. `InsufficientAuthenticationException` is the authentication failure used when the principal is missing or not trusted enough.

The service below performs both questions in order: it authenticates the caller, then evaluates the `report:read` policy. Both collaborators are injected, so the pods that build them appear in the next section.

```dart title="lib/security/report_access_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class ReportAccessService {
  final AuthenticationManager _authenticationManager;
  final AuthorizationManager<Object?> _readReport;

  const ReportAccessService(
    this._authenticationManager,
    this._readReport,
  );

  Future<void> readReport(
    String username,
    String password,
    int reportId,
  ) async {
    final authentication = await _authenticationManager.authenticate(
      UsernamePasswordAuthenticationToken.unauthenticated(
        principal: username,
        credentials: password,
      ),
    );

    final decision = _readReport.check(() => authentication, null);
    if (!decision.isGranted()) {
      throw AccessDeniedException('report:read is required.');
    }

    print('${authentication.obtainName()} reads report $reportId');
  }
}
```

## The principal, the credential, the authority

These terms are used loosely in casual writing and precisely in security code. Learn the precise meanings.

| Term | Definition | Example |
| --- | --- | --- |
| Subject | The identity that an action is performed by or on behalf of. | `user:alice`, `service:reports` |
| Principal | The application's object representing the authenticated subject. | An object with `subjectId` and authorities |
| Identity | The stable name of a subject. | A user id, a certificate subject |
| Credential | Evidence presented to prove control of an identity. | Password, bearer token, client certificate |
| Factor | A category of evidence. | Knowledge, possession, inherence |
| Authority | A permission label granted to a principal. | `report:read`, `admin` |
| Role | A named bundle of authorities. | `auditor` implies `report:read` and `report:export` |
| Scope | A limit that a delegated grant carries. | `reports:read` in an OAuth2 grant |
| Resource | The thing acted on. | Report 42, tenant acme |
| Action | What is attempted on the resource. | Read, export, delete |
| Policy | The rule that maps the triple to a decision. | Owner or admin may read |
| Decision | The outcome. | `allow`, `deny` |
| Session | Server-side state tied to a cookie or token. | A row keyed by a session id |
| Token | A portable credential, often self-contained and signed. | A JWT access token |
| Claim | A statement inside a token. | `sub`, `aud`, `exp`, `scope` |
| Audit record | The durable account of what was decided. | `bob read report:42 denied` |

Three distinctions matter:

**A principal is not an account.** It can represent a person, a service, a device or an anonymous caller. A user account is one source of principals, not the only one.

**A credential is not an identity.** A token names a subject, but possession is what the server verifies. A stolen token is a valid credential for the wrong person. That is why tokens are short-lived, bound where possible, and revocable. See [Sessions, cookies and tokens](./sessions-cookies-and-tokens.md).

**An authority is not a role, and a role is not a policy.** Authorities are the atomic permissions a check consults. Roles group them. The policy decides whether the held authorities suffice for this action on this resource. Code that checks `principal.roles.contains('ADMIN')` inside a handler has collapsed all three into one string and made the rule impossible to change.

The word **authority** has a second meaning: the party that issued a credential, such as a certificate authority or an identity provider. The context disambiguates. When this page says "the authority" in the permission sense, it means the granted label; when it says "the issuing authority", it means the trusted issuer.

Jetleaf keeps these distinctions in separate types. `Authentication` carries the principal, `GrantedAuthority` is the permission label and `SimpleGrantedAuthority` is its concrete value, `SecurityUser` implements `UserDetails` and builds authorities from roles and permissions, and `AuthenticationTrustResolver` classifies a token as anonymous, remembered or fully authenticated.

The configuration below supplies the pods that `ReportAccessService` consumes. `SecurityUser.withRoles` turns a role and a permission into authorities, the encoder hashes the stored password, `DaoAuthenticationProvider` verifies a credential against both, and `AuthorityAuthorizationManager` is the policy.

```dart title="lib/security/security_pods.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class SecurityPods {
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
          authorities: ['report:read'],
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

  @Pod()
  AuthorizationManager<Object?> readReportPolicy() =>
      AuthorityAuthorizationManager<Object?>('report:read');
}
```

## Trust boundaries in one request

A **trust boundary** is a line where data or control passes from a region with one set of assumptions into a region with another. At every crossing you decide what to keep, what to validate and what to discard.

The useful mental habit is to ask, for each arrow: *what is the worst thing that can cross here, and what code rejects it?* If the answer is "nothing, because it is internal", the boundary is not internal; it is unguarded.

```mermaid
flowchart LR
  U["Browser or client<br/>(untrusted)"] -->|TLS| P["Proxy or gateway<br/>(edge)"]
  P --> W["Router and filters<br/>(application)"]
  W --> S["Service and policy<br/>(domain)"]
  S --> DB[("Database<br/>(data)")]
```

Each arrow crosses a boundary: transport terminates at the edge, untrusted HTTP enters the application, application calls enter the domain, and domain reads and writes enter the data store.

Jetleaf runs each request through a `FilterChainProxy`. The proxy validates the request target with a `SecurityRequestFirewall`, selects the first matching `SecurityFilterChain`, and denies a request that matches no chain. Identity that crosses the application boundary is bound to a forked zone by `SecurityContextHolder`, so concurrent requests on one isolate never share a mutable context.

### Transport

The transport boundary separates the network from the process that serves the request. The network is untrusted: it can read, modify, reorder and replay traffic. TLS with certificate verification protects confidentiality and integrity in transit. Without verification, encryption hides the content from a passive observer but not from an active attacker who presents any certificate.

Two details are easy to miss. First, TLS usually terminates at the edge, so the last hop to your application may be plaintext unless you encrypt it too. Second, the client's certificate trust is only as good as the client's clock, CA store and host name checking. [Transport security](./transport-security.md) covers the policies.

### Edge

The edge is the proxy, gateway, CDN or load balancer in front of the application. It can normalize paths, cap request sizes, rate limit, terminate TLS, and add headers that describe the original request.

The edge is trusted only to the extent that it is configured to be. The classic failure is a header such as `X-Forwarded-For` or `X-Forwarded-Proto` that the edge is supposed to set but that the application also accepts from the client. If the edge appends rather than replaces, a client can spoof the value. Another failure is a disagreement about path normalization: the edge decides `/admin` is public while the application routes `//admin` or `/%61dmin` to the admin handler. Both components must agree on how the path is decoded, or one of them is bypassed.

### Application

The application boundary is where HTTP becomes typed data: the router, filters, authentication, session loading, CSRF checks, content negotiation and body parsing.

Everything arriving here is untrusted, even after TLS. TLS says the bytes came from the network intact; it says nothing about who sent them or whether they are well-formed. A valid certificate authenticates the server to the client, not the client to the server.

### Domain

The domain is your services and policy code. Calls here come from your own code, which feels trustworthy, but the caller may be a different endpoint, a scheduled job, an admin console or a compromised component. "Internal" is a network location, not an authorization decision. Object-level checks and business invariants belong here, close to the object they protect.

### Data

The data boundary is the repository or database connection. It is the last place a scope can be enforced. Parameterized queries prevent injection, scoped queries prevent cross-tenant reads, and database roles or row-level security prevent a bug in the layers above from reading everything.

The data layer must not assume that the domain layer checked. It should be safe when called from a new code path that forgot.

At the application boundary the chain declares which requests it guards and what happens when a caller is unknown. A request that does not match `/api/**` matches no chain and is denied.

```dart title="lib/security/web_security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_web_security/annotation.dart';
import 'package:jetleaf_web_security/authorization.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
@EnableWebSecurity()
class WebSecurityConfig {
  @Pod()
  SecurityFilterChain apiChain(AuthenticationManager manager) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..csrf((csrf) => csrf.disable())
            ..authenticationManager(manager)
            ..exceptionHandling((exceptions) {
              exceptions.authenticationEntryPoint(
                const BearerAuthenticationEntryPoint(realm: 'reports'),
              );
              exceptions.accessDeniedHandler(const JsonAccessDeniedHandler());
            })
            ..authorizeHttpRequests((auth) {
              auth.requestMatchers(['/api/public/**']).permitAll();
              auth.anyRequest().authenticated();
            }))
          .build();
}
```

:::note
`HttpSecurity`, `SecurityFilterChain`, `FilterChainProxy`, `PathPatternMatcher` and `SecurityHeadersConfig` live in `package:jetleaf_web_security/config.dart` and `package:jetleaf_web_security/filter.dart`.
:::

## Where checks belong

A check is useful only where it has enough information and cannot be skipped. The three layers below are not alternatives; each answers a question the others cannot.

| Check | Layer | Question it answers | Typical failure response |
| --- | --- | --- | --- |
| TLS and certificate validation | Transport | Am I talking to the real server, privately? | Abort the connection |
| Host allowlist, size limits, rate limits | Edge | Is this a plausible request at all? | 400, 413, 429 |
| Authentication | Application | Who is calling? | 401 |
| Route authorization | Application | May this principal use this endpoint? | 403 |
| Object authorization | Domain | May this principal act on this object? | 403, or 404 to hide existence |
| Invariant validation | Domain | Is the requested state change valid? | 400, 409, 422 |
| Query scoping and row security | Data | May this connection see this row at all? | Empty result or database error |
| Audit | Cross-cutting | What was decided, by whom, on what? | No response; a durable record |

### Coarse at the edge

The edge checks what it can know without understanding your domain: is TLS valid, is the host one you serve, is the body within limits, is this source flooding you, is the route one that exists. It is the right place for rate limiting and for rejecting malformed traffic before it costs parsing work.

The edge cannot make fine decisions because it does not know which object the request targets. It can know that `/api/reports/42` is a reports route; it cannot know that report 42 belongs to alice.

### Fine at the method

Method-level authorization has the principal, the action and the loaded resource in one place. That is the only place where a policy like "the owner or an auditor may read this report" can be evaluated correctly.

Two rules make it sound:

- **Check the object you act on.** If you load an object by id, check it, then write by id again, a concurrent change can swap what the id points to between the check and the write. Check and act on the same loaded instance, inside the same transaction or lock.
- **Check every path.** A method check is only as good as the proxy or interceptor that applies it. Self-calls, direct construction, and alternate entry points bypass it.

### Final at the data

The data layer is the backstop. If the request is allowed, the query should still be scoped to what the caller may see:

```text
SELECT ... FROM reports WHERE id = 42 AND tenant_id = 'acme'
```

rather than `WHERE id = 42` followed by a check in Dart. Scoping the query means a forgotten check returns nothing instead of someone else's row. Row-level security in the database extends the same idea to every statement, including ones written later by someone who never read this page.

A check at one layer only fails in a predictable way:

| Only this check exists | What gets through |
| --- | --- |
| Edge | Any authenticated caller on any object; object ids are enumerable. |
| Method | Any code path that does not go through the proxy; direct repository calls. |
| Data | Nothing unauthorized, but poor error messages, no audit, and no explanation of the denial. |

The Jetleaf layers line up with this table. `FilterChainProxy` and the filters cover the application boundary, `AuthorizationManager` rules and method-security interceptors cover route and object checks, and scoped repository queries cover the data boundary. `@PreAuthorize` and `@PostAuthorize` are the method-level checks; both are inert on a class that was not proxied by `jl build`.

The controller below puts the fine-grained checks next to the object: `@PreAuthorize` gates the route before the method runs, and `@PostAuthorize` inspects the loaded result before it is returned. `@EnableMethodSecurity` turns the annotations into interceptors.

```dart title="lib/security/report_controller.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@Configuration()
@EnableMethodSecurity(prePostEnabled: true)
class MethodSecurityConfig {}

@Service()
class ReportService {
  final Map<int, Map<String, Object?>> _reports = {
    42: {'id': 42, 'ownerId': 'alice', 'totalCents': 1200},
  };

  Map<String, Object?> read(int id) =>
      _reports[id] ?? {'error': 'not_found'};

  Map<String, Object?> audit(int id) => {
        'reportId': id,
        'ownerId': _reports[id]?['ownerId'],
      };
}

@RestController('/api/reports')
class ReportController {
  final ReportService _reports;

  const ReportController(this._reports);

  @GetMapping(path: '/{id}')
  @PreAuthorize("hasAuthority('report:read')")
  Map<String, Object?> read(@PathVariable(value: 'id') int id) =>
      _reports.read(id);

  @GetMapping(path: '/{id}/audit')
  @PostAuthorize("returnObject.ownerId == authentication.name")
  Map<String, Object?> audit(@PathVariable(value: 'id') int id) =>
      _reports.audit(id);
}
```

Web-layer samples like this one use `jetleaf_web_security`.

## Fail closed

**Fail closed** means that when a security decision cannot be made, the result is deny. When it can be made and it is allow, the request proceeds.

The reasoning is about set sizes. The set of things a caller may do is small and enumerable; the set of things it may not do is everything else. An error that defaults to allow chooses from the second set. An error that defaults to deny chooses from the first, and the cost is a failed request rather than an unauthorized one.

Concretely, fail closed means:

- A route with no matching policy is denied. Public routes are declared public, not left public by omission.
- An exception thrown inside an authentication or authorization filter ends the request. It never falls through to the handler.
- An unknown authority or role does not match a wildcard rule.
- A token that fails verification is treated as no token at all.
- A policy service timeout produces a denial, or a previously stored explicit decision, never a blanket allow.
- A missing tenant is an error in tenant-scoped code, not an unscoped query.
- A database error in a row-security predicate fails the query instead of running it without the predicate.

| Failure | Fails closed | Fails open |
| --- | --- | --- |
| Policy service unreachable | Deny, or use a cached explicit decision | Allow everything |
| Unknown role | No rule matches | Wildcard matches |
| Exception in a filter | Request ends with 500 | Chain continues to the handler |
| Token parse error | Anonymous | Claims trusted as parsed |
| Missing route rule | Deny | Treated as public |
| Row-security predicate errors | Query fails | Query runs unscoped |
| MFA service down | Deny sensitive actions | Skip the second factor |

Fail closed has an availability cost, and you should plan for it rather than abandon it. You can degrade to a narrower capability (read-only, a cached allowlist of already-authorized operations), alert loudly, and keep a documented break-glass path that is itself authenticated and audited. What you cannot do is degrade to allow.

Test the failure path. Inject an exception into the filter and assert that the handler never runs. Remove a policy and assert a denial. A fail-closed claim that was never exercised is a comment.

Jetleaf fails closed in several places by default. `FilterChainProxy` returns 403 for an unmatched request, `ProviderManager` rejects a provider result whose `isAuthenticated()` is false, `AuthorizationDecision.ABSTAINED` is not a grant, and `DaoAuthenticationProvider` masks an unknown username as `BadCredentialsException`. `SecurityContextHolder.obtainContext()` outside a bound zone returns a read-only empty context, so a missing binding cannot silently accept a write.

The service below makes the last rule explicit in application code: only an explicit grant proceeds, so an abstention or a denial is treated the same way.

```dart title="lib/security/policy_enforcement_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class PolicyEnforcementService {
  final AuthorizationManager<Object?> _policy;

  const PolicyEnforcementService(this._policy);

  void enforce(Authentication authentication) {
    final decision = _policy.check(() => authentication, null);
    // Abstention is not a grant: only an explicit true proceeds.
    if (!decision.isGranted()) {
      throw AccessDeniedException('Denied by default.');
    }
  }
}
```

## Defense in depth

**Defense in depth** is the practice of assuming that any single control can fail, and arranging independent controls so that one failure does not become a breach.

It is not a license for a broken inner layer. Two copies of the same buggy check are one control. Depth comes from controls that fail differently: a parser that rejects malformed input, a query that is parameterized, a database role that cannot drop tables, and an alert that notices the attempt.

| Threat | Independent controls |
| --- | --- |
| Stolen session cookie | TLS, `HttpOnly`, `SameSite`, rotation on login, short lifetime, step-up for sensitive actions, revocation |
| Object-level authorization bypass | Route check, object check, scoped query, row-level security, audit |
| SQL injection | Input validation, parameterized queries, least-privilege database user, error handling that does not echo SQL |
| Cross-site scripting | Context-aware output encoding, HTML sanitization, Content Security Policy, `HttpOnly` cookies |
| Credential stuffing | Breached-password checks, MFA, rate limits, anomaly detection, uniform error messages |
| Token forgery | Signature verification, algorithm allowlist, issuer and audience checks, key rotation |

The related principles are worth naming:

- **Least privilege**: every principal, service and database user gets the minimum it needs.
- **Complete mediation**: every access is checked, every time. No decision is cached across a change in identity or object.
- **Secure defaults**: the default is deny, the default cookie is `HttpOnly`, the default redirect target is relative.
- **Minimize attack surface**: fewer endpoints, fewer parsers, fewer open ports.
- **Assume breach**: design so that one compromised component does not yield everything.
- **Separation of duties**: the component that approves an action is not the one that performs it.
- **Log and monitor**: prevention fails eventually; detection is how you find out.

Jetleaf ships independent controls for the same threats: `DelegatingPasswordEncoder` with Argon2id as the default for password storage, `CsrfFilter` for cross-site writes, `SecurityHeadersFilter` for CSP and HSTS, `RateLimitingFilter` for abuse, and `JwtValidator` with an algorithm allowlist for token forgery. Each is configured separately, so a failure in one leaves the others in place.

The chain below layers several of them on one route space: security headers, a token-bucket rate limit, an explicit session policy, and authentication for everything under `/app/**`. CSRF stays enabled because this is a browser-facing chain.

```dart title="lib/security/hardened_web_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_web_security/annotation.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
@EnableWebSecurity()
class HardenedWebConfig {
  @Pod()
  SecurityFilterChain hardenedChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/app/**'))
        ..headers(const SecurityHeadersConfig(
          strictTransportSecurity: 'max-age=31536000; includeSubDomains',
          contentSecurityPolicy: "default-src 'self'",
        ))
        ..rateLimit(const RateLimitConfig(
          capacity: 120,
          refillTokens: 120,
          refillPeriod: Duration(minutes: 1),
          trustedProxies: {'127.0.0.1'},
        ))
        ..sessionManagement((session) =>
            session.sessionCreationPolicy(SessionCreationPolicy.ifRequired))
        ..authorizeHttpRequests((auth) {
          auth.requestMatchers(['/app/login']).permitAll();
          auth.anyRequest().authenticated();
        }))
      .build();
}
```

## Putting it together: one request, every check

Take a concrete request: bob, signed in, asks for report 42, which belongs to alice. The exchange below shows the three interesting outcomes. Each block is one request and its response.

Anonymous: no credential, so the answer is a challenge.

```text
GET /api/reports/42 HTTP/1.1
Host: api.example.com
Accept: application/json

HTTP/1.1 401 Unauthorized
WWW-Authenticate: Bearer realm="reports", error="invalid_token"
Content-Type: application/json

{"error":"unauthenticated","message":"A bearer token is required."}
```

Authenticated but not permitted: the token is valid, bob lacks `report:read`.

```text
GET /api/reports/42 HTTP/1.1
Host: api.example.com
Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJib2IifQ.c2ln
Accept: application/json

HTTP/1.1 403 Forbidden
Content-Type: application/json

{"error":"forbidden","message":"The token is valid but lacks report:read."}
```

Authenticated and permitted on the route, but not on the object: bob has `report:read`, the report belongs to alice.

```text
GET /api/reports/42 HTTP/1.1
Host: api.example.com
Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJib2IifQ.c2ln
Accept: application/json

HTTP/1.1 403 Forbidden
Content-Type: application/json

{"error":"forbidden","message":"You may read reports, but not this one."}
```

Permitted: alice reads her own report.

```text
GET /api/reports/42 HTTP/1.1
Host: api.example.com
Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJhbGljZSJ9.c2ln
Accept: application/json

HTTP/1.1 200 OK
Content-Type: application/json
Cache-Control: private, no-store

{"id":42,"ownerId":"alice","totalCents":1200}
```

The token strings are illustrative and not valid JWTs. Note the `Cache-Control` on the success response: a private object should not sit in a shared cache. See [Browser security](./browser-security.md) for caching and cookie behavior.

The decision points in order:

1. **Transport**: the TLS handshake validated the server certificate; the client refused plaintext.
2. **Edge**: the host matched, the body was small, the rate limit for the source was not exceeded.
3. **Application**: the bearer token was parsed, its signature verified with the expected algorithm and key, and its issuer, audience and expiry checked. Bob became a principal with `report:read`.
4. **Route authorization**: the reports route requires `report:read`; bob has it.
5. **Domain**: report 42 was loaded, and the policy compared its owner with bob. Bob is neither owner nor auditor, so the decision was deny.
6. **Data**: had the decision been allow, the query would have carried the tenant and ownership scope, so a mistake in step 5 would still return no row.
7. **Audit**: the subject, resource, action, decision, reason and correlation id were recorded.

The service below models only the decision, not the HTTP or data layers. `Report` and `ReportDecision` are page-local value types, not Jetleaf API. The policy itself is the real `AuthorizationManager`, and the principal is the real `Authentication`.

```dart title="lib/security/report_decision_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';

/// Page-local value type, not part of Jetleaf.
final class Report {
  const Report(this.id, this.ownerId);

  final int id;
  final String ownerId;
}

/// Page-local outcome, not part of Jetleaf.
enum ReportDecision { allow, challenge, deny }

@Service()
class ReportDecisionService {
  final AuthorizationManager<Object?> _readReport;

  const ReportDecisionService(this._readReport);

  ReportDecision decide(Authentication? principal, Report report) {
    final authentication = principal;
    if (authentication == null || !authentication.isAuthenticated()) {
      return ReportDecision.challenge;
    }

    if (!_readReport.check(() => authentication, null).isGranted()) {
      return ReportDecision.deny;
    }

    final isOwner = authentication.obtainName() == report.ownerId;
    final isAdmin = authentication.obtainAuthorities().any(
      (authority) => authority.obtainAuthority() == 'ROLE_ADMIN',
    );
    if (!isOwner && !isAdmin) {
      return ReportDecision.deny;
    }

    return ReportDecision.allow;
  }
}

int statusFor(ReportDecision decision) => switch (decision) {
  ReportDecision.allow => 200,
  ReportDecision.challenge => 401,
  ReportDecision.deny => 403,
};
```

| Caller | Decision | Status |
| --- | --- | --- |
| anonymous | challenge | 401 |
| bob (owns no report, has `report:read`) | deny | 403 |
| alice (owns report 42) | allow | 200 |
| carol (`ROLE_ADMIN`) | allow | 200 |

The sketch shows the shape of the reasoning, not the whole of it. A real implementation also checks the tenant, records the decision, distinguishes 403 from 404 deliberately, and applies the scope in the query rather than trusting the boolean.

For the threats this model is meant to stop, read [Threat modeling for web applications](./threat-model.md). For the pieces it references, see [Credentials and factors](./credentials-and-factors.md), [Sessions, cookies and tokens](./sessions-cookies-and-tokens.md), [Access control models](./access-control-models.md) and [Transport security](./transport-security.md).
