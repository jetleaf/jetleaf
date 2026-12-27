---
title: Security exceptions
description: "The SecurityException hierarchy, which failure maps to which response, and how to catch each one."
---

# Security exceptions

Jetleaf reports a security failure by throwing a typed exception, not by
returning a status code. The web layer decides later whether that failure
becomes a `401`, a `403` or an unhandled error. This page is for you when you
write a filter, an entry point, a denial handler, or application code that has
to react to a failed check without losing the reason.

The line between authentication and authorization is described in
[Security fundamentals](../concepts/security-fundamentals.md); this page
follows the concrete types and where each one is handled.

## The hierarchy

Every security failure extends `SecurityException`, which extends
`RuntimeException`. Each type carries a `message` and an optional `cause`; the
cause is where the underlying parser, driver or token error is preserved.

```text
SecurityException (RuntimeException)
├─ AuthenticationException
│  ├─ BadCredentialsException
│  ├─ UsernameNotFoundException
│  ├─ AccountStatusException
│  │  ├─ DisabledException
│  │  ├─ LockedException
│  │  ├─ AccountExpiredException
│  │  └─ CredentialsExpiredException
│  └─ InsufficientAuthenticationException
└─ AccessDeniedException
   └─ InvalidCsrfTokenException
```

Subpackages add their own leaves under the same roots. `JwtValidationException`
extends `AuthenticationException`, as do `OAuth2AuthorizationException`,
`LdapException`, `CasAuthenticationException`, `X509CertificateException` and
`Saml2AuthenticationException`. Catch the root when you care about the category,
and the leaf when you can act differently.

Because the root is a `RuntimeException`, one `on SecurityException` clause
covers everything below it:

```dart title="lib/security_failure_report.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class SecurityFailureReport {
  const SecurityFailureReport();

  String describe(SecurityException failure) {
    final Object? cause = failure.cause;
    final String detail = cause == null ? '' : ' (cause: $cause)';

    if (failure is InvalidCsrfTokenException) {
      return 'csrf rejected$detail';
    }
    if (failure is AccessDeniedException) {
      return 'authorization denied$detail';
    }
    if (failure is AccountStatusException) {
      return 'account unavailable$detail';
    }
    if (failure is AuthenticationException) {
      return 'authentication failed$detail';
    }
    return 'security failure$detail';
  }
}
```

The order matters: `InvalidCsrfTokenException` is an `AccessDeniedException`,
and the account-status types are `AuthenticationException`s, so the most
specific check comes first.

## AuthenticationException

`AuthenticationException` means no usable identity was established. It is the
type an `AuthenticationEntryPoint` renders, normally as `401`. The credentials
model behind it is covered in
[Credentials and factors](../concepts/credentials-and-factors.md).

### Bad credentials

`BadCredentialsException` is the default rejection for a wrong password, an
invalid token, or a remember-me cookie that no longer verifies. Its default
message is the deliberately generic `Bad credentials`, so error text cannot be
used to enumerate valid principals.

The JWT decoder also uses it at the parsing boundary: a malformed token is a
`BadCredentialsException`, and a decode failure wraps the parser error as the
cause.

### Username not found

`UsernameNotFoundException` means the user store has no entry for the supplied
username. It requires a message.

Most applications never see it. `DaoAuthenticationProvider` has
`hideUserNotFoundExceptions` set to `true` by default, and translates an
unknown user into `BadCredentialsException` after a dummy password hash, so the
response time does not reveal whether the account exists. Set it to `false`
only when an internal caller needs the distinction.

### Account status

`AccountStatusException` groups failures that describe the account rather than
the credential:

| Type | Meaning |
| --- | --- |
| `DisabledException` | The account is disabled. |
| `LockedException` | The account is locked. |
| `AccountExpiredException` | The account itself has expired. |
| `CredentialsExpiredException` | The password or credential has expired. |

`ProviderManager` rethrows an `AccountStatusException` immediately instead of
trying the next provider, because another user store would reach the same
verdict. The default pre-authentication check tests locked, then disabled, then
expired account; the post-authentication check tests expired credentials only
after the password matched.

### Insufficient authentication

`InsufficientAuthenticationException` means the caller reached a protected
operation with no identity, or with one that is too weak, such as an anonymous
token. `AuthorizationFilter` throws it when a missing or anonymous caller is
denied, and `ExceptionTranslationFilter` also produces it when an access denial
concerns an unauthenticated, anonymous or remember-me principal. Its default
message is `Full authentication is required to access this resource`.

A sign-in service usually handles the credential and account families
together:

```dart title="lib/sign_in_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Service()
class SignInService {
  SignInService(this._manager);

  final AuthenticationManager _manager;

  Future<String> signIn(String username, String password) async {
    final Authentication attempt =
        UsernamePasswordAuthenticationToken.unauthenticated(
      principal: username,
      credentials: password,
    );

    try {
      final Authentication result = await _manager.authenticate(attempt);
      return 'signed in as ${result.obtainName()}';
    } on BadCredentialsException {
      return 'invalid username or password';
    } on UsernameNotFoundException {
      // Only reached when lookup masking is disabled.
      return 'invalid username or password';
    } on DisabledException {
      return 'account disabled';
    } on LockedException {
      return 'account locked';
    } on AccountExpiredException {
      return 'account expired';
    } on CredentialsExpiredException {
      return 'credentials expired';
    } on AccountStatusException {
      return 'account unavailable';
    } on AuthenticationException {
      return 'sign in failed';
    }
  }
}
```

## AccessDeniedException

`AccessDeniedException` is an authorization failure, not an authentication
one: the caller has an identity, but that identity is not allowed to perform
the action. `AuthorizationFilter` throws it for an authenticated caller whose
request rule denied access, and the method-security interceptor throws it when
a `@PreAuthorize` or `@PostAuthorize` expression is false.

Its default message is `Access is denied`. The `AccessDeniedHandler` renders it,
normally as `403`. You can replace the entry point and the handler for a chain:

```dart title="lib/web_security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class WebSecurityConfig {
  @Pod()
  SecurityFilterChain apiChain() {
    final http = HttpSecurity()
      ..exceptionHandling((exceptions) {
        exceptions.authenticationEntryPoint(
          const BearerAuthenticationEntryPoint(),
        );
        exceptions.accessDeniedHandler(
          const JsonAccessDeniedHandler(),
        );
      })
      ..authorizeHttpRequests((auth) {
        auth.requestMatchers(['/api/public/**']).permitAll();
        auth.anyRequest().authenticated();
      });

    return http.build();
  }
}
```

`BearerAuthenticationEntryPoint` writes `401` with a `WWW-Authenticate`
challenge, and `JsonAccessDeniedHandler` writes `403` with a JSON body. An
application pod of type `AuthenticationEntryPoint` or `AccessDeniedHandler`
replaces these defaults without editing the chain.

## InvalidCsrfTokenException

`InvalidCsrfTokenException` extends `AccessDeniedException` and reports a
state-changing request that is missing a valid CSRF token. Its default message
is `Invalid or missing CSRF token`. The browser model behind it is covered in
[Browser security](../concepts/browser-security.md).

`CsrfFilter` does not throw it. The filter runs before
`ExceptionTranslationFilter`, so a thrown denial would escape translation; the
filter writes the response itself through its `AccessDeniedHandler` instead.
The handler configured through `exceptionHandling` is the same instance passed
to both the CSRF filter and the exception translation filter, so one
configuration keeps the response shape consistent.

Exempt a path when a client cannot carry a token, such as a signed webhook:

```dart title="lib/csrf_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class CsrfConfig {
  @Pod()
  SecurityFilterChain browserChain() {
    final http = HttpSecurity()
      ..csrf((csrf) {
        csrf.ignoringRequestMatchers(['/webhooks/']);
      })
      ..authorizeHttpRequests((auth) {
        auth.requestMatchers(['/webhooks/']).permitAll();
        auth.anyRequest().authenticated();
      });

    return http.build();
  }
}
```

An exemption removes validation for the matched path. Keep the matcher as
narrow as the endpoint, and verify the request another way, for example with a
signature.

## Mapping to 401, 403 and 500

Three components participate, and which one sees the exception depends on
where it was thrown.

| Failure | Exception | Rendered by | Status |
| --- | --- | --- | --- |
| Credentials rejected, token invalid, account blocked | `AuthenticationException` | `AuthenticationEntryPoint` | `401` |
| Denied caller who is unauthenticated, anonymous or remember-me | `AccessDeniedException`, converted to `InsufficientAuthenticationException` | `AuthenticationEntryPoint` | `401` |
| Authenticated caller lacks the authority | `AccessDeniedException` | `AccessDeniedHandler` | `403` |
| Missing or invalid CSRF token | `InvalidCsrfTokenException` | `AccessDeniedHandler` called by `CsrfFilter` | `403` |
| Any other security failure | Base `SecurityException` or another leaf | Nothing in security; the web layer | `500` |

- `ExceptionTranslationFilter` handles failures raised inside the filter
  chain. It catches `AuthenticationException` and calls the entry point. It
  catches `AccessDeniedException` and inspects the current authentication: for
  an untrusted caller it calls the entry point with an
  `InsufficientAuthenticationException`; for a trusted one it calls the
  access-denied handler.
- `SecurityExceptionResolver` handles failures raised while the handler is
  invoked, where the filter chain can no longer translate them, such as a
  method-security denial. It is an `ExceptionResolver`, and it claims only a
  `SecurityException`: an `AuthenticationException` goes to the entry point, an
  `AccessDeniedException` goes to the access-denied handler, and anything else
  is left for the next resolver.
- The entry point writes `401`; the access-denied handler writes `403`. They do
  not decide anything, they only render.

A method-security denial is a handler-level failure, not a filter-level one:

```dart title="lib/report_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Service()
class ReportService {
  @PreAuthorize("hasRole('AUDITOR')")
  Future<String> audit(String reportId) async => 'audit $reportId';

  Future<String> export(String reportId) async {
    if (reportId.isEmpty) {
      // Not authentication or authorization: no security mapping claims it.
      throw SecurityException('report id missing');
    }
    return 'export $reportId';
  }
}
```

The denial from `audit` is an `AccessDeniedException`, so the resolver turns it
into `403`. The base `SecurityException` from `export` is neither an
`AuthenticationException` nor an `AccessDeniedException`, so the resolver
declines it and the dispatcher rethrows it. The web exception layer then wraps
the unhandled error in an `HttpException` with status `500`.

:::note
A `SecurityException` is only translated when the response is still writable.
`ExceptionTranslationFilter` rethrows it when the response is already
committed, because it cannot replace a partially written response.
:::

A parser error is not a security error. A `FormatException` from decoding a
header, or a `MultipartParseException` from `jetleaf_web`, does not extend
`SecurityException`, so the resolver returns `false` and the web layer keeps
its normal `400` or `415` handling. Filters that parse credentials convert the
parser error themselves at the boundary: the Basic filter catches
`FormatException` and commences the entry point with an
`AuthenticationException`, and the JWT decoder wraps a decode failure in
`BadCredentialsException`. Translate a parser error only where you can decide
what it means for the caller.

## Catching correctly

Catch the most specific type first, and never swallow a security failure
without a plan. The handler below maps each authentication family to one
client message:

```dart title="lib/json_authentication_failure_handler.dart"
import 'dart:convert';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Component()
class JsonAuthenticationFailureHandler
    implements AuthenticationFailureHandler {
  const JsonAuthenticationFailureHandler();

  @override
  Future<void> onAuthenticationFailure(
    ServerHttpRequest request,
    ServerHttpResponse response,
    AuthenticationException exception,
  ) async {
    final String message = switch (exception) {
      BadCredentialsException() => 'Invalid username or password',
      UsernameNotFoundException() => 'Invalid username or password',
      DisabledException() => 'Account disabled',
      LockedException() => 'Account locked',
      AccountExpiredException() => 'Account expired',
      CredentialsExpiredException() => 'Credentials expired',
      _ => 'Authentication failed',
    };

    response.setStatus(HttpStatus.UNAUTHORIZED);
    response.getHeaders().setContentType(MediaType.APPLICATION_JSON);

    final output = response.getBody();
    await output.writeString(
      jsonEncode({'error': 'unauthorized', 'message': message}),
    );
    await output.close();
  }
}
```

Wire it into form login so the filter uses it instead of the redirecting
default:

```dart title="lib/login_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class LoginConfig {
  @Pod()
  SecurityFilterChain loginChain(
    JsonAuthenticationFailureHandler failures,
  ) {
    final http = HttpSecurity()
      ..formLogin((form) => form.failureHandler(failures))
      ..authorizeHttpRequests((auth) {
        auth.requestMatchers(['/login']).permitAll();
        auth.anyRequest().authenticated();
      });

    return http.build();
  }
}
```

Two rules keep catches useful:

- Keep the cause. `cause` survives every level of the hierarchy, so log
  `error.cause` instead of discarding it with an empty catch block.
- Do not catch `AccessDeniedException` as if it were a login failure. It means
  the caller is authenticated but not permitted, and the correct reaction is a
  `403` or a step-up policy, not a new sign-in.

## What never to reveal to a client

Error text is attacker-controlled input to your decision-making. A response
that says `user not found` for one username and `wrong password` for another
turns your login form into an account directory. The same applies to account
status: `account locked` confirms that the account exists.

Follow these rules:

- Return one message for an unknown username and a wrong password. The default
  `BadCredentialsException` message already does this; keep the masking on
  unless an internal caller needs the difference.
- Decide deliberately whether account status is public. A support workflow may
  need it; a public login form usually should not distinguish it from bad
  credentials.
- Never put the submitted password, the raw token, the stored hash, or the
  exception cause into a response body. Log them on the server, with the
  request id.
- Remember that the default handlers echo `exception.message`. If you throw
  `AccessDeniedException('order 42 belongs to another tenant')`, the client
  reads it. That may be acceptable for an authorization denial, and it is never
  acceptable for a credential check.

This entry point keeps the client response fixed while the real exception is
still available to the server:

```dart title="lib/opaque_authentication_entry_point.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Component()
class OpaqueAuthenticationEntryPoint implements AuthenticationEntryPoint {
  const OpaqueAuthenticationEntryPoint();

  @override
  Future<void> commence(
    ServerHttpRequest request,
    ServerHttpResponse response,
    AuthenticationException exception,
  ) async {
    // Log exception and its cause on the server; do not echo them here.
    response.setStatus(HttpStatus.UNAUTHORIZED);
    response.getHeaders().set(HttpHeaders.WWW_AUTHENTICATE, 'Bearer');
    response.getHeaders().setContentType(MediaType.APPLICATION_JSON);

    final output = response.getBody();
    await output.writeString('{"error":"unauthorized"}');
    await output.close();
  }
}
```

:::warning
A handler that writes the exception message is a disclosure surface. Review
every custom entry point and denial handler before exposing it to untrusted
clients, and prefer a fixed message plus a server-side log.
:::

For the trust model behind these choices, see
[Threat model](../concepts/threat-model.md). For how the current principal is
bound while a handler runs, see
[Security context and SecurityContextHolder](security-context.md).
