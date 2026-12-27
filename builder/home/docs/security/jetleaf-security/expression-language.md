---
title: The security expression language
description: Every root, function, operator and extension point of the expression engine used by URL and method rules.
---

# The security expression language

Jetleaf security rules can be written as text: `access("...")` on a URL rule,
`@PreAuthorize("...")` or `@PostAuthorize("...")` on a method. That text is read
by `SecurityExpressionParser`, which evaluates it against a
`SecurityExpressionContext` and returns `true` to grant access.

The language borrows Dart's surface syntax for literals, operators and lists,
but it is not Dart. It has its own grammar, its own roots and a fixed function
set. There are no method calls, no closures, no assignment, no string
interpolation and no `?.`. A dotted path only reads a property, and only a
property the engine knows how to resolve.

Two rules explain most surprises:

- An unknown name is an error, not a string. Writing `admin == 'admin'` throws
  unless `admin` is a method argument.
- A value the engine cannot resolve never grants access. Comparisons with it are
  `false`, even when both sides are missing, so `#owner == authentication.name`
  cannot pass because both resolved to nothing.

## Where expressions are evaluated

The same parser serves two layers. At the URL layer,
`ExpressionAuthorizationManager<RequestAuthorizationContext>` is created by the
`access(...)` terminal of the `HttpSecurity` DSL. At the method layer,
`PreAuthorizeAuthorizationManager`, `PostAuthorizeAuthorizationManager` and
`MethodSecurityExpressionAuthorizationManager` evaluate the annotations. Each
one builds a `SecurityExpressionContext` and calls `evaluate`.

```dart title="lib/web_security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class WebSecurityConfig {
  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..authorizeHttpRequests((auth) => auth
          .requestMatcher('/api/reports/**')
          .access("hasRole('REPORTER') and request.method == 'GET'")
          .anyRequest()
          .denyAll()))
      .build();
}
```

`access` stores the expression on an `ExpressionAuthorizationManager`, and the
manager evaluates it per request with the request, its URI template variables
and the current authentication in the context.

The method layer adds roots that only exist around an invocation, such as
`returnObject`, `target` and `filterObject`:

```dart title="lib/report_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

@Service()
class ReportService {
  @PreAuthorize("hasAuthority('reports:read')")
  Future<Map<String, Object?>> read(String id) async =>
      {'id': id, 'ownerId': 'alice'};

  @PostAuthorize("returnObject == null or returnObject.ownerId == authentication.name")
  Future<Map<String, Object?>> loadOwn(String id) async =>
      {'id': id, 'ownerId': 'alice'};
}
```

The expression is evaluated against the proxy invocation, not inside the method
body. A denied decision stops a pre-check before the body runs and raises an
access-denied error after a post-check.

## Roots and variables

A root is a name the engine resolves without a receiver. The available roots are
fixed; anything else must come from the arguments map.

| Written as | Resolves to | When absent |
| --- | --- | --- |
| `authentication` | The current `Authentication` | Unresolved |
| `principal` | `authentication.principal` | Unresolved |
| `returnObject` | The method result | `null` |
| `request` | The `SecurityRequest` of a URL rule | Unresolved |
| `#name` | `arguments['name']` | Unresolved |
| `name` | `arguments['name']` | `ParserException` |
| `@name` | `pods['name']` | `ParserException` |
| `T(Type)` | A `SecurityExpressionType` | Never absent |

### authentication and principal

`authentication` exposes the token's state as properties: `name`, `principal`,
`credentials`, `details`, `authorities`, and both `isAuthenticated` and
`authenticated`. `principal` is shorthand for `authentication.principal`; when
there is no authentication it is unresolved rather than `null`.

```dart title="lib/report_service.dart"
@Service()
class ReportService {
  @PreAuthorize("authentication.name == #owner or principal.username == #owner")
  Future<void> close(String owner) async { ... }
}
```

`authentication.name` is the authenticated name, and `principal.username` reads
a field on the principal object through property resolution. The `authorities`
property is a `List<String>` of authority names, so it works with `in`:

```dart
@PreAuthorize("'ROLE_AUDITOR' in authentication.authorities")
```

### #parameter and bare parameter

Both forms read the named method arguments. `#owner` is explicit; `owner` is the
same lookup without the marker. The difference is what happens on a miss:
`#owner` yields an unresolved value, while a bare `owner` throws
`ParserException: Unknown identifier`. `#this` is the current element inside
selection or projection, and in method security `target` and `this` are bound to
the object the method was invoked on.

```dart title="lib/document_service.dart"
@Service()
class DocumentService {
  @PreFilter("filterObject.ownerId == authentication.name")
  Future<void> archiveAll(List<Map<String, Object?>> documents) async { ... }

  @PreAuthorize("#owner == owner")
  Future<void> rename(String owner, String title) async { ... }
}
```

In `rename`, `#owner` and `owner` read the same argument, so the expression is
always true when the argument exists. In `archiveAll`, `filterObject` is the
current element being filtered and is also reachable as `#filterObject`.

A bare name that is not an argument is a mistake, and the engine reports it
instead of silently comparing against a string:

```dart
@PreAuthorize("admin == 'admin'") // ParserException: Unknown identifier "admin"
```

### returnObject

`returnObject` carries the method result. It is only meaningful in a
post-authorization rule; in a pre-authorization rule it is `null`. A property
path through a null or unresolved value becomes unresolved, so a null result
denies instead of throwing:

```dart
@PostAuthorize("returnObject.ownerId == authentication.name")
```

With a `null` result, `returnObject.ownerId` is unresolved and the comparison is
`false`. Write `returnObject == null or returnObject.ownerId == ...` when a
missing result should be allowed.

## Functions

Functions are the boolean terminals of the language. Names are case-sensitive.

| Function | Arguments | Grants when |
| --- | --- | --- |
| `permitAll()` | 0 | Always |
| `denyAll()` | 0 | Never |
| `isAuthenticated()` | 0 | The token is authenticated and not anonymous |
| `isAnonymous()` | 0 | The trust resolver classifies the token as anonymous |
| `isFullyAuthenticated()` | 0 | The token is neither anonymous nor remember-me |
| `isRememberMe()` | 0 | The token was restored from a remember-me session |
| `hasRole(role)` | 1 | The principal holds the role authority |
| `hasAnyRole(roles...)` | 0 or more | Any listed role is held |
| `hasAuthority(authority)` | 1 | The exact authority string is held |
| `hasAnyAuthority(authorities...)` | 0 or more | Any listed authority is held |
| `hasPermission(target, permission)` | 2 | The configured evaluator allows it |
| `hasIpAddress(range)` | 1 | The request origin matches an address or CIDR block |

`permitAll`, `denyAll`, `isAuthenticated`, `isAnonymous`, `isFullyAuthenticated`
and `isRememberMe` may be written without parentheses. The others require them.

### hasRole, hasAnyRole, hasAuthority, hasAnyAuthority

A role is a naming convention over an authority, not a different kind of grant.
`hasRole('ADMIN')` checks the authority `ROLE_ADMIN`; `hasAuthority('ADMIN')`
checks the literal string `ADMIN` and will not match `ROLE_ADMIN`. The parser's
`rolePrefix` controls the prefix and defaults to `ROLE_`; a name that already
starts with the prefix is left unchanged.

`hasAnyRole` and `hasAnyAuthority` accept either one list or several arguments,
because every iterable argument is flattened. Both deny when the authentication
is absent or not authenticated, and an empty list matches nothing. All four
checks expand the granted authorities through the context's `RoleHierarchy`
before comparing.

```dart title="lib/report_service.dart"
@Service()
class ReportService {
  @PreAuthorize("hasRole('ADMIN') or hasAnyRole(['MODERATOR', 'SUPPORT'])")
  Future<void> moderate() async { ... }

  @PreAuthorize("hasAuthority('reports:write') and hasAnyAuthority('reports:read', 'reports:export')")
  Future<void> publish() async { ... }
}
```

The difference matters in practice: `hasAuthority('ADMIN')` denies a user who
holds `ROLE_ADMIN`, while `hasRole('ADMIN')` grants it. See
[Access control models](../concepts/access-control-models.md) for the wider
role, authority and permission distinction.

### hasPermission

`hasPermission(target, 'permission')` delegates to the context's
`PermissionEvaluator`. The default is `DenyAllPermissionEvaluator`, so the check
denies until you install an evaluator. An unresolved target, or an unresolved or
`null` permission, denies without calling the evaluator; a permission that is
neither a string nor null is an error. The evaluator is covered under
[Custom functions and PermissionEvaluator](#custom-functions-and-permissionevaluator).

### isAuthenticated and isAnonymous

`isAuthenticated()` is true only for a non-null, authenticated, non-anonymous
token. `isAnonymous()` asks the `AuthenticationTrustResolver` instead, so the two
are not exact negations when a remember-me token is involved. Use
`isFullyAuthenticated()` when a remember-me session is not enough.

```dart
@PreAuthorize("isAuthenticated() and isFullyAuthenticated()")
@PreAuthorize("isAnonymous()") // only useful on a route open to anonymous callers
```

### permitAll and denyAll

`permitAll()` and `denyAll()` are constants. They are useful as the explicit
ends of a rule, and because `and`, `or`, the ternary and Elvis evaluate lazily,
`permitAll() or unknownFn()` returns `true` without ever evaluating the unknown
function.

```dart
@PreAuthorize("permitAll")
@PreAuthorize("denyAll()")
```

## Operators and precedence

From loosest to tightest binding:

| Level | Operators |
| --- | --- |
| 1 | Ternary `? :`, Elvis `?:` |
| 2 | Logical OR (`or`) |
| 3 | Logical AND (`and`) |
| 4 | `==`, `!=`, `<`, `>`, `<=`, `>=`, `in`, `matches`, `between` |
| 5 | `+`, `-` |
| 6 | `*`, `/`, `%` |
| 7 | Unary `!`, `not`, `-`, `+` |
| 8 | Property `a.b`, selection `a.?[...]`, projection `a.![...]` |
| 9 | Literals, `#arg`, `@pod`, `T(Type)`, calls, lists, parentheses |

`and` binds tighter than `or`, and unary `!` binds tighter than a comparison, so
`!#flag == 0` means `(!#flag) == 0`.

```dart
@PreAuthorize("hasRole('ADMIN') or #owner == authentication.name and isAuthenticated()")
```

That parses as `hasRole('ADMIN') or ((#owner == authentication.name) and
isAuthenticated())`. Add parentheses when the reader should not have to remember
the table.

The keywords `and`, `or`, `not`, `in`, `matches` and `between` are
case-insensitive, and `&&` and `||` are the symbolic forms of `and` and `or`.
`true`, `false` and `null` are lowercase literals.

## Literals, lists and comparisons

Literals are booleans, `null`, single- or double-quoted strings with backslash
escapes, and integer or decimal numbers. A list is written `[a, b, c]` and may
hold any expression, including nested lists.

`==` and `!=` compare lists element by element and maps key by key, recursively.
Other values use Dart equality.

```dart
@PreAuthorize("#status in ['OPEN', 'REVIEW'] and #score >= 10 and #tags == ['finance', 'audit']")
```

`<`, `>`, `<=` and `>=` compare numbers, strings and other `Comparable` values.
When either side is `null`, or the two are not comparable, the result is `false`
rather than an error. That is a denial, not a pass.

Arithmetic operates on numbers, and `+` concatenates when either side is a
string. An operation on incompatible types is an error:

```dart
@PreAuthorize("'abc' - 1 > 0") // ParserException: cannot be applied to String and int
```

## in, matches, between, ternary and elvis

- `a in b` asks whether `b` contains `a`. For a string `b` it is a substring
  test, for a map it is a key test, and for an iterable it is membership.
- `a matches b` compiles `b` as a regular expression and tests `a`. Non-string
  values are converted with `toString`. An invalid pattern is a `ParserException`.
- `a between [low, high]` is an inclusive range. The right side must be an
  iterable of exactly two elements, otherwise the result is `false`.
- `condition ? a : b` evaluates only the selected branch.
- `a ?: b` returns `a` unless it is `null` or unresolved, in which case it
  returns `b`.

```dart
@PreAuthorize("#code matches '^rep_[0-9]+\$' and #age between [18, 65]")
@PreAuthorize("(#owner ?: authentication.name) == 'alice'")
@PreAuthorize("#admin ? hasAuthority('reports:admin') : #owner == authentication.name")
```

Because `?:` is the loosest operator, parenthesize it before comparing:
`#owner ?: 'guest' == authentication.name` means `#owner ?: ('guest' ==
authentication.name)`, not what it looks like.

An invalid regular expression fails the whole check:

```dart
@PreAuthorize("#code matches '['") // ParserException: Invalid regular expression
```

## Pod references (@pod) and type references (T(Type))

`@name` reads a named object from `SecurityExpressionContext.pods`. Pods are how
application objects reach an expression without becoming method arguments. A
missing name throws; it never becomes `null`.

```dart title="lib/expression_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Configuration()
class ExpressionConfiguration {
  @Pod()
  SecurityExpressionParser securityExpressionParser() =>
      const SecurityExpressionParser();
}

@Service()
class ReportExpressionEvaluator {
  ReportExpressionEvaluator(this._parser);

  final SecurityExpressionParser _parser;

  bool isStrict(Map<String, Object?> policy) => _parser.evaluate(
        "@policy.mode == 'strict'",
        SecurityExpressionContext(
          authentication: SecurityContextHolder.obtainContext().authentication,
          pods: {'policy': policy},
        ),
      );
}
```

`@policy.mode` reads `mode` through property resolution. Pods are values, not
namespaces: `@policy.mode` is a property path, while `@policy.mode()` would be a
method call and is not part of the language.

`T(Type)` produces an opaque `SecurityExpressionType` carrying the written name.
Its only built-in member is `name`:

```dart
@PreAuthorize("T(com.example.Report).name == 'com.example.Report'")
```

Any other member of a type needs a registered property resolver. `T(...)` is not
a constructor call and does not load or instantiate the type.

## Selection and projection

Selection filters a collection and projection maps it. Both bind the current
element to `#this`.

- `a.?[filter]` keeps elements where the filter is exactly `true`. On a map it
  keeps matching entries and returns a map; on an iterable it returns a list.
- `a.![value]` maps each element to `value` and returns a list. For a map it
  projects the values. Unresolved results are dropped; `null` results are kept.

```dart
@PreAuthorize("#documents.?[#this.ownerId == authentication.name] != []")
@PreAuthorize("'alice' in #users.![#this.name]")
```

The first expression grants when at least one document belongs to the caller.
The second projects user names and asks whether `alice` is among them.

A filter that returns a non-boolean does not select the element; it does
not throw. Using selection on something that is not a collection does throw:

```dart
@PreAuthorize("#owner.?[#this != null] == []") // when #owner is a String: Selection requires a collection
```

Property access itself is forgiving: a path through `null` or an unresolved value
yields unresolved, which is why `returnObject.ownerId` on a null result denies
rather than fails.

## Property resolvers

When a dotted path targets an ordinary object, the engine asks
`SecurityExpressionPropertyResolvers` in this order: a map key, each registered
resolver in registration order, then a reflected field. A resolver returns the
value it recognizes, or the `NOT_RESOLVED` sentinel to defer to the next one.
Returning `null` is a real answer and stops the chain.

Implement `SecurityExpressionPropertyResolver` when the default field lookup
cannot answer, for example to expose a computed value or a private field:

```dart title="lib/report_property_resolver.dart"
import 'package:jetleaf_security/authorization.dart';

// Your own domain type, not part of Jetleaf.
final class Report {
  const Report({required this.ownerId});
  final String ownerId;
}

final class ReportPropertyResolver implements SecurityExpressionPropertyResolver {
  const ReportPropertyResolver();

  @override
  Object? resolve(Object target, String property) {
    if (target is Report && property == 'ownerId') {
      return target.ownerId;
    }
    return SecurityExpressionPropertyResolvers.NOT_RESOLVED;
  }
}
```

Register it once at startup. The registry is process-wide:

```dart title="lib/expression_configuration.dart"
@Configuration()
class ExpressionConfiguration {
  @Pod()
  SecurityExpressionPropertyResolver reportPropertyResolver() {
    const resolver = ReportPropertyResolver();
    SecurityExpressionPropertyResolvers.register(resolver);
    return resolver;
  }
}
```

With the resolver registered, `@PostAuthorize("returnObject.ownerId ==
authentication.name")` can read `ownerId` even when reflection metadata is not
available for `Report`. A property that no map key, resolver or field can answer
is unresolved, not an error; a comparison with it is `false`.

## Custom functions and PermissionEvaluator

The function names are fixed. There is no registration API for adding
`canEdit(...)`-style functions to the parser; an unknown function throws
`ParserException`. Extend behavior through the seams that do exist:

- `PermissionEvaluator` decides `hasPermission(target, permission)`.
- `SecurityExpressionPropertyResolver` extends member access.
- `MethodSecurityExpressionHandler` changes how method rules are evaluated, and
  `SecurityExpressionParser(rolePrefix: ...)` changes role naming.
- `ExpressionAuthorizationManager`'s `contextFactory` supplies arguments,
  `returnObject`, pods, a hierarchy and an evaluator for URL rules.

A custom evaluator receives the authentication, the evaluated target and the
permission string. It must deny when authentication is missing and fail closed
on unknown targets or permissions:

```dart title="lib/owner_permission_evaluator.dart"
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';

final class OwnerPermissionEvaluator implements PermissionEvaluator {
  const OwnerPermissionEvaluator();

  @override
  bool hasPermission(Object? authentication, Object? target, String permission) {
    if (authentication is! Authentication) return false;
    if (target is! Map) return false;
    return permission == 'read' && target['ownerId'] == authentication.obtainName();
  }
}
```

Wire it into the manager that evaluates the rule:

```dart title="lib/report_permission_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Configuration()
class ReportPermissionConfiguration {
  @Pod()
  PostAuthorizeAuthorizationManager reportRead() =>
      PostAuthorizeAuthorizationManager(
        "hasPermission(#report, 'read')",
        permissionEvaluator: const OwnerPermissionEvaluator(),
      );
}
```

Without an evaluator, the same expression uses `DenyAllPermissionEvaluator` and
always denies.

## Parse and evaluation errors

Most mistakes are `ParserException`s, thrown by the shared parser in
`jetleaf_core`. A malformed expression is not an `AccessDeniedException`: the
security handlers do not translate it into a `403`, it propagates as an error.
See [Security exceptions](./exceptions.md) for that split.

| Error | Example | Detected |
| --- | --- | --- |
| Empty expression | `""` | Parse |
| Unbalanced brackets | `(hasRole('A')` | Parse |
| Trailing tokens | `true false` | Parse |
| Unterminated string | `'abc` | Tokenize |
| Single `=`, `&` or pipe | `#a = 1` | Tokenize |
| Unknown identifier | `admin == 'admin'` | Evaluate |
| Unknown function | `unknownFn()` | Evaluate |
| Wrong arity | `hasRole()` | Evaluate |
| Unknown pod | `@missing` | Evaluate |
| Non-boolean operand | `1 && true` | Evaluate |
| Invalid regular expression | `#code matches '['` | Evaluate |
| Division by zero | `#a / 0 == 0` | Evaluate |
| Non-boolean result | `@flag` where the pod is an int | Evaluate |

```dart
@PreAuthorize("hasRole()")        // ParserException: hasRole expects 1 argument(s), got 0
@PreAuthorize("unknownFn()")      // ParserException: Unknown security expression function
@PreAuthorize("admin == 'admin'") // ParserException: Unknown identifier
@PreAuthorize("@missing")         // ParserException: Unknown pod "@missing"
```

A well-formed expression that merely cannot resolve a value does not throw. It
denies:

```dart
@PreAuthorize("#missing == authentication.name") // false, no exception
```

Keep the two outcomes apart when debugging. A thrown `ParserException` means the
rule text or an operand type is wrong. A silent denial means the rule ran but a
name, property, role or authority did not match.

For the managers that run these rules, see
[Authorization managers and decisions](./authorization-managers.md). For where
the identity and authorities come from, see
[Security context and SecurityContextHolder](./security-context.md) and
[Users, authorities and user services](./users-and-authorities.md).
