---
title: Security annotations reference
description: Every security annotation with its target, fields, defaults and the switch that enables it.
---

# Security annotations reference

This page lists every security annotation in `jetleaf_security` and
`jetleaf_web_security`: what it targets, the fields it declares, their
defaults, and the switch that enables it. Use it as a lookup. The
[method security](../method-security.md) and [authorization](../authorization.md)
guides explain when to reach for one.

All annotations extend `ReflectableAnnotation` and two are equal when the
properties listed in their `equalizedProperties()` are equal. That detail
matters for `EnableMethodSecurity`, whose equality covers every switch.

## Enablement annotations

Enablement annotations target classes. `@EnableMethodSecurity` is read by the
method-security post-processor before pods are instantiated.
`@EnableWebSecurity` marks a web security configuration class.

| Annotation | Exported by | Target | Constructor |
| --- | --- | --- | --- |
| `EnableMethodSecurity` | `jetleaf_security` | class | all named, all optional |
| `EnableWebSecurity` | `jetleaf_web_security` | class | `debug` named, optional |

`EnableMethodSecurity` has five named `bool` switches. Its no-argument form is
`const EnableMethodSecurity()` and sets `prePostEnabled: true`,
`securedEnabled: false`, `jsr250Enabled: false`, `filterEnabled: true` and
`authorizeReturnObjectEnabled: true`.

`EnableWebSecurity` has one field, `debug`, which defaults to `false`. The
[web security annotations](../jetleaf-web-security/web-annotations.md) page
covers where the web annotation is read.

```dart title="lib/security/method_security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

@Configuration()
@EnableMethodSecurity(securedEnabled: true, jsr250Enabled: true)
class MethodSecurityConfig {}
```

## Method guard annotations

Method guards target methods and classes. On a class they apply to every
method, subject to the annotation's own rule. Every guard requires an
`@EnableMethodSecurity` declaration and at least one switch.

| Annotation | Target | Constructor | Field | Switch |
| --- | --- | --- | --- | --- |
| `PreAuthorize` | method, class | `PreAuthorize(value)` | `value` | `prePostEnabled` |
| `PostAuthorize` | method, class | `PostAuthorize(value)` | `value` | `prePostEnabled` |
| `PreFilter` | method, class | `PreFilter(value, {filterTarget})` | `value`, `filterTarget` | `prePostEnabled` and `filterEnabled` |
| `PostFilter` | method, class | `PostFilter(value)` | `value` | `prePostEnabled` and `filterEnabled` |
| `Secured` | method, class | `Secured(value)` | `value` | `securedEnabled` |
| `RolesAllowed` | method, class | `RolesAllowed(value)` | `value` | `jsr250Enabled` |
| `AuthorizeReturnObject` | method, class | `AuthorizeReturnObject(value)` | `value` | `authorizeReturnObjectEnabled` |

The `value` of every guard is positional and required. `filterTarget` is the
only named guard field, and it is optional.

- `PreAuthorize` runs before the body. A false result throws
  `AccessDeniedException` and the method never runs.
- `PostAuthorize` runs after a normal return and binds `returnObject`. A throw
  inside the method skips it.
- `PreFilter` evaluates once per element with `filterObject` bound. When
  `filterTarget` is omitted, every collection argument is filtered. Arguments
  are immutable in the interceptor pipeline, so a rejected element denies the
  whole call instead of being dropped.
- `PostFilter` evaluates once per element of the result with `filterObject` and
  `returnObject` bound. Mutable `List`, `Set` and `Map` results are filtered in
  place.
- `Secured` grants access when at least one authority matches verbatim. An empty
  list grants access to nobody.
- `RolesAllowed` also grants on one match, but prefixes each entry with
  `ROLE_` when the prefix is absent. `ADMIN` and `ROLE_ADMIN` are equivalent
  here.
- `AuthorizeReturnObject` checks the returned object after invocation. It does
  not wrap the object, so later calls on it are not intercepted.

:::caution
Guards only run on methods the proxy intercepts. A synchronous, non-void
method is forwarded to the delegate, and a `final` class is not proxied at all.
See [how method security is intercepted](../jetleaf-security/method-security-interception.md).
:::

## Argument annotations

Argument annotations target parameters only. They bind or rename a parameter
for the security expression language; they do not decide access on their own.

| Annotation | Target | Constructor | Field | Purpose |
| --- | --- | --- | --- | --- |
| `SecurityParameter` | parameter | `SecurityParameter([value])` | `value` | Renames the parameter in expressions |
| `AuthenticationPrincipal` | parameter | `AuthenticationPrincipal({expression})` | `expression` | Binds the authenticated principal |
| `CurrentSecurityContext` | parameter | `CurrentSecurityContext({expression})` | `expression` | Binds the current security context |

- `SecurityParameter` takes an optional positional name. With no argument,
  `value` is `null` and the source parameter name is kept. Parameter names are
  already bound as `#name`, so this is only for a different,
  expression-friendly name.
- `AuthenticationPrincipal` binds the principal. If the parameter type is
  `Authentication` or a subtype, the whole authentication token is bound
  instead. Its optional `expression` is a property path resolved against the
  principal, such as `organization.id`.
- `CurrentSecurityContext` binds the `SecurityContext` of the current zone. Its
  optional `expression` is resolved against the context, such as
  `authentication` or `authentication.principal`.

For both expression fields, an unresolvable path segment is an error, not a
silent `null`.

## Field-by-field tables

Every field, its type, whether it is required, and its default. "Positional"
means passed as the first argument; "named" means passed as `name:`.

### Enablement

| Annotation | Field | Type | Required | Default | Meaning |
| --- | --- | --- | --- | --- | --- |
| `EnableMethodSecurity` | `prePostEnabled` | `bool` | no | `true` | Enables `@PreAuthorize` and `@PostAuthorize`; also required by the filters |
| `EnableMethodSecurity` | `securedEnabled` | `bool` | no | `false` | Enables `@Secured` |
| `EnableMethodSecurity` | `jsr250Enabled` | `bool` | no | `false` | Enables `@RolesAllowed` |
| `EnableMethodSecurity` | `filterEnabled` | `bool` | no | `true` | Enables `@PreFilter` and `@PostFilter`, together with `prePostEnabled` |
| `EnableMethodSecurity` | `authorizeReturnObjectEnabled` | `bool` | no | `true` | Enables `@AuthorizeReturnObject` |
| `EnableWebSecurity` | `debug` | `bool` | no | `false` | Verbose filter-chain diagnostics flag; also used for equality |

`EnableMethodSecurity` also accepts every field as a named constructor
argument; `EnableWebSecurity` accepts only `debug`.

### Guards

| Annotation | Field | Type | Required | Default | Meaning |
| --- | --- | --- | --- | --- | --- |
| `PreAuthorize` | `value` | `String` | yes, positional | none | Expression evaluated before invocation |
| `PostAuthorize` | `value` | `String` | yes, positional | none | Expression evaluated after a normal return |
| `PreFilter` | `value` | `String` | yes, positional | none | Per-element expression; `filterObject` is the element |
| `PreFilter` | `filterTarget` | `String?` | no, named | `null` (all collections) | Parameter to filter |
| `PostFilter` | `value` | `String` | yes, positional | none | Per-element expression over the result |
| `Secured` | `value` | `List<String>` | yes, positional | none | Authorities; any match grants access |
| `RolesAllowed` | `value` | `List<String>` | yes, positional | none | Roles; `ROLE_` is added when absent |
| `AuthorizeReturnObject` | `value` | `String` | yes, positional | none | Expression evaluated against the returned object |

### Arguments

| Annotation | Field | Type | Required | Default | Meaning |
| --- | --- | --- | --- | --- | --- |
| `SecurityParameter` | `value` | `String?` | no, positional | `null` (source name) | Expression name for the parameter |
| `AuthenticationPrincipal` | `expression` | `String?` | no, named | `null` (whole principal) | Property path resolved against the principal |
| `CurrentSecurityContext` | `expression` | `String?` | no, named | `null` (whole context) | Property path resolved against the context |

## Enablement matrix

Every method guard needs an `@EnableMethodSecurity` declaration on the entry
application or a pod definition type. A marked cell means that switch must be
`true` as well.

| Annotation | `prePostEnabled` | `securedEnabled` | `jsr250Enabled` | `filterEnabled` | `authorizeReturnObjectEnabled` |
| --- | --- | --- | --- | --- | --- |
| `PreAuthorize` | required | | | | |
| `PostAuthorize` | required | | | | |
| `PreFilter` | required | | | required | |
| `PostFilter` | required | | | required | |
| `Secured` | | required | | | |
| `RolesAllowed` | | | required | | |
| `AuthorizeReturnObject` | | | | | required |

Argument annotations have no column because no switch enables them directly.
They bind values for guards that are already enabled, and do nothing when no
guard runs.

`EnableWebSecurity` has no row either: it enables web security infrastructure,
not method guards. See [authorization rules](../jetleaf-web-security/authorization-rules.md)
for the web side.

```dart title="lib/document_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

/// Application types, not part of Jetleaf.
class Document {
  Document({required this.id, required this.owner});

  final String id;
  final String owner;
}

class Account {
  Account(this.username);

  final String username;
}

@Service()
@PreAuthorize("isAuthenticated()")
class DocumentService {
  DocumentService(this._documents);

  final List<Document> _documents;

  @PreAuthorize("hasAuthority('document:read')")
  Future<Document?> find(@SecurityParameter('docId') String id) async {
    for (final document in _documents) {
      if (document.id == id) return document;
    }
    return null;
  }

  @PostAuthorize(
    "returnObject == null or returnObject.owner == authentication.name",
  )
  Future<Document?> load(String id) async {
    for (final document in _documents) {
      if (document.id == id) return document;
    }
    return null;
  }

  @PreFilter(
    "filterObject.owner == authentication.name",
    filterTarget: 'documents',
  )
  Future<void> archiveAll(List<Document> documents) async {
    _documents.removeWhere(documents.contains);
  }

  @PostFilter("filterObject.owner == authentication.name")
  Future<List<Document>> owned() async => [..._documents];

  @Secured(['ROLE_AUDITOR', 'document:write'])
  Future<void> audit(String id) async {}

  @RolesAllowed(['ADMIN', 'AUDITOR'])
  Future<void> purge(String id) async {
    _documents.removeWhere((document) => document.id == id);
  }

  @AuthorizeReturnObject("returnObject.owner == authentication.name")
  Future<Document> open(String id) async =>
      _documents.firstWhere((document) => document.id == id);

  Future<void> reassign(
    @AuthenticationPrincipal Account account,
    @CurrentSecurityContext(expression: 'authentication')
    Authentication authentication,
    @SecurityParameter String target,
  ) async {}
}
```

The class-level `@PreAuthorize` applies to methods that do not declare their own
`@PreAuthorize`. `find` shows the optional positional `SecurityParameter` with a
name, and `reassign` shows it without one. `reassign` also shows the named
`expression` form of `CurrentSecurityContext` and a bare
`AuthenticationPrincipal`.

For the narrative version of each family, read
[method security annotations](../jetleaf-security/method-security-annotations.md)
and [web security annotations](../jetleaf-web-security/web-annotations.md). The
expression syntax itself is in
[expression language](../jetleaf-security/expression-language.md).
