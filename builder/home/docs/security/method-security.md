---
title: Method security
description: Protect service methods with annotations and generated proxies.
---

# Method security

With `@EnableMethodSecurity()` on the application class, annotate pod methods that need authorization:

```dart
@Service()
class ReportService {
  @PreAuthorize("hasRole('ADMIN')")
  Future<void> deleteReport(String id) async { ... }

  @PreAuthorize("hasAuthority('REPORT_READ') and #id.startsWith('rep_')")
  Future<Report> load(String id) async { ... }

  @PostAuthorize("returnObject.owner == authentication.name")
  Future<Report> loadOwn(String id) async { ... }

  @RolesAllowed(['ADMIN', 'AUDITOR'])
  Future<AuditSummary> summary() async { ... }

  @Secured(['REPORT_WRITE'])
  Future<void> publish(String id) async { ... }
}
```

- `@PreAuthorize(expression)` runs before the method. Expressions support `hasRole`, `hasAnyRole`, `hasAuthority`, `isAuthenticated`, `#parameterName`, `principal`, `authentication`, and boolean `and`/`or`/`not`.
- `@PostAuthorize(expression)` runs after the method and can read `returnObject`.
- `@Secured([...])` requires one of the exact authority strings; `@RolesAllowed([...])` receives role names.

Interception requires a generated proxy for the target class. Annotate the class with a pod stereotype, do not make it `final`, `sealed`, or `mixin class`, and rebuild with `jl build`.
