---
title: Method security
description: "Protect service methods with @PreAuthorize, @PostAuthorize, @Secured and @RolesAllowed, understand the expression root, and diagnose a check that does not run."
---

# Method security

Web security decides whether a request may reach a controller. Method security decides whether a specific service call may proceed. It runs inside the container, after the web layer has produced an authenticated principal, and it applies to any pod method, not only controllers.

That second layer matters because a URL rule is coarse. `/api/reports/**` may be open to any authenticated user while deleting a report requires an administrator. Method security expresses that rule next to the code it protects.

## Enable it

`@EnableMethodSecurity()` is required. Each annotation style is opt-in:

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
- `securedEnabled` enables `@Secured`.
- `jsr250Enabled` enables `@RolesAllowed`.

The check is implemented by a generated proxy. The class must be a pod and must be proxyable, and `jl build` must run after the annotations change.

## The expression root

Expressions can read:

| Name | Value |
| --- | --- |
| `authentication` | The current `Authentication`. |
| `principal` | The principal object. |
| `#parameterName` | A method argument by name. |
| `returnObject` | The returned value, in `@PostAuthorize` only. |

Boolean `and`, `or` and `not` combine checks. The common functions are `hasRole`, `hasAnyRole`, `hasAuthority`, `hasAnyAuthority` and `isAuthenticated`.

`hasRole('ADMIN')` checks for the `ROLE_ADMIN` authority. `hasAuthority('REPORT_READ')` checks the exact string. Mixing them up is the usual reason a valid user is denied.

## Before the method

```dart title="lib/report_service.dart"
@Service()
class ReportService {
  @PreAuthorize("hasRole('ADMIN')")
  Future<void> deleteReport(String id) async { ... }

  @PreAuthorize("hasAuthority('REPORT_READ') and #id.startsWith('rep_')")
  Future<Report> load(String id) async { ... }
}
```

`@PreAuthorize` runs before the method body. A false expression throws `AccessDeniedException` and the method never runs.

Use it when the decision depends only on the caller and the arguments.

## After the method

```dart title="lib/report_service.dart"
@PostAuthorize("returnObject.owner == authentication.name")
Future<Report> loadOwn(String id) async { ... }
```

`@PostAuthorize` runs after the method and can inspect `returnObject`. Use it when the decision depends on what was loaded, such as ownership. The method has already run, so do not use it for expensive or side-effecting work you wanted to prevent.

Guard against a null return in the expression, or the check itself will throw.

## The other styles

```dart title="lib/report_service.dart"
@Secured(['REPORT_WRITE'])
Future<void> publish(String id) async { ... }

@RolesAllowed(['ADMIN', 'AUDITOR'])
Future<AuditSummary> summary() async { ... }
```

- `@Secured([...])` requires one of the exact authority strings.
- `@RolesAllowed([...])` is the JSR-250 form and receives role names.

They are less expressive than `@PreAuthorize`, but they are standard and readable. Enable the matching style or the annotation is ignored.

## How it fails

| Symptom | Cause | Fix |
| --- | --- | --- |
| The check never runs | No proxy: final class, self-invocation, or stale build | Make the class proxyable, call it from another pod, run `jl build` |
| A valid admin gets 403 | `hasAuthority('ADMIN')` used instead of `hasRole('ADMIN')` | Use the right check |
| `@Secured` is ignored | `securedEnabled` is false | Enable it |
| `@RolesAllowed` is ignored | `jsr250Enabled` is false | Enable it |
| Expression throws | Wrong `#name` or a null `returnObject` | Match the parameter names and guard null |
| Works in tests, fails in production | Different authorities or a different principal | Assert the granted authorities |

## Test both outcomes

A method-security test that only checks the happy path proves little. Assert the denial too: no token gives 401, and a token with the wrong authority gives 403.

```dart title="test/report_api_test.dart"
final request = await client.getUrl(uri.resolve('/api/reports/rep_1'));
final response = await request.close();

expect(response.statusCode, 403);
```

For the web-level rules that run before this layer, see [Authorization](./authorization.md). For the principal and authorities, see [Authentication](./authentication.md).
