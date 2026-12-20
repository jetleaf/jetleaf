---
title: Configure CORS and CSRF
description: Decide between browser cookies and bearer tokens, then configure the two protections that follow from it.
---

# Configure CORS and CSRF

**The problem.** A browser client on another origin gets a CORS error, and a cookie-authenticated app needs CSRF protection without breaking its API clients.

**What you need.** `jetleaf`, `jetleaf_web`, and optionally `jetleaf_security`.

Both protections are disabled by default. Enabling them without configuring them is not protection.

## Decide first

| Client | CORS | CSRF | Session |
| --- | --- | --- | --- |
| Bearer-token SPA | Yes, for the app origin | No | `stateless` |
| Cookie session, cross-origin | Yes, with credentials | Yes | `ifRequired` or `always` |
| Server-rendered, same origin | No | Yes | `ifRequired` |

The reason is the credential. A bearer token is sent explicitly by JavaScript, so a cross-site page cannot make the browser attach it. A cookie is attached automatically, so a cross-site form can ride it.

## The solution: properties

```yaml title="resources/application.yaml"
jetleaf:
  web:
    cors:
      enabled: true
      allowed-origins: "https://app.example.com"
      allowed-methods: "GET,POST,PUT,PATCH,DELETE,OPTIONS"
      allowed-headers: "Authorization,Content-Type,X-CSRF-TOKEN"
      allow-credentials: true
    csrf:
      enabled: true
      header-name: X-CSRF-TOKEN
```

## The solution: a security chain

```dart title="lib/security_config.dart"
@Pod()
SecurityFilterChain apiChain(AuthenticationManager manager) =>
    (HttpSecurity()
          ..securityMatcher(PathPatternMatcher('/api/**'))
          ..csrf((csrf) => csrf.disable())
          ..cors((cors) => cors.configuration(const CorsConfiguration(
                allowedOrigins: ['https://app.example.com'],
                allowedMethods: ['GET', 'POST', 'PUT', 'DELETE', 'OPTIONS'],
                allowedHeaders: ['Authorization', 'Content-Type'],
                allowCredentials: true,
              )))
          ..authenticationManager(manager)
          ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
        .build();
```

For a cookie-based app, keep CSRF enabled and make sure the client can read the token and send it back.

## Why it works

- CORS is enforced by the browser, not the server. The server must answer the preflight `OPTIONS` with the `Access-Control-*` headers. The request is only sent if the browser accepts them.
- `allowCredentials: true` cannot be combined with a wildcard origin. The browser rejects it, and for good reason.
- The preflight is unauthenticated. Do not put it behind `authenticated()`.
- CSRF protection assumes a cookie credential. The server issues a token for safe requests and requires it for state-changing ones.
- `SameSite` cookies reduce CSRF, but they are not a substitute for a token on forms.

## Variation: one controller

When the whole app has one origin policy, annotate the controller instead of the global config:

```dart title="lib/public_controller.dart"
@RestController('/api/public')
@CrossOrigin(
  origins: ['https://app.example.com'],
  methods: [HttpMethod.GET, HttpMethod.POST],
  allowCredentials: true,
)
class PublicController {}
```

## When it still fails

| Symptom | Cause | Fix |
| --- | --- | --- |
| Browser blocks the response | Origin not allowed | Add it exactly, no trailing slash |
| Preflight returns 401 | OPTIONS is behind authentication | Permit it |
| Credentials are dropped | `allowCredentials` false or origin is `*` | Set both correctly |
| 403 on POST with a cookie | CSRF token missing | Send the header or form field |
| API client breaks after enabling CSRF | It does not send the token | Disable CSRF for token APIs |
| Works in curl, not in the browser | curl does not enforce CORS | Test in the browser |

For filters and interceptors see [Middleware](../../web/middleware.md), and for the chain model see [Authorization](../../security/authorization.md).
