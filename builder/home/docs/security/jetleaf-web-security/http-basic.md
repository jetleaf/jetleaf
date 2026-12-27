---
title: HTTP Basic authentication
description: The Basic header, the challenge, realm configuration and why it is only safe over TLS.
---

# HTTP Basic authentication

HTTP Basic authenticates a request with a `username:password` pair carried in
the `Authorization` header. This page covers how `jetleaf_web_security`
implements it: the header and the challenge, `BasicAuthenticationFilter`,
`BasicAuthenticationEntryPoint`, realm configuration, how it coexists with the
generic authentication filter, and when it is appropriate. Read
[Authentication](../authentication.md) for the identity contracts behind it.

## The header and the challenge

A Basic request has the form `Authorization: Basic <credentials>`, where
`<credentials>` is the base64 encoding of `username:password`. Base64 is an
encoding, not encryption: anyone who can read the header can read the password.

```http title="basic-exchange.http"
GET /admin/reports HTTP/1.1
Host: api.example.com
Authorization: Basic YWxpY2U6c2VjcmV0
```

`YWxpY2U6c2VjcmV0` decodes to `alice:secret`.

When a request carries no usable credentials, the server answers with
`401 Unauthorized` and a `WWW-Authenticate` challenge naming the scheme and the
realm. The client uses the challenge to decide which credentials to prompt for
or retry.

```http title="basic-challenge.http"
HTTP/1.1 401 Unauthorized
WWW-Authenticate: Basic realm="Admin", charset="UTF-8"
Content-Type: application/json

{"error":"unauthorized","message":"..."}
```

The scheme name is compared case-insensitively, as RFC 7235 requires:
`Basic`, `basic` and `bAsIc` all match. `BasicAuthenticationFilter` lowercases
the scheme before comparing it (`basic_authentication_filter.dart:83`), and the
generic converter does the same (`authentication_filter.dart:34`).

## BasicAuthenticationFilter

`BasicAuthenticationFilter` is the dedicated filter for the Basic scheme. It
extends `SecurityFilter` and declares
`order => AuthenticationFilterOrders.BASIC`, which is
`SecurityFilterOrders.BASIC`, or `AUTHENTICATION - 4` (`-54`). It therefore runs
after the security context is bound (`SECURITY_CONTEXT_HOLDER`, `-60`) and
before the generic authentication filter (`AUTHENTICATION`, `-50`).

Its constructor takes:

| Parameter | Purpose | Default |
| --- | --- | --- |
| `authenticationManager` | Verifies the decoded credentials | Required |
| `authenticationEntryPoint` | Writes the challenge on failure | `BasicAuthenticationEntryPoint()` |
| `sessionAuthenticationStrategy` | Session policy after success | `NullAuthenticatedSessionStrategy()` |
| `rememberMeServices` | Notified of login success and failure | `null` |
| `credentialsCharset` | Decodes the base64 payload | `utf8` |

On each request it reads the first `Authorization` header and:

1. Continues the chain when the header is absent, uses another scheme, or the
   context already holds an authenticated principal. An existing authentication
   is never replaced.
2. Challenges when the header is `Basic` but the token is empty.
3. Decodes the token, splits it at the first colon, and builds an
   unauthenticated `UsernamePasswordAuthenticationToken`. An empty username or a
   missing colon is rejected.
4. Calls `authenticationManager.authenticate`, stores the result in
   `SecurityContextHolder`, runs the session strategy, notifies remember-me,
   and continues the chain.
5. On `AuthenticationException` or a decoding `FormatException`, clears the
   context and calls the entry point instead of throwing.

You can construct it directly and publish it as a pod:

```dart title="lib/security/basic_filter_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class BasicFilterConfig {
  @Pod()
  BasicAuthenticationFilter basicAuthenticationFilter(
    AuthenticationManager manager,
  ) =>
      BasicAuthenticationFilter(
        authenticationManager: manager,
        authenticationEntryPoint:
            const BasicAuthenticationEntryPoint(realm: 'Admin'),
      );
}
```

A filter published this way is not part of a chain until you add it with
`addFilter`, `addFilterBefore` or `addFilterAfter`. The `httpBasic()` DSL
contributes the same filter for you.

## BasicAuthenticationEntryPoint

`BasicAuthenticationEntryPoint` is an `AuthenticationEntryPoint`: it turns an
authentication failure into a complete response. It is const-constructible and
holds one field, `realm`, which defaults to `Jetleaf`.

`commence` always:

- sets the status to `401 Unauthorized`;
- writes `WWW-Authenticate: Basic realm="<realm>", charset="UTF-8"`;
- sets the content type to JSON;
- writes `{"error":"unauthorized","message":<exception message>}` and closes
  the body.

Realm and charset are both quoted so the client knows which protection space it
is answering and how the credentials are encoded.

Register an entry point as a pod when several chains share it, and pass it to
the Basic configurer:

```dart title="lib/security/basic_entry_point_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
@EnableWebSecurity()
class BasicEntryPointConfig {
  @Pod()
  BasicAuthenticationEntryPoint basicEntryPoint() =>
      const BasicAuthenticationEntryPoint(realm: 'Admin');

  @Pod()
  SecurityFilterChain adminChain(
    AuthenticationManager manager,
    BasicAuthenticationEntryPoint entryPoint,
  ) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/admin/**'))
            ..authenticationManager(manager)
            ..httpBasic((basic) => basic.authenticationEntryPoint(entryPoint))
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();
}
```

## Realm

A realm names a protection space. Clients cache credentials per realm, so two
areas of an application that should not share a password belong in different
realms. The value is only a label; it grants no access.

`HttpBasicConfigurer` defaults the realm to `Jetleaf`. `realm(String)` changes
it for the built-in entry point, and the setting is ignored when you supply your
own `AuthenticationEntryPoint`. The configurer also offers `disable()` and
`authenticationEntryPoint(...)`.

```dart title="lib/security/realm_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
@EnableWebSecurity()
class RealmConfig {
  @Pod()
  SecurityFilterChain browserChain(AuthenticationManager manager) =>
      (HttpSecurity()
            ..authenticationManager(manager)
            ..httpBasic((basic) => basic.realm('Customer portal'))
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();
}
```

Without a resolvable `AuthenticationManager` the configurer adds no filter, so
the configuration is inert rather than a startup failure.

## Interaction with the generic authentication filter

`AuthenticationFilter` authenticates tokens produced by a list of
`AuthenticationConverter`s. Its default list is a bearer converter followed by
a Basic converter, which would decode the same header the dedicated Basic filter
already handles.

The chain builder resolves this by dropping the Basic converter whenever the
Basic filter owns the scheme: it checks whether a `BasicAuthenticationFilter`
contributor is registered and, if so, builds the generic filter with only
`BearerTokenAuthenticationConverter` (`security_filter_chain_builder.dart:673-689`).
The dedicated filter runs first, at `-54`, so it claims Basic credentials before
the generic filter at `-50` ever sees them. This deduplication is keyed on the
contributed filter; a filter added with `addFilter` does not register a
contributor, so prefer `httpBasic()` when you want it.

When you pass an explicit converter list through
`authenticationManager(manager, converters: ...)`, that list replaces the
default entirely:

```dart title="lib/security/basic_and_bearer_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
@EnableWebSecurity()
class BasicAndBearerConfig {
  @Pod()
  SecurityFilterChain apiChain(AuthenticationManager manager) =>
      (HttpSecurity()
            ..authenticationManager(
              manager,
              converters: [const BearerTokenAuthenticationConverter()],
            )
            ..httpBasic((basic) => basic.realm('Admin'))
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();
}
```

:::note
Both filters skip a request whose context is already authenticated, so an
earlier mechanism is never downgraded by a later one.
:::

## Why only over TLS

Basic sends the password on every request. Nothing is signed, time-limited or
bound to a single exchange: the same header is replayed until the client stops
sending it. Base64 is trivially reversible, and proxies, load balancers, access
logs and crash dumps can record the header verbatim.

:::warning
Send Basic credentials only over HTTPS. On plain HTTP the password is readable
by anyone on the network path and can be replayed. See
[Transport security](../concepts/transport-security.md) for the TLS setup.
:::

TLS protects the header in transit; it does not make the credential short-lived.
Rotate passwords, scope the account, and prefer a token scheme when you need
expiry or per-request authorization.

## When to use it

Basic fits small, well-controlled surfaces:

- Machine clients and scripts that already support the scheme, such as `curl`
  or a CI job calling an internal endpoint.
- Ops and admin endpoints guarded by TLS, a strong scoped credential and a
  network allowlist.
- Service-to-service calls inside a trusted network where a shared credential
  is acceptable and rotatable.

It does not fit browser user login: a login form, a session and CSRF protection
serve that case better ([Form login](./form-login.md)). It also does not fit
long-lived user passwords, or APIs that need per-request scopes and expiry; use
a bearer token there ([JWT](../jwt.md)).

A complete tooling application combines a Basic-protected chain with the
application entry point:

```dart title="lib/security/ops_basic_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
@EnableWebSecurity()
class OpsBasicConfig {
  @Pod()
  SecurityFilterChain opsChain(AuthenticationManager manager) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/ops/**'))
            ..authenticationManager(manager)
            ..sessionManagement((session) => session
                .sessionCreationPolicy(SessionCreationPolicy.stateless))
            ..csrf((csrf) => csrf.disable())
            ..httpBasic((basic) => basic.realm('Ops'))
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/security/ops_basic_config.dart';

@JetleafApplicationStarter()
class OpsApplication {}

Future<void> main(List<String> args) async {
  await JetleafApplication.run(OpsApplication(), args);
}
```

## Failure table

| Outcome | Cause | Decided by |
| --- | --- | --- |
| Request continues unchanged | No `Authorization` header, another scheme, or an already authenticated context | `BasicAuthenticationFilter.doFilter` (`basic_authentication_filter.dart:76-92`) |
| `401` with Basic challenge | Header is `Basic` but the token is empty | Entry point, called at `basic_authentication_filter.dart:95-101` |
| `401` with Basic challenge | Token is not valid base64 or not valid UTF-8 | `FormatException` branch, `basic_authentication_filter.dart:124-131` |
| `401` with Basic challenge | Decoded value has no colon or an empty username | `AuthenticationException`, `basic_authentication_filter.dart:106-109` |
| `401` with Basic challenge | `AuthenticationManager` rejects the credentials | `AuthenticationException` branch, `basic_authentication_filter.dart:120-123` |
| Exception reaches the error handler | Manager throws something other than `AuthenticationException` | Not caught by the filter |

A `403 Forbidden` is different: the request authenticated but lacked the
authority a rule requires, and that is decided later by authorization
([Authorization rules](./authorization-rules.md)).
