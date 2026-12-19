---
title: Method security
description: "Protect service methods with @PreAuthorize, @PostAuthorize, @Secured and @RolesAllowed, understand the expression root, and diagnose a check that does not run."
---

# Method security

Web security decides whether a request may reach a controller. Method security decides whether a specific service call may proceed. It runs inside the container, usually after the web layer has produced an authenticated principal, and it applies to any proxied pod method, not only controllers.

That second layer matters because a URL rule is coarse. `/api/reports/**` may be open to any authenticated user while deleting a report requires an administrator. Method security expresses that rule next to the code it protects.

## Enable it

`@EnableMethodSecurity()` is required, and it is read only from the entry application class. Putting it on an arbitrary `@Configuration` class has no effect:

```dart title="lib/app.dart"
@EnableMethodSecurity(
  prePostEnabled: true,
  securedEnabled: true,
  jsr250Enabled: true,
)
@JetleafApplicationStarter()
class App {}
```

- `prePostEnabled` enables `@PreAuthorize` and `@PostAuthorize`. It is on by default.
- `securedEnabled` enables `@Secured`. It is off by default.
- `jsr250Enabled` enables `@RolesAllowed`. It is off by default.

Without `@EnableMethodSecurity`, all method-security pods are removed.

The check runs through a generated proxy. The class must be a pod with a proxy stereotype (`@Service`, `@Repository`, `@Component`, `@Configuration`, `@Controller`, `@RestController`, `@Pod`, ...), must live in the root package's `lib/`, and must be proxyable: not `final`, `sealed`, `private` or a `mixin class`, and it must re-declare any inherited members it wants guarded. `jl build` must run after the annotations change.

One more constraint is easy to miss: only methods returning `void`, `Future`, `Future<T>`, `FutureOr` or `FutureOr<T>` are intercepted. A synchronous method that returns a value is forwarded to the real object without a security check even when it is annotated.

## The expression language

`@PreAuthorize` and `@PostAuthorize` take an expression. It is a small boolean language, not Dart.

Roots:

| Name | Value |
| --- | --- |
| `authentication` | The current `Authentication`; supports `.name`, `.principal`, `.isAuthenticated`. |
| `principal` | The principal object. |
| `#parameterName` | A method argument by name. |
| `parameterName` | The same argument without `#`. |
| `returnObject` | The returned value, in `@PostAuthorize` only. |

Functions: `permitAll`, `denyAll`, `isAuthenticated`, `isAnonymous`, `hasRole`, `hasAnyRole`, `hasAuthority` and `hasAnyAuthority`. The first four may be written without parentheses. `hasAnyRole` and `hasAnyAuthority` accept either a list or several arguments: `hasAnyRole(['ADMIN', 'AUDITOR'])` or `hasAnyRole('ADMIN', 'AUDITOR')`.

Operators are `and`/`&&`, `or`/`||` and `not`/`!`, with parentheses. Precedence is `!`, then `and`, then `or`. The only comparisons are `==` and `!=`. There is no arithmetic, no `<`/`>` and no method call: `#id.startsWith('rep_')` throws a `ParserException` at evaluation time because `#id.startsWith` is not a known function. Compare values instead: `#id == 'rep_1'`.

`hasRole('ADMIN')` checks for the `ROLE_ADMIN` authority. `hasAuthority('REPORT_READ')` checks the exact string. Mixing them up is the usual reason a valid user is denied. Both role and authority checks expand through the `RoleHierarchy` when one is configured.

## Before the method

```dart title="lib/report_service.dart"
@Service()
class ReportService {
  @PreAuthorize("hasRole('ADMIN')")
  Future<void> deleteReport(String id) async { ... }

  @PreAuthorize("hasAuthority('REPORT_READ') and #id == 'rep_1'")
  Future<Report> load(String id) async { ... }
}
```

`@PreAuthorize` runs before the method body. A false expression throws `AccessDeniedException` and the method never runs.

Use it when the decision depends only on the caller and the arguments.

## After the method

```dart title="lib/report_service.dart"
@PostAuthorize("returnObject != null and returnObject.owner == authentication.name")
Future<Report> loadOwn(String id) async { ... }
```

`@PostAuthorize` runs after the method returns normally and can inspect `returnObject`. Use it when the decision depends on what was loaded, such as ownership. The method has already run, so do not use it for expensive or side-effecting work you wanted to prevent. If the method throws, the post-check is skipped and the exception propagates.

A null return is exposed as `null`, and a property path through it resolves to `null` rather than throwing. So `returnObject.owner == authentication.name` with a null result is simply `false` (a normal denial). Only a non-boolean terminal expression or a malformed expression throws.

## The other styles

```dart title="lib/report_service.dart"
@Secured(['REPORT_WRITE'])
Future<void> publish(String id) async { ... }

@RolesAllowed(['ADMIN', 'AUDITOR'])
Future<AuditSummary> summary() async { ... }
```

- `@Secured([...])` requires one of the exact authority strings. An empty list denies everyone.
- `@RolesAllowed([...])` is the JSR-250 form and receives role names. It adds the `ROLE_` prefix when absent. An empty list denies everyone.

They are less expressive than `@PreAuthorize`, but they are standard and readable. Enable the matching style or the annotation is ignored.

## Class-level annotations

All four annotations can be placed on a class as well as a method. Class-level checks are evaluated first, and every matching annotation is enforced: a method annotation does not override a class annotation, they combine with logical AND. Only direct annotations are read; repeatable or composed annotations are not supported.

One caveat: a method inherited from a superclass may report the superclass as its declaring class, so a class-level annotation on the subclass may not apply to it.

## Which annotations run where

| Annotation | Interceptor | Enablement flag |
| --- | --- | --- |
| `@PreAuthorize` | `AuthorizationManagerBeforeMethodInterceptor` | `prePostEnabled` |
| `@Secured` | `AuthorizationManagerBeforeMethodInterceptor` | `securedEnabled` |
| `@RolesAllowed` | `AuthorizationManagerBeforeMethodInterceptor` | `jsr250Enabled` |
| `@PostAuthorize` | `AuthorizationManagerAfterMethodInterceptor` | `prePostEnabled` |

A method with only `@PostAuthorize` does not activate the before interceptor.

## How interception works

1. The generated proxy overrides each interceptable method and calls `when(method, args, () => delegate.method(...))`.
2. The dispatcher resolves the real class and method, builds a `SimpleMethodInvocation`, and binds arguments by index and name.
3. Every matching before-interceptor runs. A denial throws before `proceed()`.
4. The method runs.
5. Every after-returning interceptor runs with the result (post-authorize).
6. On a thrown exception, after-throwing handlers run and the exception propagates.

Self-invocation bypasses the proxy: a call from one method of the class to another does not pass through interception.

## How it fails

| Symptom | Cause | Fix |
| --- | --- | --- |
| The check never runs | No proxy: final class, self-invocation, no stereotype, or a stale build | Make the class proxyable, call it from another pod, run `jl build` |
| The check never runs on one method | A synchronous non-`void` return type | Return `Future<T>` or make the method `void` |
| `@Secured` is ignored | `securedEnabled` is false | Enable it |
| `@RolesAllowed` is ignored | `jsr250Enabled` is false | Enable it |
| `@EnableMethodSecurity` seems ignored | It is on a configuration class, not the entry application | Move it to the `@JetleafApplicationStarter()` class |
| A valid admin gets 403 | `hasAuthority('ADMIN')` used instead of `hasRole('ADMIN')` | Use the right check |
| Access is denied instead of throwing | A `#name` does not match a parameter, so it resolves to `null` | Match the parameter names |
| The request returns 500 | The expression is malformed (`ParserException`) | Fix the expression syntax |

Failure propagation:

- `AccessDeniedException` from a method check is handled by `SecurityExceptionResolver`, or by `ExceptionTranslationFilter` at the filter level, and goes to the `AccessDeniedHandler`, which writes `403`.
- `AuthenticationException` goes to the `AuthenticationEntryPoint`, which writes `401`.
- `ParserException` is not a security exception, so it surfaces as a `500`.

## Test both outcomes

A method-security test that only checks the happy path proves little. Assert the denial too: a request the web layer rejects gives 401, and an authenticated request with the wrong authority gives 403.

```dart title="test/report_api_test.dart"
final client = HttpClient();

final request = await client.getUrl(uri.resolve('/api/reports/rep_1'));
request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $userToken');
final response = await request.close();

expect(response.statusCode, 403);
client.close();
```

Unit-test the service directly as well: call it without a bound security context and expect an `AccessDeniedException`, then bind one with `SecurityContextHolder.runWithContext` and the expected authorities.

For the web-level rules that run before this layer, see [Authorization](./authorization.md). For the principal and authorities, see [Authentication](./authentication.md).
