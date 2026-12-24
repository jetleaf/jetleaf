---
title: Exception translation, entry points and access denied
description: How security exceptions become 401 and 403 responses, and how to customize both.
---

# Exception translation, entry points and access denied

A security failure is thrown as a typed exception, and something later has to
turn it into an HTTP response. This page follows that path through
`ExceptionTranslationFilter` and `SecurityExceptionResolver`, and shows how to
replace the `AuthenticationEntryPoint` and `AccessDeniedHandler` that write the
`401` and `403`. It is for you when the default challenge or denial body does
not match what your client expects.

## The flow

Inside a security chain the filters run in a fixed order. Three stages decide
the response to a failure:

1. `CsrfFilter` runs at `-70` (`SecurityFilterOrders.CSRF`). It validates
   state-changing requests before any credentials are examined, and renders a
   denial itself.
2. `ExceptionTranslationFilter` runs at `-55`
   (`SecurityFilterOrders.EXCEPTION_TRANSLATION`). It wraps everything after it
   and converts the security exceptions raised downstream.
3. The authentication filters follow: Basic at `-54`, the generic
   authentication filter at `-50`, remember-me at `-46` and anonymous
   authentication at `-40`. `AuthorizationFilter` runs last at `0`. A failure
   thrown by any of them reaches the translation filter, unless that filter
   renders the response itself.

```mermaid
flowchart TD
  A[Request] --> B[CsrfFilter -70]
  B -- invalid token --> H[AccessDeniedHandler: 403]
  B -- valid --> D[ExceptionTranslationFilter -55]
  D --> E[Authentication filters]
  E -- AuthenticationException --> G[AuthenticationEntryPoint: 401]
  E --> F[AuthorizationFilter 0]
  F -- untrusted principal --> G
  F -- authenticated, denied --> H
  F -- granted --> I[Controller]
  I -- SecurityException --> J[SecurityExceptionResolver]
```

Figure: where a security failure is turned into a response.

A chain that never calls `exceptionHandling` still gets translation. The
builder always contributes the filter, and the shared defaults supply the
writers:

```dart title="lib/security/api_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
@EnableWebSecurity()
class ApiConfig {
  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..csrf((csrf) => csrf.disable())
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

With no `exceptionHandling` call, an application-defined chain falls back to
the translation filter's own defaults, `BearerAuthenticationEntryPoint` and
`JsonAccessDeniedHandler`. The auto-configuration's default chain is different:
it installs a `DelegatingAuthenticationEntryPoint` as a shared object, so HTML
clients are redirected, Basic clients are challenged with Basic, and everything
else receives a Bearer challenge. The next sections show what each writer does
and how to replace it.

## ExceptionTranslationFilter

`ExceptionTranslationFilter` catches two exception families from the rest of
the chain and hands them to a writer. It holds an `authenticationEntryPoint`, an
`accessDeniedHandler` and a `trustResolver`, with defaults
`BearerAuthenticationEntryPoint()`, `JsonAccessDeniedHandler()` and
`AuthenticationTrustResolverImpl()`.

Its `doFilter` runs the chain inside a `try` and then:

- On `AuthenticationException`, it calls `authenticationEntryPoint.commence`.
- On `AccessDeniedException`, it reads the current authentication and treats
  the caller as unauthenticated when it is absent, not authenticated, anonymous
  or remember-me. An unauthenticated caller is challenged through the entry
  point with an `InsufficientAuthenticationException`; a trusted caller is given
  to `accessDeniedHandler`.
- If the response is already committed, it rethrows instead of writing.
- Any other exception is not caught.

`AuthenticationException` is caught first, so when both could apply, the
authentication challenge wins.

The trust decisions come from `AuthenticationTrustResolver`. A chain reads it
from its shared objects, so pass a custom resolver when you construct
`HttpSecurity`:

```dart title="lib/security/trust_resolver_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class TrustResolverConfig {
  @Pod()
  AuthenticationTrustResolver trustResolver() =>
      const AuthenticationTrustResolverImpl(
        rememberMeTokenTypes: [RememberMeAuthenticationToken],
      );

  @Pod()
  SecurityFilterChain apiChain(AuthenticationTrustResolver trustResolver) =>
      (HttpSecurity(
        sharedObjects: SharedObjects()..put(trustResolver),
      )
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

Exact type matching cannot see subclasses, so use `rememberMeTokenMatchers` for
a token hierarchy, or implement the `RememberMeAuthentication` marker on your
token. A token the resolver reports as remember-me is challenged with `401` on
an access denial; a token it reports as fully authenticated gets `403`.

You normally configure the two writers through the chain rather than
constructing the filter:

```dart title="lib/security/translation_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
@EnableWebSecurity()
class TranslationConfig {
  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..csrf((csrf) => csrf.disable())
        ..exceptionHandling((exceptions) {
          exceptions.authenticationEntryPoint(
            const BearerAuthenticationEntryPoint(realm: 'api'),
          );
          exceptions.accessDeniedHandler(const JsonAccessDeniedHandler());
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

`ExceptionHandlingConfigurer` sets only the values you pass: a `null` entry
point or handler keeps the current one. Values from repeated calls accumulate,
so each call replaces only what it sets.

## AuthenticationEntryPoint

An `AuthenticationEntryPoint` starts an authentication scheme when a request
with no usable identity reaches a protected resource. Its single method,
`commence(request, response, exception)`, must write a complete response,
including the status and any challenge header the scheme needs. It must not
authenticate the request itself.

| Implementation | Response |
| --- | --- |
| `BearerAuthenticationEntryPoint` | `401`, `WWW-Authenticate: Bearer realm="<realm>"` |
| `BasicAuthenticationEntryPoint` | `401`, `WWW-Authenticate: Basic realm="<realm>", charset="UTF-8"` |
| `LoginUrlAuthenticationEntryPoint` | Redirect to the login page |
| `DelegatingAuthenticationEntryPoint` | One of the above, chosen per request |

### Bearer

`BearerAuthenticationEntryPoint` is the default of the translation filter and
the default of the delegating entry point. It sets `401`, writes the Bearer
challenge with its `realm` (default `Jetleaf`), sets the content type to JSON,
and writes `{"error":"unauthorized","message":<exception message>}`.

### Basic

`BasicAuthenticationEntryPoint` mirrors it for the Basic scheme: `401`,
`Basic realm="<realm>", charset="UTF-8"`, and the same JSON error body. The
charset is declared so the client knows how the credentials are encoded. The
Basic filter uses this entry point by default, and [HTTP Basic
authentication](./http-basic.md) covers the rest of that flow.

### Login URL

`LoginUrlAuthenticationEntryPoint` never answers `401`. It saves the current
request through its `requestCache`, encodes `loginFormUrl` with
`encodeRedirectUrl`, and sends a redirect. The default cache is
`NullRequestCache`, which stores nothing; pass `HttpSessionRequestCache` to send
the user back after login. [Form login](./form-login.md) shows the success
handler that replays the saved request, and [Request cache](./request-cache.md)
covers the storage itself.

### Delegating resolver

`DelegatingAuthenticationEntryPoint` implements both
`AuthenticationEntryPoint` and `AuthenticationEntryPointResolver`. It holds an
ordered map of `EntryPointMatcher` predicates to entry points, evaluates them in
insertion order, and uses the first match; when none matches it uses
`defaultEntryPoint`. `resolve(request)` performs the selection without writing,
and `commence` delegates to the resolved entry point exactly once.

```dart title="lib/security/entry_point_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

bool wantsHtml(ServerHttpRequest request) =>
    request.getHeaders().getFirst('Accept')?.contains('text/html') ?? false;

bool usesBasic(ServerHttpRequest request) =>
    request
        .getHeaders()
        .getFirst('Authorization')
        ?.toLowerCase()
        .startsWith('basic ') ??
    false;

@Configuration()
@EnableWebSecurity()
class EntryPointConfig {
  @Pod()
  AuthenticationEntryPoint entryPoint() =>
      DelegatingAuthenticationEntryPoint(
        defaultEntryPoint: const BearerAuthenticationEntryPoint(realm: 'api'),
        entryPoints: {
          wantsHtml: LoginUrlAuthenticationEntryPoint(
            '/login',
            requestCache: const HttpSessionRequestCache(),
          ),
          usesBasic: const BasicAuthenticationEntryPoint(realm: 'Ops'),
        },
      );

  @Pod()
  SecurityFilterChain browserChain(AuthenticationEntryPoint entryPoint) =>
      (HttpSecurity()
            ..exceptionHandling((exceptions) {
              exceptions.authenticationEntryPoint(entryPoint);
            })
            ..authorizeHttpRequests(
              (auth) => auth.anyRequest().authenticated(),
            ))
          .build();
}
```

This is the shape of the framework default: HTML clients are redirected to
`/login`, Basic clients receive a Basic challenge, and everything else receives
a Bearer challenge.

## AccessDeniedHandler

An `AccessDeniedHandler` is the last step of the authorization failure path. Its
`handle(request, response, exception)` runs for a caller that has an identity
but fails an authorization check, and it must write a complete response. It
should not leak stack traces or stored credentials.

### JSON handler

`JsonAccessDeniedHandler` is the default. It always sets `403`, sets the content
type to JSON, and writes:

```json title="403-response.json"
{
  "error": "forbidden",
  "message": "Access is denied"
}
```

The `message` is the one on the `AccessDeniedException`. The class is stateless
and const-constructible, so you can share one instance across chains.

To change the body, implement the interface. A pod of the interface type is
used by the auto-configuration's default chain and by
`SecurityExceptionResolver`; pass it to a chain you build yourself with
`exceptions.accessDeniedHandler(handler)`.

```dart title="lib/security/plain_text_denied_handler.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Component()
class PlainTextAccessDeniedHandler implements AccessDeniedHandler {
  const PlainTextAccessDeniedHandler();

  @override
  Future<void> handle(
    ServerHttpRequest request,
    ServerHttpResponse response,
    AccessDeniedException exception,
  ) async {
    response.setStatus(HttpStatus.FORBIDDEN);
    response.getHeaders().setContentType(MediaType.TEXT_PLAIN);
    final output = response.getBody();
    await output.writeString('Forbidden');
    await output.close();
  }
}
```

You can also pass it to one chain with
`exceptions.accessDeniedHandler(handler)` instead of publishing it.

## SecurityExceptionResolver

`ExceptionTranslationFilter` only sees failures raised inside the filter chain.
A method-security check runs inside the controller invocation, after the chain
has handed over, so its exception cannot reach the filter. `SecurityExceptionResolver`
closes that gap: it is an `ExceptionResolver` that maps a `SecurityException`
raised during handler invocation to the same two writers, so an authorization
denial stays a `403` instead of becoming a generic `500`.

It declares `PriorityOrdered` with `HIGHEST_PRECEDENCE - 1`, supports
`application/json`, and claims only `SecurityException`:

- `AuthenticationException` goes to its `entryPoint`.
- `AccessDeniedException` goes to its `accessDeniedHandler`.
- Any other `SecurityException` returns `false`, leaving the exception to the
  next resolver.

A method-security denial originates here:

```dart title="lib/audit_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Service()
class AuditService {
  @PreAuthorize("hasRole('AUDITOR')")
  Future<String> audit(String reportId) async => 'audit $reportId';
}
```

The auto-configuration publishes a `SecurityExceptionResolver` wired to the
shared entry point and denial handler. To supply your own, declare the pod:

```dart title="lib/security/exception_resolver_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class ExceptionResolverConfig {
  @Pod()
  SecurityExceptionResolver securityExceptionResolver(
    AuthenticationEntryPoint entryPoint,
    AccessDeniedHandler deniedHandler,
  ) =>
      SecurityExceptionResolver(
        entryPoint: entryPoint,
        accessDeniedHandler: deniedHandler,
      );
}
```

The default pod is guarded by `@ConditionalOnMissingPod`, so your definition
takes its place.

## 401 vs 403 vs 500

The status follows the exception type and the caller's identity, not the
endpoint.

| Failure | Exception | Rendered by | Status |
| --- | --- | --- | --- |
| Credentials rejected or account blocked | `AuthenticationException` | Entry point | `401` |
| Denied caller who is absent, anonymous or unauthenticated | `InsufficientAuthenticationException` | Entry point | `401` |
| Denied remember-me caller | `AccessDeniedException`, converted to `InsufficientAuthenticationException` | Entry point | `401` |
| Authenticated caller lacks the authority | `AccessDeniedException` | Access-denied handler | `403` |
| Missing or invalid CSRF token | `InvalidCsrfTokenException` | `CsrfFilter` calls its handler directly | `403` |
| Base `SecurityException` or any other error | Not an authentication or access-denied exception | Nothing in security; the web layer | `500` |

One service can produce all three:

```dart title="lib/report_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Service()
class ReportService {
  @PreAuthorize("hasRole('AUDITOR')")
  String audit(String reportId) => 'audit $reportId';

  String export(String reportId) {
    if (reportId.isEmpty) {
      throw SecurityException('report id is required');
    }
    return 'export $reportId';
  }
}
```

- An anonymous or remember-me caller on `audit` gets `401`: the authorization
  filter throws, and the translation filter challenges because the principal is
  not trusted.
- An authenticated caller without `AUDITOR` gets `403` from the access-denied
  handler.
- `export` with an empty id throws the base `SecurityException`. Neither
  translator claims it, so the web layer answers `500`.

A parser error is also a `500`, not a security response. A malformed security
expression throws `ParserException`, which extends `RuntimeException`, not
`SecurityException`, so the resolver declines it. A converter that throws
`FormatException` behaves the same way: the exception is not a security
exception and no translator catches it. Catch and convert parser errors at the
boundary where you know what they mean for the caller.

CSRF is the exception to the identity rule: `CsrfFilter` runs before
authentication and renders its own `403` through its `accessDeniedHandler`,
even for an anonymous request. [CSRF protection](./csrf.md) covers that filter.

## Committed responses

A response is committed once its status and headers have been sent or its body
has started. After that, a status line and headers cannot be replaced, so
appending a challenge or an error body would corrupt the response.

`ExceptionTranslationFilter` checks `response.isCommitted()` in both catch
branches and rethrows the exception instead of writing. The caller then sees the
original failure, and the partially written response is left as it is.

`SecurityExceptionResolver` does not perform that check itself. The entry point
or handler it calls is responsible for the response, so a writer used in both
paths should guard the write:

```dart title="lib/security/guarded_entry_point.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Component()
class GuardedEntryPoint implements AuthenticationEntryPoint {
  const GuardedEntryPoint();

  @override
  Future<void> commence(
    ServerHttpRequest request,
    ServerHttpResponse response,
    AuthenticationException exception,
  ) async {
    if (response.isCommitted()) return;
    await const BearerAuthenticationEntryPoint().commence(
      request,
      response,
      exception,
    );
  }
}
```

Test doubles of `ServerHttpResponse` may not implement `isCommitted`; the
translation filter treats a `NoSuchMethodError` from that call as "not
committed".

## Configuring per chain

Each `HttpSecurity` builds one chain, and `exceptionHandling` changes only that
chain's translation filter. Resolution inside a chain checks shared objects
first (an `AuthenticationEntryPoint`, or an `AuthenticationEntryPointResolver`
adapted into one), then the DSL value, then the framework default
(`BearerAuthenticationEntryPoint` and `JsonAccessDeniedHandler`). The
auto-configuration's default chain passes the delegating entry point as a
shared object; a chain you build with a plain `HttpSecurity()` does not, so its
DSL values apply directly. This lets a browser chain redirect to a login page
while an API chain returns a Bearer challenge.

```dart title="lib/security/multi_chain_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
@EnableWebSecurity()
class MultiChainConfig {
  @Pod()
  SecurityFilterChain browserChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/app/**'))
        ..exceptionHandling((exceptions) {
          exceptions.authenticationEntryPoint(
            LoginUrlAuthenticationEntryPoint('/login'),
          );
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();

  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..csrf((csrf) => csrf.disable())
        ..exceptionHandling((exceptions) {
          exceptions.authenticationEntryPoint(
            const BearerAuthenticationEntryPoint(realm: 'api'),
          );
          exceptions.accessDeniedHandler(const JsonAccessDeniedHandler());
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

The chains are selected by their matchers, so the order of the two `@Pod`
methods does not decide which one handles a request. Wire the configuration into
an application:

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/security/multi_chain_config.dart';

@JetleafApplicationStarter()
class ReportsApplication {}

Future<void> main(List<String> args) async {
  await JetleafApplication.run(ReportsApplication(), args);
}
```

The exception types are catalogued in [Security
exceptions](../jetleaf-security/exceptions.md), the order of every filter is in
[Filter ordering](./filter-ordering.md), and the chain that hosts them is in
[The security filter chain](./filter-chain.md). For the authorization rules
that raise the denials, see [URL authorization rules](./authorization-rules.md)
and [Authorization](../authorization.md).
