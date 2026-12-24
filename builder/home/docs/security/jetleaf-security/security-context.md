---
title: Security context and SecurityContextHolder
description: How the current Authentication is stored in a zone-local context, and how to use it inside and outside a request.
---

# Security context and SecurityContextHolder

`SecurityContextHolder` is how Jetleaf code answers "who is calling right
now?" without threading an identity argument through every method. This page
explains what it stores, how the storage follows asynchronous work, and how to
bind a context when no request is present. It is for application code that
reads the current principal, and for tests or background jobs that must supply
one.

## What the context is

A `SecurityContext` is a small mutable carrier for one `Authentication`:

- `authentication` holds the token for the current caller, or `null` when the
  request is unauthenticated.
- `updateAuthentication(value)` is the method form of assigning that field.

`SecurityContextHolder` is the ambient access point. It does not own the
context itself; it reads the context bound to the current asynchronous
execution, or binds one for the duration of a callback. The identity model
behind the token is covered in [Credentials and factors](../concepts/credentials-and-factors.md).

```dart title="lib/audit_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class AuditService {
  const AuditService();

  String describeCaller() {
    final SecurityContext context = SecurityContextHolder.obtainContext();
    final Authentication? authentication = context.authentication;

    if (authentication == null) {
      return 'anonymous';
    }

    return '${authentication.obtainName()} '
        '(${authentication.obtainAuthorities().length} authorities)';
  }
}
```

The service never receives the caller as a parameter. Inside a bound scope,
`describeCaller` reads the same authentication as every other component in
that scope.

## Why a zone, not a thread-local

Dart runs your code on an isolate's event loop. There is no thread-local
storage to attach a request identity to, and there is no one thread per
request: many requests interleave their callbacks at `await` points on the same
isolate.

A `Zone` is Dart's unit for that execution. `runZoned` forks a child zone with
its own zone values, and every `Future`, `Timer` and `Stream` callback created
inside it runs in the same zone. `SecurityContextHolder` stores the context
under a private `Symbol` key in that zone. The web security filter binds one
zone per HTTP request, so two requests running concurrently keep separate
mutable contexts. For how identity crosses the request boundary in practice,
see [Sessions, cookies, and tokens](../concepts/sessions-cookies-and-tokens.md).

```dart title="lib/security_scope.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class SecurityScope {
  const SecurityScope();

  Future<T> as<T>(
    Authentication? authentication,
    Future<T> Function() work,
  ) {
    return SecurityContextHolder.runWithContext(
      work,
      SecurityContext(authentication),
    );
  }
}
```

Each call to `as` gets its own child zone even when the calls overlap, so the
`Authentication` passed to one call is never observed by the other.

## The API

All members are static on `SecurityContextHolder`.

| Member | Returns | Behavior |
| --- | --- | --- |
| `obtainContext()` | `SecurityContext` | The bound context, or a fresh read-only empty context outside a scope. Never `null`. |
| `hasContext()` | `bool` | `true` only when the current zone was created by `runWithContext`. |
| `runWithContext(fn, [context])` | `R` | Runs `fn` in a forked zone and restores the previous binding afterward. |
| `updateContext(context)` | `void` | Copies `context.authentication` into the bound context. Throws outside a scope. |
| `clearContext()` | `void` | Sets the bound context's authentication to `null`. No-op outside a scope. |
| `createEmptyContext()` | `SecurityContext` | A new context with no authentication. |

### obtainContext, hasContext

`obtainContext()` always returns a `SecurityContext`; it never returns `null`.
`hasContext()` tells you whether that context is actually bound, which is the
check to use when absence matters.

```dart title="lib/current_user.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class CurrentUser {
  const CurrentUser();

  Authentication? get authentication {
    if (!SecurityContextHolder.hasContext()) {
      return null;
    }

    return SecurityContextHolder.obtainContext().authentication;
  }

  String get name => authentication?.obtainName() ?? 'anonymous';
}
```

### runWithContext

`runWithContext` forks the zone. Pass a context to bind a specific one, or omit
it to inherit the context already bound to the caller. When nothing is bound,
it creates a fresh empty context. Anything `fn` starts, including asynchronous
work, runs inside the new zone.

```dart title="lib/report_job.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class ReportJob {
  const ReportJob();

  Future<void> runAs(
    Authentication actor,
    Future<void> Function() job,
  ) {
    return SecurityContextHolder.runWithContext(
      job,
      SecurityContext(actor),
    );
  }

  Future<void> runInherited(Future<void> Function() job) {
    // No context argument: an outer binding is reused.
    return SecurityContextHolder.runWithContext(job);
  }
}
```

The previous binding is restored when the callback returns, including when it
throws.

### updateContext, clearContext, createEmptyContext

Use these when you already have a scope and want to change or reset the
authentication without forking another zone.

```dart title="lib/request_session.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class RequestSession {
  const RequestSession();

  Future<void> run(
    Authentication authentication,
    Future<void> Function() work,
  ) async {
    final context = SecurityContextHolder.createEmptyContext()
      ..updateAuthentication(authentication);

    await SecurityContextHolder.runWithContext(() async {
      try {
        await work();
      } finally {
        // Drops the authentication; the zone stays bound until it exits.
        SecurityContextHolder.clearContext();
      }
    }, context);
  }

  Future<void> stepUp(
    Authentication elevated,
    Future<void> Function() work,
  ) {
    return SecurityContextHolder.runWithContext(() async {
      final Authentication? previous =
          SecurityContextHolder.obtainContext().authentication;

      SecurityContextHolder.updateContext(SecurityContext(elevated));
      try {
        await work();
      } finally {
        SecurityContextHolder.updateContext(SecurityContext(previous));
      }
    });
  }
}
```

`updateContext` copies only the authentication into the bound instance; other
state on that instance is left untouched. It throws `IllegalStateException`
when no zone is bound.

## Nested scopes and inheritance

Nesting follows two rules:

- With an explicit context, `runWithContext` binds that exact object. It does
  not copy it.
- Without a context, it reuses the outer object, so the inner code sees the
  identical instance.

The outer binding is restored when the inner zone exits.

```dart title="lib/maintenance_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class MaintenanceService {
  const MaintenanceService();

  Future<void> runAs(
    Authentication caller,
    Authentication operator,
    Future<void> Function() work,
  ) async {
    await SecurityContextHolder.runWithContext(() async {
      final SecurityContext outer =
          SecurityContextHolder.obtainContext();

      await SecurityContextHolder.runWithContext(() async {
        // The inner scope has its own context instance.
        assert(
          !identical(SecurityContextHolder.obtainContext(), outer),
        );
        await work();
      }, SecurityContext(operator));

      // The outer binding is back in effect.
      assert(identical(SecurityContextHolder.obtainContext(), outer));
    }, SecurityContext(caller));
  }
}
```

:::caution
Because an explicit context is bound by reference, mutating it inside a nested
scope also changes what the outer scope sees. Create a new `SecurityContext`
when the inner work must not affect the outer identity.
:::

Inheritance without a context is deliberate: `runInherited` in the previous
section lets a helper join the caller's identity instead of starting a second,
unrelated one.

## The unbound fallback

Outside any `runWithContext` scope, `obtainContext()` returns a detached,
read-only empty context:

- Reading `authentication` yields `null`.
- Writing `authentication` throws `IllegalStateException`.
- Each call returns a new instance; nothing is stored between calls.
- `hasContext()` is `false`, `clearContext()` is a no-op, and `updateContext()`
  throws.

The fallback exists so a read never fails with a null check. It is not a place
to put identity: there is no zone that could keep the value for a later read.

```dart title="lib/startup_report.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class StartupReport {
  const StartupReport();

  String describe() {
    final SecurityContext context = SecurityContextHolder.obtainContext();
    return 'bound=${SecurityContextHolder.hasContext()}, '
        'caller=${context.authentication?.obtainName() ?? 'none'}';
  }

  void bindWithoutScope(Authentication authentication) {
    // Throws IllegalStateException: no zone can hold the value.
    SecurityContextHolder.obtainContext().authentication = authentication;
  }
}
```

To give startup code an identity, wrap it in `runWithContext` with an explicit
context instead of assigning to the fallback.

## Background work and isolates

Zone values follow the asynchronous work you start, not the other way around:

- A `Future`, `Timer`, `Stream` subscription or `await` continuation created
  inside the scope runs in that zone and sees the context.
- Work scheduled from outside the scope does not see it.
- An isolate does not inherit zone values. `Isolate.run` and `Isolate.spawn`
  start in a fresh root zone, so `hasContext()` is `false` there.

```dart title="lib/audit_dispatcher.dart"
import 'dart:isolate';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class AuditDispatcher {
  const AuditDispatcher();

  Future<void> dispatch(String entry) {
    // Created in the caller's zone, so the callback inherits it.
    return Future(() async {
      final String? caller = SecurityContextHolder
          .obtainContext()
          .authentication
          ?.obtainName();
      await _write(entry, caller);
    });
  }

  Future<void> dispatchOnIsolate(String entry) {
    return Isolate.run(() async {
      // A new isolate has its own root zone: nothing is bound here.
      await _write(entry, null);
    });
  }

  static Future<void> _write(String entry, String? caller) async {}
}
```

If an isolate needs the identity, pass the data it needs as an argument (a user
id, for example) and bind a context there with `runWithContext`. Do not pass the
live `SecurityContext`: the isolate gets a copy, and mutations in one isolate
are not visible in the other.

Fire-and-forget work started inside a request still shares that request's
mutable context. The web filter clears the authentication when the request
ends, so copy the values you need before the scope closes rather than reading
them later from a detached task.

## Common mistakes

| Symptom | Cause | Fix |
| --- | --- | --- |
| `IllegalStateException` on assignment | Mutating the context outside a scope | Wrap the work in `runWithContext` |
| Two reads outside a scope are not identical | The unbound fallback is a new instance per call | Bind a context before writing |
| Inner work changes the outer identity | An explicit context is bound by reference | Pass a new `SecurityContext` |
| `hasContext()` is still true after logout | `clearContext` clears only the authentication | Exit the scope to drop the binding |
| Background job sees the wrong user | It was scheduled outside the request zone | Schedule it inside, or bind explicitly |
| Isolate sees `hasContext() == false` | Isolates do not inherit zone values | Pass identity as data and rebind |

```dart title="lib/notification_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class NotificationService {
  const NotificationService();

  void writeWithoutScope(Authentication authentication) {
    // Wrong: throws IllegalStateException.
    SecurityContextHolder.obtainContext().authentication = authentication;
  }

  Future<void> writeWithScope(
    Authentication authentication,
    Future<void> Function() work,
  ) {
    // Right: the zone holds the value for the whole callback.
    return SecurityContextHolder.runWithContext(
      work,
      SecurityContext(authentication),
    );
  }
}
```

`hasContext()` answers whether a zone is bound, not whether a caller is
authenticated: a bound context can still have a `null` authentication. Check
`authentication` for that question.

For the trust model behind an unauthenticated or anonymous caller, see
[Security fundamentals](../concepts/security-fundamentals.md). For how a
request's identity is carried between the client and the server, see
[Sessions, cookies, and tokens](../concepts/sessions-cookies-and-tokens.md).
