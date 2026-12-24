---
title: Security overview
description: The Security section hub: the two-package model, the concept, package, guide and reference groups, and where to start.
---

# Security overview

Security in Jetleaf decides who is making a request and what they are allowed to do. This section covers the ideas behind that decision, the two packages that implement it, task-oriented guides and an API reference.

## The two-package model

Security is split into two packages that you usually depend on together:

- **`jetleaf_security`** is the generic layer. It owns the identity model, the authentication managers and providers, the security context, password encoding, the JWT and JOSE primitives, the expression language, ACLs, and the OAuth2 client, resource-server and provider-verifier pieces. It does not know about HTTP.
- **`jetleaf_web_security`** is the HTTP layer. It owns the servlet-style filter chain, the `HttpSecurity` DSL, URL authorization rules, sessions and cookies, CSRF, CORS, security headers, form login, HTTP Basic, logout, remember-me, rate limiting and exception translation. It builds on `jetleaf_security`.

Because the split is by layer, an identity problem is usually in `jetleaf_security` and a request-handling problem is usually in `jetleaf_web_security`. The concepts group explains the vocabulary before either package names an API.

## Reading map

| Group | What it covers | Start with |
| --- | --- | --- |
| Concepts | Framework-independent ideas: fundamentals, threat modelling, credentials, access-control models, sessions, JWT and JOSE, OAuth2 and OIDC, password storage, TLS, browser security and abuse prevention. | [Security fundamentals](./concepts/security-fundamentals.md) |
| `jetleaf_security` | The generic package: context, authentication model, managers, authorization managers, expressions, exceptions, ACLs, users, tokens, JWT and JOSE, OAuth2, passwords. | [The jetleaf_security package](./jetleaf-security/index.md) |
| `jetleaf_web_security` | The HTTP package: DSL, filter chain and ordering, URL rules, CSRF, CORS, headers, request firewall, rate limiting, sessions, form login, Basic, remember-me and logout. | [The jetleaf_web_security package](./jetleaf-web-security/index.md) |
| Guides | End-to-end setups: JWT login, social login, database users, a full secured application, observability and testing. | [JWT login end to end](./integration/jwt-login.md) |
| Reference | Lookup tables: annotations, the API map, configuration, filter order and the glossary. | [Security annotations reference](./reference/annotations.md) |

## Where to start

- **New to the topic.** Read [Security fundamentals](./concepts/security-fundamentals.md), then [Threat modeling for web applications](./concepts/threat-model.md).
- **Adding login to an existing app.** Read [JWT login end to end](./integration/jwt-login.md), then [The HttpSecurity DSL](./jetleaf-web-security/http-security-dsl.md).
- **Choosing an access-control approach.** Read [Access control models](./concepts/access-control-models.md), then [URL authorization rules](./jetleaf-web-security/authorization-rules.md) and [Method security annotations](./jetleaf-security/method-security-annotations.md).
- **Verifying tokens from an identity provider.** Read [OAuth2 and OIDC](./concepts/oauth2-and-oidc.md), then [OAuth2 resource server](./jetleaf-security/oauth2-resource-server.md) and [Social login with OAuth2 and OIDC](./integration/social-login.md).
- **Storing passwords.** Read [Password storage](./concepts/password-storage.md), then [Password encoding](./jetleaf-security/password-encoding.md).
- **Looking for a specific type.** Use the [API map](./reference/api-map.md) and the [Security glossary](./reference/glossary.md).
