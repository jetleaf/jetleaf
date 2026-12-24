---
title: Session management
description: The four session policies, how each selects a context repository, fixation protection and concurrency control.
---

# Session management

Jetleaf web security decides per request whether an HTTP session may be read,
created or ignored, and what happens to the session identifier after a
successful login. `SessionCreationPolicy` makes the first decision; a
`SessionAuthenticationStrategy` makes the second. This page explains each
policy's real behavior, the repository it selects, and how sessions are rotated
and capped. It is for application code that configures a chain or manages
sessions directly.

## SessionCreationPolicy

`SessionCreationPolicy` is an enum with four values. It is consumed when a
chain is built, in `SecurityFilterChainBuilder`, and it drives three separate
things: the context repository, the session strategy attached to the
authentication filter, and whether the session filters are installed.

| Policy | Context repository | Session strategy | Session filters |
| --- | --- | --- | --- |
| `stateless` | `NullSecurityContextRepository` | `NullAuthenticatedSessionStrategy` | None |
| `never` | `HttpSessionSecurityContextRepository` with `allowSessionCreation: false` | Composite: rotate, concurrency, register | `SessionManagementFilter` |
| `ifRequired` | `HttpSessionSecurityContextRepository` with `allowSessionCreation: true` | Composite: rotate, concurrency, register | `SessionManagementFilter` |
| `always` | `HttpSessionSecurityContextRepository` with `allowSessionCreation: true` | Composite: rotate, concurrency, register | `SessionCreationFilter` + `SessionManagementFilter` |

The session strategy column applies only when an `AuthenticationManager` is
configured, because it belongs to `AuthenticationFilter`. `ifRequired` is the
default of both `SessionCreationPolicy` and `SecurityFilterChainBuilder`.

```dart title="lib/security/session_chains.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class SessionChains {
  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..sessionManagement((session) =>
            session.sessionCreationPolicy(SessionCreationPolicy.stateless))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();

  @Pod()
  SecurityFilterChain browserChain() => (HttpSecurity()
        ..sessionManagement((session) =>
            session.sessionCreationPolicy(SessionCreationPolicy.ifRequired))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

### stateless

`stateless` installs `NullSecurityContextRepository` and
`NullAuthenticatedSessionStrategy`, and contributes no `SessionManagementFilter`.
The security layer neither reads an existing session nor creates one, even when
the request carries a session cookie. `NullSecurityContextRepository` always
loads an empty context and its save is a no-op.

This governs the security context only. Application code that calls
`request.getSession` directly still reaches the transport session. Use this
policy for token-authenticated APIs; see [Stateless APIs](#stateless-apis).

### never

`never` uses the session-backed repository but sets `allowSessionCreation` to
`false`. An existing session is still read, updated and cleared; only a new one
is forbidden. Saving a non-empty context without an existing session persists
nothing. `SessionManagementFilter` is installed, and the composite strategy
still rotates an existing session identifier and registers it.

`never` does not mean "no session exists". It means "security will not create
one". A session created elsewhere in the application is still used.

### ifRequired

`ifRequired` is the default. It uses `HttpSessionSecurityContextRepository` with
creation allowed, so a session is created only when a non-empty context must be
saved. A request that never authenticates does not create one, because saving an
empty context removes an attribute from an existing session rather than
creating one.

### always

`always` uses the same repository as `ifRequired` and additionally installs
`SessionCreationFilter`. That filter calls `request.getSession(true)` on every
request, so a session exists before the rest of the chain runs, even for a
request that never authenticates. It does not read or write session attributes;
it only ensures existence.

## Context repository selection

`SecurityFilterChainBuilder.obtainContextRepository()` resolves the repository
once per build, in this order:

1. `stateless` always returns `NullSecurityContextRepository`.
2. For the other policies, a `SecurityContextRepository` published as a shared
   object wins.
3. Otherwise the builder constructs `HttpSessionSecurityContextRepository`,
   with `allowSessionCreation` set to `false` only for `never`.

`SecurityContextHolderFilter` receives the resolved repository and uses it to
load and save the context. Because the loader is deferred, a request that never
reads the context never pays for a session lookup.

The shared object can be published with `setSharedObject`, or injected as a Pod
parameter of a chain factory. The auto-configured default chain receives a
`SecurityContextRepository` Pod, and that Pod defaults to
`NullSecurityContextRepository`. The default chain therefore keeps the context
request-scoped unless you override the Pod. For an application-built chain with
no shared repository, the policy alone decides.

```dart title="lib/security/session_storage.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class SessionStorage {
  @Pod()
  SecurityContextRepository securityContextRepository() =>
      const HttpSessionSecurityContextRepository();
}

@Service()
class SessionInspector {
  SessionInspector(this._repository);

  final SecurityContextRepository _repository;

  Future<Authentication?> current(ServerHttpRequest request) async {
    final context = await _repository.loadDeferredContext(request).get();
    return context.authentication;
  }
}
```

Overriding the repository does not change the policy's other effects: under
`stateless` the null repository is still used, and under `never` a shared
repository is not forced to refuse creation.

## Session fixation protection

Session fixation is an attack on when the identifier changes: an attacker
obtains an identifier, the victim logs in with it, and the attacker keeps
access if the server never rotates it. `ChangeSessionIdAuthenticationStrategy`
performs the rotation after successful authentication. It:

1. does nothing when the request has no session;
2. copies every attribute name and value from the current session;
3. invalidates the current session;
4. asks the request for a session again;
5. restores the attributes when the new session is valid and has a different
   identifier;
6. otherwise expires the configured cookie, because rotation did not happen.

The last step is the honest part. `dart:io` does not expose an API to mint a
session identifier in place, so the strategy cannot force a new one. When the
transport hands out a fresh identifier after invalidation, rotation succeeds and
the transport writes the matching cookie. When it cannot, the strategy does not
pretend: it writes an empty cookie with `Max-Age=0` so the next request starts
without the stale identifier. The previous session is invalidated either way.

`SessionFixationProtectionStrategy` is a named alias that delegates to
`ChangeSessionIdAuthenticationStrategy` with the default cookie name. Configure
the cookie name for your transport: `HttpSession.DARTSESSID` for `dart:io`,
`HttpSession.JSESSIONID` for servlet-style transports.

```dart title="lib/security/session_rotation.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Service()
class SessionRotation {
  SessionRotation(this._registry);

  final SessionRegistry _registry;

  Future<void> rotate(
    Authentication authentication,
    ServerHttpRequest request,
    ServerHttpResponse response,
  ) async {
    await const ChangeSessionIdAuthenticationStrategy(
      cookieName: HttpSession.DARTSESSID,
    ).onAuthentication(authentication, request, response);

    final session = request.getSession(false);
    if (session != null && session.isValid()) {
      _registry.registerNewSession(
        session.getId(),
        authentication.obtainName(),
      );
    }
  }
}
```

In a chain, this is not something you wire by hand. The authentication filter's
composite strategy runs `ChangeSessionIdAuthenticationStrategy` first for every
stateful policy, before concurrency control and registration.

## SessionCreationFilter

`SessionCreationFilter` is the eager half of the `always` policy. It occupies
the `SecurityFilterOrders.SESSION_MANAGEMENT` slot and calls
`request.getSession(true)` before continuing the chain. Later filters and
handlers then observe an existing session even when the request never
authenticates.

This differs from `HttpSessionSecurityContextRepository`, which creates a
session only when a non-empty context is saved. Under `ifRequired` an
unauthenticated request stays session-free; under `always` it does not.

`always` contributes both `SessionCreationFilter` and `SessionManagementFilter`
at the same slot. Equal orders keep their registration order, and the creation
filter is contributed first, so it runs before the management filter.

```dart title="lib/security/always_session_chain.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class AlwaysSessionChain {
  @Pod()
  SecurityFilterChain browserChain() => (HttpSecurity()
        ..sessionManagement((session) =>
            session.sessionCreationPolicy(SessionCreationPolicy.always))
        ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
      .build();
}
```

## Concurrency control

Concurrency control is split between the authentication strategy and the
management filter.

After authentication, the composite strategy runs three delegates in order:
`ChangeSessionIdAuthenticationStrategy` rotates the identifier,
`ConcurrentSessionControlAuthenticationStrategy` expires excess records, and
`RegisterSessionAuthenticationStrategy` records the current session.

`ConcurrentSessionControlAuthenticationStrategy` reads the principal's sessions
from the registry, excludes the session of the current request, sorts the rest
by `SessionInformation.lastRequest` oldest first, and expires enough of them to
leave room for the incoming session. A `maximumSessions` value of zero or less
means unlimited and does nothing. The current session is never expired, so
re-authenticating on an existing session does not log you out.

Expiry is recorded in the registry, not applied to the HTTP session
immediately. On the next request that uses an expired session,
`SessionManagementFilter` removes the record and calls `session.invalidate()`.
Set `maximumSessions` through the DSL:

```dart title="lib/security/session_concurrency.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class SessionConcurrency {
  @Pod()
  SessionRegistry sessionRegistry() => SessionRegistry();

  @Pod()
  SecurityFilterChain appChain(SessionRegistry registry) => (HttpSecurity()
        ..setSharedObject<SessionRegistry>(registry)
        ..sessionManagement((session) => session.maximumSessions(1))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

### SessionRegistry

`SessionRegistry` tracks the sessions that belong to each principal. The default
implementation, `InMemorySessionRegistry`, keeps `SessionInformation` records in
one map. A record holds a fixed `sessionId` and `principal`, a mutable
`lastRequest`, and a one-way expiry flag changed by `expire()`, `isExpired()` and
`touch()`.

| Member | Behavior |
| --- | --- |
| `registerNewSession(id, principal)` | Prunes expired records, evicts the oldest record when the registry cap is full, and stores a fresh record. |
| `obtainSessionInformation(id)` | Returns the record, or `null`; an expired record is removed and reported absent. |
| `obtainAllSessions(principal, {includeExpired})` | Returns the principal's records; expired ones are pruned unless explicitly included. |
| `removeSessionInformation(id)` | Stops tracking a session. |
| `pruneExpired()` | Removes every expired record and returns the count. |

Two caps exist and they are different. `SessionRegistry(maxSessions: n)` caps
the total number of records across all principals and evicts the oldest on
registration. `maximumSessions(n)` is the per-principal cap enforced by the
concurrency strategy. A registry published as a shared object replaces the
builder's own registry, so a Pod can change tracking without editing the chain.

The in-memory registry is per process and loses its records on restart. An
application with several nodes implements `SessionRegistry` over a shared store
and publishes that implementation instead.

A service can inspect and revoke sessions through the registry:

```dart title="lib/security/session_admin.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';

@Service()
class SessionAdmin {
  SessionAdmin(this._registry);

  final SessionRegistry _registry;

  List<String> sessionsOf(Object principal) => [
    for (final info in _registry.obtainAllSessions(principal))
      info.sessionId,
  ];

  int revokeAll(Object principal) {
    final sessions = _registry.obtainAllSessions(principal);
    for (final info in sessions) {
      info.expire();
      _registry.removeSessionInformation(info.sessionId);
    }
    return sessions.length;
  }
}
```

Removing the record ends tracking; `expire()` alone marks it so the management
filter terminates the HTTP session on its next use. Call both when you want the
record gone immediately.

## Stateless APIs

For a token-authenticated API, choose `stateless`. The security layer then uses
`NullSecurityContextRepository`, attaches `NullAuthenticatedSessionStrategy`,
and skips `SessionManagementFilter` entirely. No session is read or written by
the context repository, and no identifier is rotated or registered.

```dart title="lib/security/stateless_api_chain.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class StatelessApiChain {
  @Pod()
  SecurityFilterChain apiChain(AuthenticationManager manager) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..authenticationManager(manager)
            ..csrf((csrf) => csrf.disable())
            ..sessionManagement((session) =>
                session.sessionCreationPolicy(
                  SessionCreationPolicy.stateless,
                ))
            ..authorizeHttpRequests(
              (auth) => auth.anyRequest().authenticated(),
            ))
          .build();
}
```

Because `stateless` short-circuits repository resolution, publishing a
session-backed `SecurityContextRepository` cannot re-enable sessions for this
chain. Pair the policy with a token mechanism such as JWT or an opaque token;
see [Authentication](../authentication.md) for the manager that verifies them.

## Failure table

| Symptom | Cause | Fix |
| --- | --- | --- |
| No session under `ifRequired` | Nothing saved a non-empty context, and the repository creates a session only on save | Authenticate, or use `always` when every request needs one |
| Session exists even though the chain is stateless | Application code called `request.getSession` directly | The policy governs security context storage only; remove the direct call |
| Login keeps the old session identifier | The transport could not mint a new identifier after invalidation; the strategy expired the cookie instead | Check that `cookieName` matches the transport (`DARTSESSID` or `JSESSIONID`) |
| Concurrent logins are not capped | `maximumSessions` was never set (default unlimited), or the strategy is absent under `stateless` | Call `session.maximumSessions(n)` on a stateful chain |
| An evicted session still works once | Expiry is recorded in the registry; the HTTP session is invalidated on its next request | Expected; the next request through `SessionManagementFilter` terminates it |
| More sessions survive than expected | `SessionRegistry.maxSessions` (global record cap) was confused with `maximumSessions` (per principal) | Set the cap you mean: registry for total records, DSL for per principal |
| Limits are ignored across nodes | `InMemorySessionRegistry` is per process | Implement `SessionRegistry` over a shared store and publish it |
| Registry Pod has no effect | Another shared `SessionRegistry` wins over the builder's registry | Publish one registry and pass it with `setSharedObject` |

For the filters these settings produce, see
[The security filter chain](./filter-chain.md) and
[Filter ordering](./filter-ordering.md). For the DSL methods themselves, see
[The HttpSecurity DSL](./http-security-dsl.md). The underlying session and
cookie model is covered in
[Sessions, cookies and tokens](../concepts/sessions-cookies-and-tokens.md), and
the context the repository stores in
[Security context](../jetleaf-security/security-context.md).
