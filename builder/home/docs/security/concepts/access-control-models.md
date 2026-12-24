---
title: Access control models
description: ACLs, RBAC, ABAC and ReBAC, and where each policy belongs in an application.
---

# Access control models

Access control decides whether a principal may perform an action on a
resource. The models on this page differ in what they use to make that
decision: a role, an entry attached to the object, an attribute of the request,
or a relationship between objects. None of them is complete on its own, and
most applications combine two or three.

The question to keep in view is not which model is best. It is which model can
answer a given question correctly, at the layer where the question is asked. A
URL rule can tell you that a request arrived from an authenticated user. Only
an object-level check can tell you that the order in the path belongs to that
user.

## Roles, authorities and permissions

Three words that get used interchangeably and should not be:

| Term | What it names | Example | Who assigns it |
| --- | --- | --- | --- |
| Role | A responsibility or job function | `ADMIN`, `EDITOR`, `SUPPORT` | An administrator, a directory, a tenant |
| Authority | Any granted permission string on a principal | `ROLE_ADMIN`, `invoice:read` | Whatever issued the credential |
| Permission | What one action on one resource requires | `invoice:read`, `order:42:refund` | The resource's owner or policy |

The difference between a role and an authority is one of kind, not of naming.
A role is a concept in your domain model: a support engineer holds the SUPPORT
role. An authority is a string in the authenticated identity: the token or
session says `ROLE_SUPPORT`. Roles are usually *expressed* as authorities by
prefixing them, which is why the two get conflated. But an authority can come
from anywhere: a role, an OAuth scope, a group membership, a direct grant, or
a computed attribute. Not every authority is a role.

The string formats are conventions your application owns. A common one is:

- `hasRole('ADMIN')` matches the authority `ROLE_ADMIN`.
- `hasAuthority('ROLE_ADMIN')` matches the same string exactly.
- `hasAuthority('ADMIN')` matches nothing unless you literally grant `ADMIN`.

Nothing in the runtime parses `resource:action`. If you encode identifiers into
authority strings, such as `order:42:refund`, you own the parsing, and you must
validate those identifiers as strictly as you validate a path parameter.

A permission is the smallest unit an action needs. Roles are bundles of
permissions; authorities are how the bundle reaches the request. When you check
a role, you ask "is this person an editor?" When you check a permission, you ask
"may this person edit this post?" The second question is the one the resource
cares about, and it is the one a role can only approximate.

The bundle itself is best written down as a policy matrix:

| Action | READER | AUTHOR | EDITOR | ADMIN |
| --- | --- | --- | --- | --- |
| View a post | Allow | Allow | Allow | Allow |
| Create a post | Deny | Allow | Allow | Allow |
| Edit own post | Deny | Allow | Allow | Allow |
| Edit any post | Deny | Deny | Allow | Allow |
| Delete a post | Deny | Deny | Deny | Allow |

Each column is a role, each row is a permission, and the cell is the decision.
The matrix is the source of truth: a role is exactly the set of allows in its
column, and a rule that disagrees with a cell is a bug in one of them. Keep the
matrix next to the code that assigns roles, and test it as data rather than as
scattered string comparisons.

Jetleaf keeps the three ideas apart in its types.
`AuthorityAuthorizationManager` matches an authority string exactly, its
`hasRole` factory normalizes a bare name to `ROLE_`, and
`AuthenticatedAuthorizationManager` answers only whether a principal is signed
in. Every rule implements `AuthorizationManager<T>` and returns an
`AuthorizationDecision`, which is granted, denied or abstained. Combine rules
with `AuthorizationManagers.anyOf` or `allOf`.

```dart title="lib/posts/post_access_policy.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class PostAccessPolicy {
  PostAccessPolicy(this._roles);

  final RoleHierarchy _roles;

  late final AuthorizationManager<Object?> _canEdit =
      AuthorizationManagers.anyOf<Object?>([
    AuthorityAuthorizationManager<Object?>('post:edit:any'),
    AuthorityAuthorizationManager<Object?>.hasRole(
      'EDITOR',
      roleHierarchy: _roles,
    ),
  ]);

  AuthorizationDecision canEdit(Authentication? user) =>
      _canEdit.check(() => user, null);
}
```

The `RoleHierarchy` is a pod, wired in the next section. `anyOf` stops at the
first grant, so a holder of `post:edit:any` never evaluates the role rule.

## Role hierarchy

Roles are rarely flat. A support lead can do everything an agent can, and an
administrator can do everything a lead can. A hierarchy encodes that:

```mermaid
graph TD
  ADMIN[ROLE_ADMIN] --> EDITOR[ROLE_EDITOR]
  EDITOR --> AUTHOR[ROLE_AUTHOR]
  AUTHOR --> READER[ROLE_READER]
```

Each role inherits the authorities of the roles below it, so an administrator
also holds `ROLE_EDITOR`, `ROLE_AUTHOR` and `ROLE_READER`.

With that hierarchy, `hasRole('READER')` is satisfied by every principal in the
diagram, and `hasRole('AUTHOR')` is satisfied by authors, editors and
administrators. Without the hierarchy, an administrator who holds only
`ROLE_ADMIN` fails `hasRole('AUTHOR')`. That is the entire effect: a hierarchy
decouples "what you are" from "what you can do", at the cost that a check named
after the narrowest role silently admits everyone above it.

The hierarchy also changes which rule wins when rules are ordered:

- If your chain is first-match-wins and an allow for `READER` appears before a
  deny for `ADMIN` on `/admin/**`, an administrator never reaches the deny.
- If deny rules are evaluated first, a deny written against `READER` denies
  administrators too, because they are readers.

Write deny rules against the specific capability, not against an inherited
role name, or accept that the hierarchy applies to both allows and denies.

Two more properties matter. A hierarchy can be a graph rather than a tree when
a role has two parents (a billing administrator is both an administrator and a
finance user), and every traversal then needs cycle detection, usually by
rejecting cycles at startup. And a hierarchy never grants data access by
itself: `ROLE_ADMIN` does not imply "may read every customer's invoice" unless
you also write that rule. When you do write it, the hierarchy has become the
authorization policy for the whole system and deserves the same review as one.

Jetleaf implements the hierarchy as `RoleHierarchy`. You register it on a chain
with `HttpSecurity.roleHierarchy`, or pass it to
`AuthorityAuthorizationManager.hasRole(..., roleHierarchy: ...)` and the
expression managers so role checks expand before they compare.

```dart title="lib/security/role_hierarchy_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class RoleHierarchyConfig {
  @Pod()
  RoleHierarchy roleHierarchy() => RoleHierarchy(
        'ROLE_ADMIN > ROLE_EDITOR > ROLE_AUTHOR > ROLE_READER',
      );

  @Pod()
  SecurityFilterChain apiChain(RoleHierarchy hierarchy) => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..roleHierarchy(hierarchy)
        ..authorizeHttpRequests((auth) => auth
            .requestMatcher('/api/admin/**').hasRole('ADMIN')
            .anyRequest().authenticated()))
      .build();
}
```

The same `RoleHierarchy` pod is injected into `PostAccessPolicy`, so the chain
and the programmatic rule expand roles identically.

## ACLs and object-level permission

An access control list attaches permissions to a specific object instead of to
a principal's job title:

| Field | Example | Meaning |
| --- | --- | --- |
| Subject | `user:alice`, `group:eng`, `role:SUPPORT` | Who the entry applies to |
| Object | `document:42` | What is protected |
| Action | `read`, `write`, `share` | What the entry permits or forbids |
| Effect | `allow`, `deny` | Whether the entry grants or blocks |
| Inherited from | `folder:7` | Optional container the entry comes from |

The rules that make an ACL predictable:

1. **Default deny.** No matching entry means no access.
2. **Explicit deny wins.** If a subject matches a deny and an allow, the deny
   decides.
3. **Inheritance is explicit.** A document in a folder inherits the folder's
   entries only when the check walks the parent chain, and the chain must be
   bounded.
4. **Groups expand.** A `group:eng` entry applies to members, and membership
   can change after the entry was written.

Jetleaf implements this model with `Acl` (one object's entries, owner and
optional parent), `AclEntry` (a SID, a `Permission` and a grant or deny),
`AclService` for reads and writes, `AclAdminService` for grant and revoke
intent, and `AclPermissionEvaluator` for the decision itself. The evaluator
applies rules 1 and 2 and falls back to the owner when no entry matches.

Register the pieces as pods so every consumer shares one ACL store:

```dart title="lib/invoices/invoice_acl_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Configuration()
class InvoiceAclConfig {
  @Pod()
  AclService aclService() => InMemoryAclService();

  @Pod()
  AclAdminService aclAdminService(AclService acls) =>
      DefaultAclAdminService(aclService: acls);

  @Pod()
  AclPermissionEvaluator aclPermissionEvaluator(AclService acls) =>
      AclPermissionEvaluator(aclService: acls);

  @Pod()
  AclAuthorizationCheck aclAuthorizationCheck(
    AclPermissionEvaluator evaluator,
  ) =>
      AclAuthorizationCheck(evaluator);
}
```

A service then grants and checks permissions through constructor injection:

```dart title="lib/invoices/invoice_sharing.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class InvoiceSharing {
  InvoiceSharing(this._acls, this._admin, this._evaluator);

  final AclService _acls;
  final AclAdminService _admin;
  final AclPermissionEvaluator _evaluator;

  static const _invoice = SimpleObjectIdentity(
    type: 'invoice',
    identifier: 42,
  );

  void shareWithAuditors() {
    if (_acls.findAcl(_invoice) == null) {
      _acls.createAcl(_invoice, const PrincipalSid('finance'));
    }
    _admin.grant(
      _invoice,
      const AuthoritySid('ROLE_AUDITOR'),
      const BasicPermission('approve'),
      auditSuccess: true,
    );
  }

  bool mayRead(Authentication user) =>
      _evaluator.hasPermission(user, _invoice, 'read');
}
```

ACLs are precise, and they are how sharing works: "alice may read this one
document" is not a statement about alice's role. They are also expensive. Every
object needs rows, every read needs a lookup, and listing "the documents alice
can read" becomes a join or a fan-out. That listing problem is what pushes
large systems toward relationship-based models.

### IDOR: the check that is missing

An insecure direct object reference is the failure where a handler takes an
identifier from the request, loads the object, and returns it without asking
whether the caller is allowed to have it. The URL rule passes, because the URL
is in the authenticated area. The object is not checked at all.

```dart title="lib/orders/order_controller.dart"
import 'package:jetleaf_web/jetleaf_web.dart';

// OrderService and Order are page-local; only the annotations are Jetleaf.
@RestController('/orders')
class OrderController {
  OrderController(this._orders);

  final OrderService _orders;

  @GetMapping(path: '/{id}')
  Future<Map<String, Object?>> getOrder(
    @PathVariable(value: 'id') String id,
  ) async {
    final order = await _orders.findById(id);
    // Vulnerable: any authenticated caller reads any order.
    return order.toJson();
  }
}
```

The narrow fix is an ownership check after the load. Jetleaf's
`AclAuthorizationCheck` turns an `AclPermissionEvaluator` result into an
`AccessDeniedException`, and it includes the owner in the decision:

```dart title="lib/orders/order_controller.dart"
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@RestController('/orders')
class OrderController {
  OrderController(this._orders, this._acl);

  final OrderService _orders;
  final AclAuthorizationCheck _acl;

  @GetMapping(path: '/{id}')
  Future<Map<String, Object?>> getOrder(
    @PathVariable(value: 'id') String id,
  ) async {
    final order = await _orders.findById(id);
    final authentication = SecurityContextHolder.obtainContext().authentication;
    _acl.enforce(
      authentication,
      SimpleObjectIdentity(type: 'order', identifier: id),
      'read',
    );
    return order.toJson();
  }
}
```

The better fix moves the constraint into the query:

```dart title="lib/orders/order_controller.dart"
@GetMapping(path: '/{id}')
Future<Map<String, Object?>> getOrder(
  @PathVariable(value: 'id') String id,
) async {
  final authentication = SecurityContextHolder.obtainContext().authentication;
  final order = await _orders.findByIdForOwner(
    id,
    authentication?.obtainName() ?? '',
  );
  if (order == null) throw NotFoundException('Order $id not found');
  return order.toJson();
}
```

The difference is observable. With the post-fetch check, a caller learns that
order 42 exists (403) even when it is not theirs. With the scoped query, both
"does not exist" and "not yours" return 404, which is the answer to give when
existence itself is sensitive.

### Why roles cannot replace this check

Two customers both hold `ROLE_CUSTOMER`. The role check passes for both of
them, and it passes identically for order 42 and order 43. The role describes
the person; the question describes a pair of person and object. Since objects
are created at runtime in the thousands and roles are assigned by hand in the
dozens, the relationship cannot live in the role without minting a role per
object, which is an ACL wearing a role's name.

Roles remain useful as a first gate: `ROLE_SUPPORT` can reach the support
console at all. They are not a substitute for the object check inside it.

## Attribute-based decisions

Attribute-based access control computes a decision from attributes of the
subject, the resource, the action and the environment:

| Attribute class | Examples | Trusted source |
| --- | --- | --- |
| Subject | id, department, clearance, employment status | User record or verified token claims |
| Resource | owner, tenant, classification, status | The resource's own row |
| Action | read, write, approve, export | The route or method being called |
| Environment | time, network zone, device posture, risk score | What the server observes about the request |

A policy is a function over those attributes. Jetleaf expresses it either as a
security expression, evaluated by `ExpressionAuthorizationManager` through
`SecurityExpressionParser` with a `SecurityExpressionContext`, or as your own
`AuthorizationManager<T>` when the decision needs typed domain objects.

```dart title="lib/expenses/expense_approval_policy.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class ExpenseApprovalPolicy {
  ExpenseApprovalPolicy(this._permissions);

  final PermissionEvaluator _permissions;

  static const _parser = SecurityExpressionParser();

  bool mayApprove(
    Authentication manager, {
    required String orgId,
    required int amount,
  }) {
    final context = SecurityExpressionContext(
      authentication: manager,
      arguments: {'orgId': orgId, 'amount': amount},
      permissionEvaluator: _permissions,
    );
    return _parser.evaluate(
      "hasRole('MANAGER') and #orgId == 'acme' and #amount <= 10000",
      context,
    );
  }
}
```

When the policy needs typed domain objects, implement `AuthorizationManager`
directly as a component. The authentication arrives as an
`AuthenticationSupplier`, so the rule reads it only when it needs it. `Expense`
below is a page-local domain type.

```dart title="lib/expenses/approve_expense.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';

final class Expense {
  const Expense({required this.owner, required this.amount});

  final String owner;
  final int amount;
}

@Component()
class ApproveExpense implements AuthorizationManager<Expense> {
  const ApproveExpense();

  @override
  AuthorizationDecision check(
    AuthenticationSupplier authentication,
    Expense expense,
  ) {
    final user = authentication();
    if (user == null || !user.isAuthenticated()) {
      return AuthorizationDecision.DENIED;
    }
    final isFinance = user
        .obtainAuthorities()
        .any((a) => a.obtainAuthority() == 'ROLE_FINANCE');
    if (isFinance) return AuthorizationDecision.GRANTED;
    return expense.owner == user.obtainName() && expense.amount <= 1000
        ? AuthorizationDecision.GRANTED
        : AuthorizationDecision.DENIED;
  }
}
```

The model answers questions that neither roles nor ACLs express well: "a
manager may approve expenses up to their limit", "an analyst may read records
from their region during business hours", "a clinician may open a chart only
while on shift". It needs no per-object rows, and the policy is one place to
read and test.

| Strength | Limit |
| --- | --- |
| Decisions use context, not identity alone. | Attributes go stale; a long-lived token can carry yesterday's clearance. |
| No per-object storage to maintain. | Policy is code: it needs tests, review, and a way to explain a denial. |
| One place to express a regulation or contract. | Every attribute is an input an attacker may try to influence. |

The last row is the important one. A subject attribute must come from a source
the client cannot write. If `department` is read from an `X-Department` header,
the attacker chooses their department. Resolve it from the user record, or
from a signed claim, and treat everything the request supplies as untrusted
input to the policy, never as an attribute of the subject.

## Relationship-based decisions

Relationship-based access control derives permissions from a graph of
relationships between objects, in the style of the tuple notation popularized
by Zanzibar:

| Tuple | Meaning |
| --- | --- |
| `document:42#owner@user:alice` | Alice is the owner of document 42 |
| `document:42#parent@folder:7` | Document 42 lives in folder 7 |
| `folder:7#viewer@group:eng#member` | Every member of eng may view folder 7 |

A permission such as `view` on a document is then a recursive rule: an owner
may view, a viewer of the parent folder may view, and a member of a group that
is a viewer may view. A check walks the graph from the subject to the object:

```mermaid
graph LR
  U[user:alice] -->|member| G[group:eng]
  G -->|viewer| F[folder:7]
  F -->|parent| D[document:42]
```

Checking `view` on `document:42` for alice walks from alice through her group
membership and the folder's parent relation to the document.

ReBAC is the model for sharing at scale: nested folders, teams, organizations,
and resources whose access comes from where they live rather than what they
are. It handles the listing problem well, because the same graph can answer
"which documents can alice view" as a query rather than a fan-out.

Its costs are operational. Traversal needs a depth limit or a malformed graph
becomes a denial-of-service. Revocation is eventually consistent in most
implementations, so a removed viewer can still pass a cached check for a while,
a property often called the new enemy problem. And the tuple store becomes a
security-critical database: back it up, audit writes to it, and treat a stray
tuple as a grant.

Jetleaf has no tuple-store engine. The closest built-in is `Acl` parent
inheritance: an `Acl` names a `parent` `ObjectIdentity`, and
`AclPermissionEvaluator` walks that chain nearest first. For a graph model you
implement `AclRepository` or `PermissionEvaluator` over your own store.

```dart title="lib/documents/document_acl_hierarchy.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Service()
class DocumentAclHierarchy {
  DocumentAclHierarchy(this._acls);

  final AclService _acls;

  void moveUnder(ObjectIdentity document, ObjectIdentity folder) {
    if (_acls.findAcl(document) == null) {
      _acls.createAcl(document, const PrincipalSid('owner'));
    }
    _acls.updateParent(document, folder);
  }
}
```

`AclService.updateParent` rejects a parent that would create a cycle, which is the
depth limit the graph model needs at write time.

## Policy location

A policy is only correct where the facts it needs exist. An application has
three natural layers, and each knows something the others do not.

### URL

The rule runs in the filter chain before the handler:

```text
GET  /orders/{id}   → authenticated
GET  /admin/**      → hasRole('ADMIN')
POST /api/**        → authenticated, csrf token required
```

Jetleaf registers these rules with `HttpSecurity.authorizeHttpRequests`, which
maps each `RequestMatcher` to a typed `AuthorizationManager`. The `HttpSecurity`
DSL and the filter types are web-layer types from `jetleaf_web_security`.

```dart title="lib/security/url_policy_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class UrlPolicyConfig {
  @Pod()
  SecurityFilterChain ordersChain(AuthenticationManager manager) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/orders/**'))
            ..authenticationManager(manager)
            ..authorizeHttpRequests((auth) => auth
                .requestMatcher('/orders/admin/**').hasRole('ADMIN')
                .requestMatcher('/orders/**', method: 'POST')
                    .hasAuthority('orders:write')
                .anyRequest().authenticated()))
          .build();
}
```

The URL layer sees the method, the path, the headers and the principal. It does
not see the object, because nothing has loaded it yet.

That is why a URL rule is coarse. The pattern `/orders/{id}` describes a
*family* of objects, not one object, and `{id}` is opaque to the matcher. The
rule "authenticated" is true for every attacker with an account, and even
`hasRole('SUPPORT')` cannot distinguish one support engineer from another, or
one customer's order from another's. A URL rule is a gate: it decides whether a
request enters an area at all, and it is the right place for public versus
private, coarse role checks and CSRF requirements. It is the wrong place to
decide whether this request may touch this row.

### Method

A method-level rule wraps a service call, so it sees typed arguments and, for a
post-check, the returned value:

- A **pre-invocation** check reads the arguments: `cancelOrder(orderId)` can
  load the order and compare its owner to the principal before the method body
  runs.
- A **post-invocation** check reads the result: it can drop or reject an object
  the caller was not allowed to see, which suits methods that return one
  object.

Two limits are easy to miss. A post-check on a collection must inspect every
element, not the list once. And a method check that throws produces an
authorization error that the web layer must map consistently, or a denial looks
like a server fault. Method checks are also bypassed by self-calls in languages
where the check is applied by a generated proxy: calling `this.cancel()` from
inside the same class skips the wrapper.

Jetleaf implements method rules with `@PreAuthorize`, `@PostAuthorize`,
`@Secured` and `@RolesAllowed`, enabled by `@EnableMethodSecurity` and applied
through generated proxies.

```dart title="lib/security/method_security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

@Configuration()
@EnableMethodSecurity(
  prePostEnabled: true,
  securedEnabled: true,
  jsr250Enabled: true,
)
class MethodSecurityConfig {}
```

```dart title="lib/reports/report_controller.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@RestController('/reports')
class ReportController {
  ReportController(this._reports);

  final ReportService _reports;

  @GetMapping(path: '/{orgId}')
  @PreAuthorize("hasRole('ADMIN') or #orgId == authentication.name")
  Report load(@PathVariable(value: 'orgId') String orgId) =>
      _reports.load(orgId);

  @GetMapping(path: '/{orgId}/audit')
  @PostAuthorize('returnObject.ownerId == authentication.name')
  Report audit(@PathVariable(value: 'orgId') String orgId) =>
      _reports.loadForCaller(orgId);

  @GetMapping(path: '/count')
  @Secured(['ROLE_AUDITOR', 'reports:read'])
  int count() => _reports.count();

  @GetMapping(path: '/audit/count')
  @RolesAllowed(['ADMIN', 'AUDITOR'])
  int auditCount() => _reports.auditCount();
}
```

`Report` and `ReportService` are page-local types, not Jetleaf API.
`ReportService` is an ordinary `@Service()` pod with its own constructor
dependencies. The annotations only take effect because the controller is a pod
and its proxy is generated.

:::caution
Method annotations only take effect on a non-`final` class that is a Jetleaf pod
and has been built with `jl build` or `jl proxy`. Without the generated proxy the
annotations are inert.
:::

### Data

The data layer scopes the query itself:

```sql
SELECT * FROM orders WHERE id = ? AND owner_id = ?
```

or a tenant predicate, or a join against an ACL table, or the database's own
row-level security. This is the only layer that can answer "list the invoices I
may see" correctly, because it filters before pagination, counting and sorting.
A method check that filters a list after the query has already returned the
wrong page.

In Jetleaf you express the predicate in the repository method itself, so the
generated query carries the owner or tenant condition:

```dart title="lib/orders/order_repository.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

@Repository('orderRepository')
abstract interface class OrderRepository extends JetleafRepository<Order, String> {
  Future<List<Order>> findByOwnerIdOrderByIdAsc(String ownerId);
}
```

The derived query becomes `WHERE owner_id = ? ORDER BY id ASC`, so another
tenant's rows never leave the database. For per-object checks that need the
loaded row, enforce the ACL with `AclAuthorizationCheck` before returning it.

| Layer | Facts available | Filters collections | Typical failure | Where it runs |
| --- | --- | --- | --- | --- |
| URL | Path, method, headers, principal | No | 401 or 403 before the handler | Filter chain |
| Method | Arguments, principal, return value | Only by post-filtering | Exception mapped to 403 | Interceptor or proxy |
| Data | Every row and column | Yes | Empty result | Query, repository, row-level security |

The working rule: gate at the URL, decide at the method or object, filter at
the data layer. Every layer is cheapest where it is strongest, and a decision
that needs a row should not be made where no row exists.

## Choosing a model

| Situation | Start with | Because | Jetleaf entry point |
| --- | --- | --- | --- |
| A small application with a few job functions | RBAC plus URL rules | Roles are few and easy to assign | `HttpSecurity.authorizeHttpRequests` |
| Resources users share individually (documents, files, projects) | ACL or ReBAC | Sharing is per object, not per person | `AclService` plus `AclPermissionEvaluator` |
| Rules that depend on context (clearance, region, time, amount) | ABAC | The decision needs attributes, not identity | `ExpressionAuthorizationManager` or a custom manager |
| Nested resources, many tenants, team ownership | ReBAC | Relationships are the data model | `Acl.parent` plus `ObjectIdentity` |
| Regulated access with per-object audit | ACL with explicit deny plus audit | Every grant and revocation is attached to the object it concerns | `AclEntry` audit flags plus `AclAuditor` |
| All of the above | RBAC for the gate, ACL or ABAC for the object | Each question is answered where its facts exist | `authorizeHttpRequests` then `AclAuthorizationCheck` |

A combination is normal: a URL rule admits anyone with `ROLE_CUSTOMER` into
`/orders/**`, the handler loads the order, an ACL or owner check decides whether
this customer may see it, and the repository's tenant predicate keeps other
tenants' rows out of every query.

Whatever you choose, these hold:

1. **Deny by default.** An unmatched request is rejected, not allowed.
2. **One authority per decision.** If two checks can disagree, decide which
   wins before you deploy, and prefer the stricter.
3. **Check where the facts are.** A rule that needs the object belongs after
   the object is loaded, or in the query.
4. **Model the relationship explicitly.** Owner, tenant, and ACL are data.
   Minting a role per object hides that data in the role table.
5. **Test with a second user.** The standard check for an access bug is user A
   requesting user B's object id. Do it for every endpoint that takes an id.
6. **Cache with care.** A cached decision must be keyed by subject and object,
   and invalidated when the ACL or the role assignment changes.
7. **Log the decision.** An allow is as interesting as a deny when you investigate
   a breach.

To see how these models sit beside authentication, read
[Security fundamentals](./security-fundamentals.md) and
[Threat model](./threat-model.md). For what a principal is made of, see
[Credentials and factors](./credentials-and-factors.md) and
[Sessions, cookies and tokens](./sessions-cookies-and-tokens.md).
