---
title: Browser security
description: Same-origin policy, CSRF, CORS, XSS and the response headers that mitigate them.
---

# Browser security

A browser is an execution environment that holds your users' credentials and
runs code written by strangers. Its security model is built on one idea, the
origin, and most web vulnerabilities are ways of getting around it or of
convincing the user to act within it.

This page explains the model, the attacks that target it, and the headers that
mitigate them. The examples are HTTP and plain browser code; they illustrate
the mechanisms rather than a specific framework.

## Same-origin policy

An origin is a triple: scheme, host and port. Two URLs share an origin only if
all three match.

| URL A | URL B | Same origin? | Reason |
| --- | --- | --- | --- |
| `https://app.example.com/a` | `https://app.example.com/b` | Yes | Scheme, host and port match |
| `https://app.example.com` | `http://app.example.com` | No | Scheme differs |
| `https://app.example.com` | `https://api.example.com` | No | Host differs |
| `https://app.example.com` | `https://app.example.com:8443` | No | Port differs |
| `https://app.example.com` | `https://app.example.com.evil.com` | No | The host is different; a suffix is not a match |

The same-origin policy (SOP) is what the browser does with that triple:

- A page can read the DOM, storage and responses of requests to its own origin.
- A page can *send* requests to other origins, but cannot read the responses
  unless the other origin opts in (that opt-in is CORS).
- Scripts, images, stylesheets and other resources from other origins can be
  embedded and executed under rules, but the embedding page cannot inspect
  their contents.
- Cookies are not scoped by origin but by domain and path, which is why they
  are a separate story (see [Sessions, cookies and tokens](./sessions-cookies-and-tokens.md)).

The SOP protects the user's browser state from pages of *other* origins. It is
not a server-side control: a request that leaves the browser is a request your
server must authorize on its own terms, because non-browser clients ignore the
SOP entirely.

## CSRF

Cross-site request forgery is about ambient credentials. When a browser sends a
request to `bank.example.com`, it attaches that site's cookies because of
*where the request goes*, not because of *who initiated it*. A page on
`evil.example.com` can therefore cause a request to the bank, and the browser
will attach the user's session cookie.

Three conditions make CSRF possible:

1. Authentication relies on something the browser attaches automatically: a
   cookie, HTTP basic credentials, a client certificate, or a TLS session.
2. The target performs a state-changing action on a request that can be
   triggered cross-site, such as `POST /transfer`.
3. The request has no parameter the attacker cannot guess.

The standard rule follows from condition 2: `GET` and `HEAD` must be safe and
idempotent. A link, an image tag or a prefetch must never change state.

### Synchronizer token

The server issues a random token bound to the user's session, embeds it in the
form or exposes it in a meta tag, and rejects any state-changing request whose
token does not match the one stored for that session.

| Property | Value |
| --- | --- |
| Server state | One token per session (or per request, rotated) |
| Attacker can read it? | No, unless the attacker can read your page (XSS) |
| Works without cookies? | Yes, if the token travels in the body or a header |
| Failure mode | A missing token in an API client, or a stale token after login |

The token must be compared in constant time and must be tied to the authenticated
session, not merely to "some session". A token that is issued before login and
accepted after login is a token for the wrong principal.

### Double submit

The server sets a random value in a cookie and requires the same value in a
request parameter or header. Because the attacker's page cannot read your
cookie (same-origin policy), it cannot put the matching value in the request.

| Property | Value |
| --- | --- |
| Server state | None |
| Attacker can read the cookie? | No, but they can *write* cookies for sibling domains unless you prevent it |
| Common hardening | `__Host-` cookie prefix, `Secure`, `Path=/`, no `Domain` attribute |
| Failure mode | A subdomain that can set cookies for the parent domain defeats it |

The cookie used for double submit is deliberately not `HttpOnly`: the page's own
script must read it to copy it into the header.

### SameSite

`SameSite` is a cookie attribute that tells the browser when to attach the
cookie to cross-site requests.

| Value | Sent on cross-site requests | Notes |
| --- | --- | --- |
| `Strict` | Never | The cookie is missing when the user arrives from an external link |
| `Lax` | Top-level navigations with safe methods (`GET`) | The browser default when the attribute is absent |
| `None` | Always | Requires `Secure`; this is what cross-site embeds need |

"Site" here is the registrable domain, not the origin: `a.example.com` and
`b.example.com` are same-site but cross-origin. That distinction matters.
`SameSite` does not protect against an attacker who controls a subdomain of your
domain, and it does not replace a token, because it is enforced by the browser
and older or unusual clients may not enforce it.

A cookie set with the attribute looks like this:

```http title="login response"
HTTP/1.1 200 OK
Set-Cookie: session=8f14e45fceea167a5a36dedd4bea2543; Path=/; Secure; HttpOnly; SameSite=Lax; Max-Age=3600
Set-Cookie: csrf=4c2a9f1b7e3d; Path=/; Secure; SameSite=Lax; Max-Age=3600
```

The session cookie is `HttpOnly` so script cannot read it. The CSRF cookie is
not, because the page's script must read it for the double-submit header.

A form and a fetch carrying the same token:

```html title="templates/settings.html"
<form method="post" action="/settings/email">
  <input type="hidden" name="_csrf" value="4c2a9f1b7e3d">
  <input type="email" name="email">
  <button type="submit">Update</button>
</form>
```

```js title="static/settings.js"
await fetch('/settings/email', {
  method: 'POST',
  credentials: 'same-origin',
  headers: {
    'content-type': 'application/json',
    'x-csrf-token': document.querySelector('meta[name=csrf]').content,
  },
  body: JSON.stringify({ email }),
});
```

The server checks the header (or form field) against the session's token before
acting:

```dart title="lib/settings/csrf_check.dart (illustrative)"
// Illustrative: plain Dart, not a Jetleaf API.
bool validCsrf(String? submitted, String? expected) {
  if (submitted == null || expected == null) return false;
  return constantTimeEquals(submitted, expected);
}
```

Use all three defenses together when you can: a synchronizer token as the real
check, `SameSite=Lax` as a second barrier, and a strict CORS policy so other
origins cannot read responses.

## CORS

CORS is how a server *relaxes* the same-origin policy for a specific origin. It
is a browser mechanism, negotiated with response headers. It grants nothing on
the server side.

### Simple versus preflight

A cross-origin request is "simple" (sent immediately) when it uses `GET`,
`HEAD` or `POST`, only CORS-safelisted headers, and only the content types
`text/plain`, `multipart/form-data` or `application/x-www-form-urlencoded`:

| Request | Sent immediately? | Why |
| --- | --- | --- |
| `GET /items` with no custom headers | Yes | Simple by definition |
| `POST /items` with `content-type: application/json` | No | `application/json` is not safelisted |
| `PUT /items/1` | No | `PUT` is not a simple method |
| `POST /items` with `x-csrf-token` | No | Custom header triggers a preflight |

Anything else triggers a preflight, an `OPTIONS` request the browser sends
before the real one:

```http title="preflight request"
OPTIONS /api/orders HTTP/1.1
Host: api.example.com
Origin: https://app.example.com
Access-Control-Request-Method: POST
Access-Control-Request-Headers: content-type, x-csrf-token
```

```http title="preflight response"
HTTP/1.1 204 No Content
Access-Control-Allow-Origin: https://app.example.com
Access-Control-Allow-Methods: GET, POST
Access-Control-Allow-Headers: content-type, x-csrf-token
Access-Control-Allow-Credentials: true
Access-Control-Max-Age: 600
Vary: Origin
```

The browser sends the real request only if the preflight answer permits the
method, the headers and (when credentials are involved) the origin.

Three details decide whether it works:

- `Access-Control-Allow-Origin: *` is not allowed together with credentials.
  You must echo the exact origin and send
  `Access-Control-Allow-Credentials: true`.
- The response must carry `Vary: Origin` (and `Vary: Access-Control-Request-Headers`
  when you echo those), or a cache serves one origin's answer to another.
- Reflecting any `Origin` you receive is equivalent to `*` with extra steps,
  and with credentials it is worse.

### What CORS does and does not protect

CORS protects the *reader*, not the server:

- It does not stop the request from reaching your server for simple requests.
  The browser sends it and only blocks the response from being read. That is
  why CSRF exists even with CORS configured: the side effect happened.
- It does not authenticate anyone. A request from an allowed origin is still
  an ordinary request; authorize it like any other.
- It does not protect non-browser clients. `curl`, a mobile app or another
  server ignore CORS completely, so any endpoint you expose must be safe without
  it.
- It does not protect against XSS on your own origin, because that script is
  already same-origin.

Preflight does add one useful property: for non-simple requests, a failed
preflight means the real request is never sent. That is why CSRF checks often
prefer a custom header, which forces a preflight, alongside the token check.

## XSS defeats every other defense

Cross-site scripting is the injection of attacker script into a page your
origin serves. Once it runs, there is no "other defense" left, because the
script is now *your page*. It can:

- read the DOM, including any CSRF token embedded in it;
- make same-origin requests with the user's cookies, so CSRF tokens and
  `SameSite` are irrelevant: it is not forging a request, it is making one;
- read `localStorage` and `sessionStorage`;
- rewrite the UI, for instance showing a fake password prompt;
- exfiltrate what it finds to any server, unless CSP restricts where it may
  send.

`HttpOnly` still helps: the script cannot read the session cookie's value. It
does not stop the script from using the session, because the browser attaches
the cookie to the script's requests too. Understand `HttpOnly` as containment
against theft, not as protection against action.

| Type | Where the payload comes from | Example |
| --- | --- | --- |
| Reflected | The current request | A search term echoed into the page unescaped |
| Stored | Persisted data | A comment rendered to every reader |
| DOM-based | Client-side code reading an untrusted source | `location.hash` written into `innerHTML` |

The real fix is context-aware output encoding: HTML text, attribute values,
JavaScript, URLs and CSS each need different escaping, and an auto-escaping
template engine is the default defense. Avoid `innerHTML`, `document.write` and
dynamic code construction. When you must render user HTML, sanitize it with an
allowlist of tags and attributes rather than a denylist of "bad" ones. CSP is a
mitigation that limits the damage when an injection slips through; it is not a
substitute for not injecting.

## Response headers

A small set of headers changes what the browser is willing to do with your
response. Send them from every route, including error pages.

```http title="baseline response headers"
Strict-Transport-Security: max-age=31536000; includeSubDomains
X-Content-Type-Options: nosniff
X-Frame-Options: DENY
Referrer-Policy: strict-origin-when-cross-origin
Permissions-Policy: camera=(), microphone=(), geolocation=()
```

### CSP

Content-Security-Policy tells the browser which sources may load which kinds of
content, and it is the strongest mitigation against XSS:

```http title="document response"
Content-Security-Policy: default-src 'self'; script-src 'self' 'nonce-r4nd0m'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'self'
```

| Directive | Restricts | Baseline |
| --- | --- | --- |
| `default-src` | Everything not covered below | `'self'` |
| `script-src` | JavaScript | `'self'` plus a per-response nonce |
| `style-src` | CSS | `'self'` |
| `img-src` | Images | `'self' data:` |
| `connect-src` | `fetch`, XHR, WebSocket | `'self'` |
| `object-src` | Plugins and `<object>` | `'none'` |
| `base-uri` | `<base href>` | `'none'` |
| `frame-ancestors` | Who may frame you | `'none'` |
| `form-action` | Where forms may submit | `'self'` |

`'nonce-r4nd0m'` must be a fresh random value per response, and every inline
script you legitimately need carries it. A static hash (`'sha256-...'`) works
for fixed inline scripts. `'unsafe-inline'` largely undoes `script-src`, and a
policy with it is documentation, not protection. You can roll a policy out with
`Content-Security-Policy-Report-Only`, which reports violations without blocking,
then switch to enforcement once the reports are clean.

CSP does not remove an injection. It removes the attacker's ability to run code
from an unapproved source, which is often enough to turn a serious bug into a
blocked one.

### HSTS

`Strict-Transport-Security` tells the browser to use HTTPS for this host for a
period, and to refuse plaintext:

| Attribute | Effect |
| --- | --- |
| `max-age=31536000` | Remember for one year |
| `includeSubDomains` | Apply to every subdomain, including ones you have not secured |
| `preload` | Submit to the browser's built-in list so the first visit is protected too |

The first visit is the gap: a browser that has never seen the header can still
be downgraded. Preload closes that gap. The header is only honored over HTTPS,
and a `max-age=0` removes the policy, so a misconfiguration can lock users out
of a host for a year. Test with a short `max-age` first. See
[Transport security](./transport-security.md) for the TLS side.

### X-Frame-Options

`X-Frame-Options: DENY` forbids framing entirely, and `SAMEORIGIN` allows it
only from your own origin. `ALLOW-FROM` is deprecated and not supported
consistently.

It is older than `frame-ancestors`, and `frame-ancestors` in CSP supersedes it
where supported. Send both for older clients, and prefer `frame-ancestors`
because it can express a list of origins.

### X-Content-Type-Options

`nosniff` stops the browser from guessing a content type. Without it, a file
served as `text/plain` that begins with HTML can be sniffed and rendered as
HTML, turning a user-uploaded text file into stored XSS. Pair it with a correct
`Content-Type` on every response, and serve user uploads from a separate origin
or with `Content-Disposition: attachment`.

### Referrer-Policy

Every navigation currently sends a `Referer` header by default, which can leak
URLs (including tokens in query strings) to other sites.

| Value | Sent cross-site |
| --- | --- |
| `no-referrer` | Nothing |
| `same-origin` | Full URL only for same-origin requests |
| `strict-origin` | The origin only, and nothing on a downgrade to HTTP |
| `strict-origin-when-cross-origin` | The origin cross-site, full URL same-site, nothing on downgrade |
| `unsafe-url` | The full URL always |

`strict-origin-when-cross-origin` is a sensible default. Use `no-referrer` on
pages whose URL is sensitive.

### Permissions-Policy

`Permissions-Policy` disables browser features for the page and its frames:

```http
Permissions-Policy: camera=(), microphone=(), geolocation=(), payment=(self)
```

`()` disables the feature for everyone, `(self)` allows only your origin, and
`(self "https://checkout.example.com")` allows a named origin too. It limits
exposure when an injection or a third-party frame is present; it does not
replace asking the user for permission in your own code.

## Clickjacking

Clickjacking is UI redress: the attacker loads your page in a transparent
`<iframe>` over their own content, positions it so a button of yours sits under
the user's cursor, and lets the user click it. The click is real, on your page,
by the user. The attacker merely chose which button.

This is why clickjacking survives CSRF tokens: the request is genuinely made by
the user's browser in the user's session, with the user's click. `SameSite` does
not help either, because the framed request is normal traffic to your origin.

Defenses:

1. `Content-Security-Policy: frame-ancestors 'none'` for pages that never need
   to be framed, and an explicit list for pages that do.
2. `X-Frame-Options: DENY` or `SAMEORIGIN` for older clients.
3. For widgets that must be embedded, keep the dangerous actions (delete,
   transfer, change password) out of the embeddable page, and require a
   deliberate confirmation on a page you do not allow to be framed.
4. Frame-busting JavaScript is not a defense. It can be blocked or defeated,
   and the header is the correct control.

Continue with [Sessions, cookies and tokens](./sessions-cookies-and-tokens.md)
for how cookies are scoped, [Transport security](./transport-security.md) for
TLS, and [Abuse prevention](./abuse-prevention.md) for limits on the requests
these defenses do not stop.
