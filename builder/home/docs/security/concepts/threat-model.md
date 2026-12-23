---
title: Threat modeling for web applications
description: "Assets, actors, trust boundaries and the web threats a security stack is meant to stop."
---

# Threat modeling for web applications

A threat model is a short, durable list of what you protect, from whom, through which doors, and what stops each attempt. It is not a document you write once; it is the reasoning you repeat when a route, a dependency or a trust relationship changes.

This page gives the vocabulary, the recurring web threats and a worksheet you can fill in. It stays framework-agnostic: the controls are named here and described in the linked concept pages.

## Assets, actors and entry points

Four lists start every model.

**Assets** are the things whose loss, change or disclosure matters.

| Asset | Example | Harm if lost |
| --- | --- | --- |
| Confidential data | Reports, messages, health records | Disclosure, legal liability |
| Identity | Credentials, sessions, signing keys | Account takeover, impersonation |
| Integrity | Balances, orders, audit logs | Fraud, false records |
| Availability | The API, the database, the queue | Outage, lost revenue |
| Capability | Admin actions, deploy keys, cloud roles | Full compromise |
| Reputation | Customer trust, brand | Churn, incident cost |

**Actors** are anyone or anything that can act on an entry point.

| Actor | Capability | Motivation |
| --- | --- | --- |
| Anonymous internet client | Sends arbitrary requests | Curiosity, scanning, abuse |
| Authenticated customer | Valid session, own data | Accidental error, or curiosity about others' data |
| Privileged operator | Admin console, broad data access | Error, coercion, malice |
| Automated bot | Volume, parallelism, credential lists | Spam, scraping, stuffing |
| Attacker with a stolen token | Everything the victim could do | Impersonation, fraud |
| Compromised dependency | Code inside your process | Anything your process can do |
| Insider | Legitimate access plus knowledge | Data theft, sabotage |

**Entry points** are every place input or control enters. Enumerate them from the route table and the deployment, not from memory:

- HTTP method and path, including path parameters;
- query string, headers, cookies, body fields, multipart files;
- webhooks and third-party callbacks;
- redirect targets and return URLs;
- outbound requests your server makes on a user's behalf;
- queue messages, scheduled jobs and admin consoles;
- configuration, environment variables and secrets;
- the database connection itself, when a query is built from user input.

**Trust boundaries** are the lines between regions with different assumptions. The attack surface is the union of entry points reachable by an untrusted actor. Every entry point on the untrusted side of a boundary needs a control that the attacker cannot skip.

## STRIDE in one table

STRIDE is a brainstorming checklist. It names six ways an attacker can act against an asset, and each way points at a property that must hold.

| Category | Threat | Property violated | Web example | First control |
| --- | --- | --- | --- | --- |
| Spoofing | Pretending to be another identity | Authentication | Stolen cookie, forged token, credential stuffing | MFA, signature verification, session binding |
| Tampering | Changing data or code | Integrity | Parameter tampering, mass assignment, SQL injection | Server-side validation, parameterized queries |
| Repudiation | Denying an action | Non-repudiation | "I never transferred that" | Audit logs with trusted time and identity |
| Information disclosure | Reading what should be hidden | Confidentiality | IDOR, verbose errors, cached private pages | Object authorization, scoped queries, error hygiene |
| Denial of service | Making the service unusable | Availability | ReDoS, zip bomb, unbounded uploads | Limits, timeouts, quotas |
| Elevation of privilege | Gaining more power than granted | Authorization | Missing object check, role confusion | Deny by default, object checks, least privilege |

Use STRIDE per asset and per entry point, not once for the whole system. "Spoofing" against a session cookie is a different threat from "spoofing" against a webhook signature, and they need different controls.

STRIDE does not rate risk. After you list threats, decide which are plausible and which are expensive, and record the residual risk you accept.

## The recurring web threats

The categories below are the threats that appear in almost every web application. Each entry says what the attack is, how it lands, and which controls address it.

### Credential stuffing and password attacks

These attacks all target the same asset, an account, but differ in technique.

| Attack | What the attacker does | What it looks like |
| --- | --- | --- |
| Credential stuffing | Replays username/password pairs leaked from other breaches | Many accounts, few attempts each, high success against reused passwords |
| Password spraying | Tries a few common passwords against many accounts | "Summer2026" against thousands of usernames |
| Brute force | Tries many passwords against one account | One account, many attempts |
| Credential cracking | Attacks a stolen password database offline | No requests to your server at all |
| Phishing | Tricks the user into giving the credential or code | Looks like your login page |

Stuffing works because people reuse passwords; your own password policy cannot prevent it. Spraying works because weak passwords are common. Cracking works because a fast hash makes each guess cheap.

Controls, in rough order of value:

- **Multi-factor authentication** for every account that can cause harm, with phishing-resistant factors for administrators.
- **Breached-password screening** at registration and reset, so a known-compromised password is refused before it is stored.
- **Slow, memory-hard password hashing** so that a stolen database is expensive to crack. See [Password storage](./password-storage.md).
- **Rate limits and backoff** keyed by account, source address and subnet, not by one dimension alone, so distribution does not evade them. See [Abuse prevention](./abuse-prevention.md).
- **Uniform responses and timing**, so a failure never reveals whether the account exists.
- **Notification and revocation**: tell the user about new devices, and let them end sessions.
- **Lockout with care**: a hard lockout converts an attack into a denial of service against the account owner. Prefer exponential delay, challenges and alerts.

### Session hijacking and fixation

A session is server-side state keyed by a cookie or token. Hijacking is stealing that key; fixation is making the victim use a key the attacker already knows.

| Variant | How it works | Control |
| --- | --- | --- |
| Cookie theft via XSS | Script reads `document.cookie` or issues requests as the user | `HttpOnly`, output encoding, CSP |
| Token leakage | Token in a URL, Referer header, logs, analytics | Never put tokens in URLs; redact logs |
| Shared device | The next person uses the open session | Short idle timeout, explicit logout |
| Session fixation | Attacker plants a session id, victim logs in, id stays | Issue a new id on login and on privilege change |
| Session puzzling | Different components interpret the same id differently | One session authority; consistent attributes |
| Cookie tossing | A subdomain sets a cookie the parent trusts | `__Host-` prefix, scoped domains |
| Sidejacking | Network attacker reads a plaintext cookie | TLS everywhere |

A session id must be a high-entropy value generated by the server, accepted only from the cookie (not from a URL parameter), and rotated when the authentication level changes. Logout, password change and "sign out everywhere" must invalidate server-side state, not only clear the cookie in the browser. [Sessions, cookies and tokens](./sessions-cookies-and-tokens.md) covers lifetimes and storage.

### CSRF and XSS

These two are linked: XSS defeats most CSRF defenses, so fixing CSRF without fixing XSS leaves a hole.

**Cross-site request forgery (CSRF)** makes the victim's browser send a state-changing request with the victim's ambient credentials. The attacker cannot read the response, but the side effect is enough. It requires ambient credentials that the browser attaches automatically (usually cookies), a predictable request, and no check that the request was intentional.

Controls:

- `SameSite=Lax` or `Strict` cookies, which stop most cross-site sends;
- a synchronizer token or double-submit token bound to the session;
- `Origin` and `Referer` validation for state-changing requests;
- no state changes on `GET`;
- re-authentication for sensitive operations.

Content-type checks help but are not a substitute: a form can post `text/plain`, and some parsers are lenient.

**Cross-site scripting (XSS)** injects attacker-controlled code into a page. It comes in three shapes: reflected (the input is echoed in the response), stored (the input is saved and served later) and DOM-based (client code writes untrusted data into a dangerous sink). The impact is the attacker's code running with the victim's origin: it can read the DOM, send requests as the victim, and exfiltrate data. `HttpOnly` protects the cookie value but does not stop the script from making authenticated requests.

Controls:

- context-aware output encoding (HTML, attribute, JavaScript, CSS, URL are different contexts);
- auto-escaping template engines, and sanitization only where HTML input is genuinely required;
- a Content Security Policy with nonces or hashes, and no `unsafe-inline`;
- avoiding dangerous sinks such as `innerHTML` with untrusted input;
- `HttpOnly`, `Secure` and `SameSite` cookies to reduce the blast radius.

See [Browser security](./browser-security.md) for the cookie and header details.

### Broken object-level authorization (IDOR)

Insecure direct object reference is the name for a missing object-level check: the caller controls an identifier, and the handler verifies who they are but not whether they may act on that object.

```text
GET /api/reports/43      # logged in as alice, report 43 belongs to bob
HTTP/1.1 200 OK
{"id":43,"ownerId":"bob","totalCents":800}
```

Variants to look for:

- **Horizontal**: same role, different user's object.
- **Vertical**: a lower-privileged caller reaches an administrative function.
- **Identifier in any location**: path, query, body, header, GraphQL node id, file name, batch list.
- **Mass assignment**: the body contains `ownerId` and the binder writes it.
- **Secondary objects**: the main object is checked, but a related attachment, comment or invoice is not.
- **Enumeration**: sequential ids let an attacker walk the space; unguessable ids slow them down but are not authorization.

Controls: a policy check per object, performed on the loaded object; queries scoped to the caller's tenant or ownership; deny by default; and tests that exercise two principals against each other's data. [Access control models](./access-control-models.md) covers the policy shapes.

### Token replay, algorithm confusion and key confusion

Bearer tokens are credentials: whoever holds one can use one. Three failure families matter.

**Replay.** An attacker who obtains a token reuses it, and the server cannot tell the difference. Controls include short lifetimes, audience restriction, revocation lists or `jti` replay caches, secure storage, and sender-constrained tokens (mutual TLS or DPoP) where the risk justifies them.

**Algorithm confusion.** The verifier trusts the `alg` header from the token. The classic attack sets `alg` to `HS256` and signs with the server's RSA public key, which the server then uses as an HMAC secret. Another sets `alg` to `none`. Controls: an allowlist of algorithms on the verifier, a library API that takes the expected algorithm rather than reading it from the token, and a rejection of `none`.

**Key confusion.** The verifier resolves a key from attacker-influenced data: a `kid` used in a file path or query, a `jku` or `x5u` header pointing at an attacker's key set, or a key set that contains both symmetric and asymmetric keys. Controls: resolve keys only from the configured issuer's key set, ignore key URLs unless explicitly allowlisted, validate `kid` against known values, and separate keys by purpose.

Every one of these is made worse by skipping claim checks. Verify the signature, then verify `iss`, `aud`, `exp`, `nbf` and the token type. [JWT and JOSE](./jwt-and-jose.md) and [OAuth 2 and OpenID Connect](./oauth2-and-oidc.md) go deeper.

### SSRF, injection, open redirect

**Server-side request forgery (SSRF)** is the server fetching a URL chosen by the caller. The target is often not the public internet but the server's own network: cloud metadata endpoints, localhost admin services, internal dashboards.

Controls: allowlist schemes, hosts and ports; resolve the host and check the resulting IP against private ranges, then connect to that resolved address to avoid DNS rebinding; disable redirects or revalidate each hop; apply network egress policy; require authentication on internal services; and do not return the fetched body to the caller unless it is needed.

**Injection** happens when data is concatenated into an interpreter: SQL, NoSQL, shell, LDAP, template, header or log. The root cause is the same in each case, a boundary between data and code that the program does not preserve.

Controls: parameterized queries or safe query builders; no shell with user input; allowlists for identifiers that cannot be parameterized; context-specific encoding; least-privilege database and OS users; and error messages that do not echo the interpreter's input.

**Open redirect** takes a caller-supplied target such as `?next=` and redirects there after login. It enables phishing on your domain, leaks tokens through the `Referer`, and undermines OAuth `redirect_uri` checks.

Controls: allow only relative paths, or map opaque keys to a server-side allowlist of exact destinations. For OAuth, compare `redirect_uri` exactly against registered values, with no prefix or substring matching and no wildcard subdomains.

### Abuse: enumeration, brute force, scraping

Abuse is not always a memory-safety bug; often it is the application working exactly as designed, at scale.

- **Enumeration** learns which accounts, ids or resources exist from differences in response, status or timing: "user not found" versus "wrong password", a registration form that rejects an existing email, a reset form that responds faster for unknown accounts.
- **Brute force** guesses secrets; distributed sources defeat per-IP limits.
- **Scraping** harvests content, prices or user lists. It is sometimes legitimate; the control is a policy and a quota, not a wall.

Controls: uniform messages and comparable timing, rate limits keyed by multiple dimensions, authenticated access to non-public data, pagination caps, anomaly detection, and challenges (CAPTCHA, proof of work) as a last resort because they tax real users too. [Abuse prevention](./abuse-prevention.md) covers the trade-offs.

## Drawing the trust boundaries

Draw the system before you list threats. Use boxes for components, arrows for data flow, and a dashed line wherever the answer to "do we control this?" changes.

```mermaid
flowchart LR
  B[Browser] --> W[CDN or WAF]
  W --> A[Application]
  A --> I[Identity provider]
  A --> D[(Database)]
  A --> T[Third-party API]
  O[Operator] --> M[Admin console]
  M --> A
```

Every arrow is a boundary to label with the protocol, the data and who controls each end.

For each crossing, answer:

| Question | Why it matters |
| --- | --- |
| Do we operate both ends? | If not, the other end can change or lie. |
| Who can influence the data? | Attacker-controlled input needs a control on the receiving side. |
| Where does identity change? | The point where a request becomes a principal is the authentication boundary. |
| Where does data leave our control? | Logs, analytics, third parties and backups are disclosure paths. |
| What is the weakest crossing? | Effort should follow the weakest boundary, not the most interesting one. |

Some boundaries are inside one process. Two tenants share a database; a plugin runs in the same isolate as the core; an admin endpoint and a public endpoint share a connection pool. "Same process" is not "same trust".

## From threat to control

A threat without a control is a note; a control without a threat is decoration. The mapping chain is:

1. **Asset**: what you protect.
2. **Actor**: who wants it.
3. **Entry point**: how they reach it.
4. **Threat**: what they do, expressed in STRIDE plus a concrete technique.
5. **Control**: what stops, detects or corrects it.
6. **Verification**: the test, monitor or alert that proves the control works.
7. **Residual risk**: what remains, and whether you accept it.

One threat often needs several controls, and one control covers several threats. A control must sit where it can observe the attack: a length limit at the edge cannot stop a missing object check in the domain, and an object check cannot stop a request body from exhausting memory.

Two errors are common enough to name.

**Authentication is not authorization.** A request can carry a perfectly valid principal and still be an attack, because the principal asks for someone else's object. Every request must answer both questions: who is this, and may they do this to that.

**A valid signature does not mean the token was meant for your service.** A signature proves that the bytes were produced by someone holding the key and were not altered. It does not prove that the token was issued to you, for this purpose, at this time, for this subject. If two services share an issuer or a key, a token minted for one verifies at the other until the audience check rejects it. Check `iss`, `aud`, `exp`, `nbf` and the token type, and take keys only from the issuer you trust.

The table below maps each threat to its primary controls and to the page that explains them.

| Threat | Control | Page |
| --- | --- | --- |
| Credential stuffing | MFA, breached-password screening, multi-dimensional rate limits | [Credentials and factors](./credentials-and-factors.md), [Abuse prevention](./abuse-prevention.md) |
| Stolen password database | Argon2id or another slow hash, per-password salts | [Password storage](./password-storage.md) |
| Session hijacking | `HttpOnly`, `Secure`, `SameSite`, rotation, short lifetime | [Sessions, cookies and tokens](./sessions-cookies-and-tokens.md), [Browser security](./browser-security.md) |
| Session fixation | New session id on login and privilege change | [Sessions, cookies and tokens](./sessions-cookies-and-tokens.md) |
| CSRF | `SameSite`, synchronizer token, `Origin` check | [Browser security](./browser-security.md) |
| XSS | Context-aware encoding, sanitization, CSP | [Browser security](./browser-security.md) |
| IDOR | Per-object policy, scoped queries, two-principal tests | [Access control models](./access-control-models.md), [Security fundamentals](./security-fundamentals.md) |
| JWT algorithm confusion | Verifier algorithm allowlist, expected key type | [JWT and JOSE](./jwt-and-jose.md) |
| Token replay | Short TTL, audience check, sender-constrained tokens | [JWT and JOSE](./jwt-and-jose.md) |
| OAuth redirect abuse | Exact `redirect_uri` allowlist, PKCE, `state` | [OAuth 2 and OpenID Connect](./oauth2-and-oidc.md) |
| Cleartext traffic | TLS with certificate verification, HSTS | [Transport security](./transport-security.md) |
| Enumeration and scraping | Uniform responses, quotas, authenticated access | [Abuse prevention](./abuse-prevention.md) |
| SSRF | Egress allowlist, post-resolution IP checks, no redirects | This page, above |
| Injection | Parameterized queries, least privilege | This page, above |

## A threat worksheet you can fill in

Keep the worksheet next to the code, one entry per feature or entry point, and update it when a route is added. The JSON below is a valid starting point.

```json title="security/threat-worksheet.json"
{
  "feature": "GET /api/reports/{id}",
  "assets": ["report contents", "owner identity", "tenant isolation"],
  "actors": ["anonymous caller", "signed-in customer", "support staff"],
  "entryPoints": [
    "path parameter id",
    "Authorization header",
    "query string"
  ],
  "threats": [
    {
      "id": "T1",
      "stride": "Information disclosure",
      "threat": "A customer changes the id and reads another customer's report.",
      "control": "Load the report, then check ownership or tenant before writing the body.",
      "verify": "As alice, request bob's report id; expect 403 or 404."
    },
    {
      "id": "T2",
      "stride": "Elevation of privilege",
      "threat": "A token without report:read reaches the handler because the route rule is missing.",
      "control": "Deny by default; declare each route's required permission explicitly.",
      "verify": "Remove the route rule in a test and expect 403."
    },
    {
      "id": "T3",
      "stride": "Spoofing",
      "threat": "A token signed with the wrong key or algorithm is accepted.",
      "control": "Allowlist the algorithm, verify with the issuer's key, check iss and aud.",
      "verify": "Send an HS256 token signed with the public key; expect 401."
    },
    {
      "id": "T4",
      "stride": "Denial of service",
      "threat": "An oversized path or query exhausts parsing.",
      "control": "Bound path, header and query length at the edge.",
      "verify": "Send a 1 MB path; expect 414, not a timeout."
    }
  ]
}
```

| Field | Holds | Rule |
| --- | --- | --- |
| `feature` | The unit being modeled | One route, screen or integration |
| `assets` | What the feature touches | Name data and capability, not vague categories |
| `actors` | Who can reach it | Include anonymous, authenticated, privileged and automated |
| `entryPoints` | Where input enters | Include headers and query strings, not only the body |
| `threats[].id` | Stable label | Referenced by tests and commits |
| `threats[].stride` | The STRIDE category | One primary category per row |
| `threats[].threat` | The concrete attack | Specific enough that a reviewer can reproduce it |
| `threats[].control` | What stops or detects it | A mechanism, not an intention |
| `threats[].verify` | How you know it works | A test with an expected status, or a monitor with an expected signal |

A worksheet is finished when every row has a `verify` you could run and a control you could point to in code or configuration. Rows with "validate input" as the control are unfinished; rows with "test that alice cannot read bob's report" are not.

The vulnerable/fixed pair below shows what T1 looks like in code. It is illustrative: it uses `dart:io` and the classes defined in the file, and it is not a Jetleaf API.

```dart title="lib/report_handler.dart"
import 'dart:convert';
import 'dart:io';

final class Report {
  const Report(this.id, this.ownerId, this.totalCents);

  final int id;
  final String ownerId;
  final int totalCents;

  Map<String, Object?> toJson() => {
    'id': id,
    'ownerId': ownerId,
    'totalCents': totalCents,
  };
}

final class ReportStore {
  final Map<int, Report> _rows = {
    42: const Report(42, 'alice', 1200),
    43: const Report(43, 'bob', 800),
  };

  Report? findById(int id) => _rows[id];
}

Future<void> writeJson(
  HttpResponse response,
  int status,
  Object? body,
) async {
  response.statusCode = status;
  response.headers.contentType = ContentType.json;
  response.write(jsonEncode(body));
  await response.close();
}

int? reportId(HttpRequest request) {
  final segments = request.uri.pathSegments;
  if (segments.isEmpty) return null;
  return int.tryParse(segments.last);
}

Future<void> vulnerableHandler(
  HttpRequest request,
  ReportStore store,
  String? currentUser,
) async {
  if (currentUser == null) {
    await writeJson(request.response, 401, {'error': 'unauthenticated'});
    return;
  }

  final id = reportId(request);
  if (id == null) {
    await writeJson(request.response, 400, {'error': 'bad id'});
    return;
  }

  final report = store.findById(id);
  if (report == null) {
    await writeJson(request.response, 404, {'error': 'not found'});
    return;
  }

  // Authentication passed, so the handler trusts the id.
  await writeJson(request.response, 200, report.toJson());
}

Future<void> fixedHandler(
  HttpRequest request,
  ReportStore store,
  String? currentUser,
) async {
  if (currentUser == null) {
    await writeJson(request.response, 401, {'error': 'unauthenticated'});
    return;
  }

  final id = reportId(request);
  if (id == null) {
    await writeJson(request.response, 400, {'error': 'bad id'});
    return;
  }

  final report = store.findById(id);
  if (report == null) {
    await writeJson(request.response, 404, {'error': 'not found'});
    return;
  }

  // The decision is about this object, not the route.
  if (report.ownerId != currentUser) {
    await writeJson(request.response, 403, {'error': 'forbidden'});
    return;
  }

  await writeJson(request.response, 200, report.toJson());
}
```

Both handlers authenticate. Only the second authorizes. The fixed version still has work left in a real system: it does not check a tenant, an auditor role, or a soft-deleted flag, and it returns 403 rather than hiding existence with 404. The point is the shape of the check, not the completeness of this sketch.

For the vocabulary these threats assume, read [Security fundamentals](./security-fundamentals.md). For the mechanisms behind the controls, see [Credentials and factors](./credentials-and-factors.md), [Sessions, cookies and tokens](./sessions-cookies-and-tokens.md), [Transport security](./transport-security.md), [Access control models](./access-control-models.md), [JWT and JOSE](./jwt-and-jose.md), [OAuth 2 and OpenID Connect](./oauth2-and-oidc.md), [Browser security](./browser-security.md), [Password storage](./password-storage.md) and [Abuse prevention](./abuse-prevention.md).
