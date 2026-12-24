---
title: The SecurityContextHolderFilter
description: How the per-request context is loaded, bound, saved and cleared exactly once.
---

# The SecurityContextHolderFilter

`SecurityContextHolderFilter` gives each request its security context. It loads
the context through a `SecurityContextRepository`, binds it to a forked zone for
the rest of the chain, saves it when the chain finishes, and clears it on every
path. The class lives in
`lib/src/filter/request/security_context_holder_filter.dart` and is exported from
`package:jetleaf_web_security/filter.dart`.

This page is for application code that configures web security or supplies its
own repository, and for anyone tracing why an identity is or is not visible
during a request. The context itself is described in
[Security context and SecurityContextHolder](../jetleaf-security/security-context.md).

## Position in the chain

`SecurityContextHolderFilter.order` is
`SecurityFilterOrders.SECURITY_CONTEXT_HOLDER`, which is `-60`.
`ExceptionTranslationFilter` uses
`SecurityFilterOrders.EXCEPTION_TRANSLATION`, which is `-55`. A
`SecurityFilterChain` sorts its filters by ascending order, so the holder runs
**before** exception translation, not after it. Exception translation runs inside
the holder.

The order matters because exception translation reads the current
authentication when it decides whether a denial is a 401 or a 403. The context
must still be bound at that moment. For the same reason the holder precedes
authentication (`-50`), anonymous authentication (`-40`) and authorization
(`0`). The full table is in [Filter ordering](filter-ordering.md).

A chain built through the DSL already contains the holder. You configure the
rest of the chain and leave its position alone.

```dart title="lib/security/api_chain_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
final class ApiChainConfiguration {
  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..csrf((csrf) => csrf.disable())
        ..authorizeHttpRequests((auth) {
          auth.requestMatchers(['/api/public/**']).permitAll();
          auth.anyRequest().authenticated();
        }))
      .build();
}
```

## Load, bind, save, clear

The filter performs four steps around the downstream chain.

1. **Load.** It calls `contextRepository.loadDeferredContext(request)` and
   resolves the returned `DeferredSecurityContext` with `get()`.
2. **Bind.** It calls `SecurityContextHolder.runWithContext(callback, context)`.
   That forks a zone carrying the context, and every downstream filter and
   handler runs inside it.
3. **Save.** After the chain finishes, whether it returns or throws, it calls
   `contextRepository.saveContext(context, request, response)`.
4. **Clear.** It calls `SecurityContextHolder.clearContext()` in a `finally`
   block nested inside the save.

The nesting is the important part. Saving happens before clearing, and clearing
is in an inner `finally`, so it runs even when saving throws. The zone binding
is also discarded when `runWithContext` returns, which restores the previous
binding for the caller.

`HttpSessionSecurityContextRepository.saveContext` treats an empty or anonymous
context as a removal. It deletes the session attribute if a session exists and
never creates one just to clear it. A non-empty context is written to the
session only when the session policy and `allowSessionCreation` permit it.

The filter owns saving and clearing. Application code inside the request only
reads or updates the bound context.

```dart title="lib/identity/request_identity.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';

@Service()
final class RequestIdentity {
  RequestIdentity(this._trustResolver);

  final AuthenticationTrustResolver _trustResolver;

  Authentication? get current =>
      SecurityContextHolder.obtainContext().authentication;

  bool get isAnonymous => _trustResolver.isAnonymous(current);

  void adopt(Authentication authentication) {
    // Writes into the context bound by SecurityContextHolderFilter.
    SecurityContextHolder.updateContext(SecurityContext(authentication));
  }
}
```

`updateContext` copies the authentication into the bound context. It throws
`IllegalStateException` when no zone is bound, so it is only valid inside a
request or another `runWithContext` scope. Whatever the request writes is what
the filter saves afterwards.

## Deferred loading

`SecurityContextRepository.loadDeferredContext` returns a
`DeferredSecurityContext`, not a context. The loader behind it does not run
until `get()` is called.

`DeferredSecurityContext` guarantees three things:

- The loader runs at most once. Concurrent calls to `get()` share one pending
  future and receive the same instance.
- A loader that returns `null` becomes a fresh empty `SecurityContext`.
- A loader failure is remembered, so every later `get()` on the same instance
  returns the same error.

`isLoaded()` reports whether the loader has completed.

The holder resolves the deferred context exactly once, because it cannot bind a
value it has not read. Deferral still avoids work in two cases: a request that
never reaches the holder, and a re-dispatch that finds the request already
applied or the context already bound.

A repository can keep the lazy behavior while application code decides whether
to read at all.

```dart title="lib/identity/optional_identity_lookup.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/core.dart';

@Service()
final class OptionalIdentityLookup {
  OptionalIdentityLookup(this._repository);

  final SecurityContextRepository _repository;

  Future<Authentication?> currentOrNull(ServerHttpRequest request) async {
    final DeferredSecurityContext deferred =
        _repository.loadDeferredContext(request);

    if (request.getHeaders().getFirst('X-Inspect-Identity') != 'true') {
      // get() is never called, so the session is never read.
      return null;
    }

    return (await deferred.get()).authentication;
  }
}
```

## Once per request

The filter marks the request with `APPLIED_ATTRIBUTE`
(`jetleaf.security.securityContextHolder.applied`) so a forward, an error
dispatch or a nested invocation does not load, rebind or clear the context a
second time.

The attribute drives four cases:

- **Already applied.** The filter calls `chain.next` and returns. Nothing is
  reloaded or cleared.
- **Context already bound.** The filter calls `chain.next` and returns. An
  outer owner keeps the binding and is responsible for saving and clearing it.
- **Not applied and not bound.** The filter sets the attribute, loads, binds,
  runs the chain, saves and clears.
- **Load fails.** The filter removes the attribute and rethrows, because no
  binding was established and an error dispatch may retry.

The attribute belongs to one request object. The next request starts without it
and gets its own zone and context.

```dart title="lib/security/context_diagnostics_filter.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

@Component()
final class ContextDiagnosticsFilter extends SecurityFilter {
  @override
  int get order => SecurityFilterOrders.AUTHENTICATION - 1;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    final applied =
        request.getAttribute(SecurityContextHolderFilter.APPLIED_ATTRIBUTE) ==
            true;
    response.getHeaders().set('X-Context-Applied', '$applied');
    await chain.next(request, response);
  }
}
```

This filter runs after the holder and before authentication, so the header
reports `true` on the first pass. It would still report `true` on a re-dispatch
of the same request.

## Error handling

The filter does not catch application errors. It guarantees cleanup and lets
the error continue outward.

- **Load error.** No context is bound, the applied attribute is removed, and
  the error is rethrown.
- **Downstream error.** The `finally` still saves and clears, then the error
  propagates.
- **Save error.** The inner `finally` still clears, then the save error
  propagates. Because the save runs in a `finally`, a save error replaces a
  downstream error when both fail.

A failed save therefore cannot leave a context bound for the next request. The
zone binding ends with `runWithContext`, and `clearContext` has already removed
the authentication from the bound context. The next request loads into a new
zone.

`ExceptionTranslationFilter` sits inside the holder, so it usually turns
`AuthenticationException` and `AccessDeniedException` into responses before the
holder sees them. Other errors, and security errors on an already committed
response, reach the holder and propagate after cleanup.

```dart title="lib/security/error_handling_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
final class ErrorHandlingConfiguration {
  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..exceptionHandling((exceptions) {
          exceptions.authenticationEntryPoint(
            const BearerAuthenticationEntryPoint(),
          );
          exceptions.accessDeniedHandler(const JsonAccessDeniedHandler());
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

## Custom repositories

A repository implements `SecurityContextRepository`:

| Member | Purpose |
| --- | --- |
| `loadDeferredContext(request)` | Returns the lazy loader for this request. |
| `saveContext(context, request, response)` | Persists or removes the context after the chain. |

The package ships two implementations. `NullSecurityContextRepository` loads an
empty context and saves nothing, which suits stateless authentication.
`HttpSessionSecurityContextRepository` stores the context in the HTTP session
and accepts `allowSessionCreation`, `contextAttributeName` and `trustResolver`.

There is no dedicated DSL hook for the repository. `HttpSecurity` has no
`securityContext(...)` configurer; the public route is
`setSharedObject<SecurityContextRepository>`. The chain builder resolves the
repository as follows:

- `SessionCreationPolicy.stateless` always uses
  `NullSecurityContextRepository`, ignoring any shared repository.
- For any other policy, a shared `SecurityContextRepository` wins.
- Otherwise it builds `HttpSessionSecurityContextRepository`, with
  `allowSessionCreation: false` for the `never` policy.

You can also declare the repository as a Pod. The default chain from
`WebSecurityAutoConfiguration` receives it and publishes it as a shared object,
as long as you have not replaced that chain.

```dart title="lib/security/request_attribute_security_context_repository.dart"
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/core.dart';

/// Application code, not a Jetleaf type: keeps the context on the request.
final class RequestAttributeSecurityContextRepository
    implements SecurityContextRepository {
  static const String ATTRIBUTE = 'app.securityContext';

  const RequestAttributeSecurityContextRepository();

  @override
  DeferredSecurityContext loadDeferredContext(ServerHttpRequest request) =>
      DeferredSecurityContext(() async {
        final stored = request.getAttribute(ATTRIBUTE);
        return stored is SecurityContext ? stored : null;
      });

  @override
  Future<void> saveContext(
    SecurityContext context,
    ServerHttpRequest request,
    ServerHttpResponse response,
  ) async {
    request.setAttribute(ATTRIBUTE, context);
  }
}
```

Publish it through the shared objects of your chain:

```dart
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

import 'request_attribute_security_context_repository.dart';

@Configuration()
final class ContextStorageConfiguration {
  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..setSharedObject<SecurityContextRepository>(
          const RequestAttributeSecurityContextRepository(),
        )
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

Or declare a Pod and keep the default chain:

```dart
@Configuration()
final class SessionStorageConfiguration {
  @Pod()
  SecurityContextRepository securityContextRepository() =>
      const HttpSessionSecurityContextRepository(allowSessionCreation: false);
}
```

For direct use, construct the filter with your repository and place it one slot
before the built-in holder. The built-in holder then sees the applied attribute
and becomes a pass-through.

```dart
final chain = (HttpSecurity()
      ..addFilterBefore(
        SecurityContextHolderFilter(
          contextRepository: const RequestAttributeSecurityContextRepository(),
        ),
        SecurityContextHolderFilter,
      )
      ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
    .build();
```

For the surrounding pipeline see [The security filter chain](filter-chain.md)
and [The HttpSecurity DSL](http-security-dsl.md). For how sessions and cookies
carry identity between requests see
[Sessions, cookies, and tokens](../concepts/sessions-cookies-and-tokens.md), and
for the exceptions the chain translates see
[Security exceptions](../jetleaf-security/exceptions.md).
