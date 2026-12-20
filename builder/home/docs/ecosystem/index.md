---
title: Ecosystem overview
description: "How the supporting Jetleaf packages compose with the core: serialization, templating, validation, scheduling, retry, caching, rate limiting and monitoring."
---

# Ecosystem overview

The Jetleaf core is small on purpose. Everything beyond the container, the environment and the lifecycle is a package: web, data, security, serialization, templating, validation, scheduling, retry, caching, rate limiting and monitoring.

This page explains how those packages fit together. Each one has its own page for its API.

## The composition model

Every ecosystem package follows the same pattern:

1. Add the package to `pubspec.yaml`.
2. Import the library you need.
3. Enable its features, either automatically when the package is present, or with an `@Enable*` annotation.
4. Run `jl build` so its annotations, pods and proxies enter the generated metadata.

The core does not know which packages are installed. A package contributes its own pods and configuration, and the same application context wires them. That is why adding `jetleaf_security` installs a default filter chain (which denies by default until you define your own chains), and why adding `jetleaf_resource` changes nothing until you enable it.

## What each package contributes

| Package | Subsystem | Enable or import |
| --- | --- | --- |
| `jetleaf_web` | HTTP server, controllers, filters, views, REST client | Import; web auto-configuration |
| `jetleaf_data` | Entities, repositories, transactions, migrations | Import a dialect; data auto-configuration |
| `jetleaf_security` | Authentication, authorization, JWT, OAuth2, passwords | `@EnableWebSecurity`, `@EnableMethodSecurity` |
| `jetson` | JSON, XML and YAML mapping | Import; converters use it |
| `jtl` | Template language for HTML and email | Import; used by views and directly |
| `jetleaf_validation` | Constraint annotations and validators | Import; `@Validated` |
| `jetleaf_scheduling` | Cron, fixed-rate and fixed-delay tasks | `@EnableScheduling` |
| `jetleaf_retry` | Declarative retries and recovery | Import; `@Retryable` |
| `jetleaf_resource` | Caching and rate limiting | `@EnableResource` |
| `jetleaf_actuator` | Performance and memory monitoring | Import; `@Monitor` |

## How they depend on each other

```mermaid
flowchart TB
    C["jetleaf_core"]
    J["jetson"]
    T["jtl"]
    W["jetleaf_web"]
    S["jetleaf_security"]
    A["jetleaf_actuator"]
    D["jetleaf_data"]
    V["jetleaf_validation"]
    SC["jetleaf_scheduling"]
    RT["jetleaf_retry"]
    R["jetleaf_resource"]

    J --> C
    T --> C
    W --> J
    W --> T
    S --> W
    A --> J
    D --> C
    V --> C
    SC --> C
    RT --> C
    R --> C

    SC -. "wraps any pod method" .-> C
    RT -. "wraps any pod method" .-> C
    V -. "wraps any pod method" .-> C
    R -. "wraps any pod method" .-> C
```

The solid edges are compile-time dependencies from each package's `pubspec.yaml`. The dashed edges are behavior applied to arbitrary pod methods through proxies; they are shown against the core because that is where the container and proxy mechanism live.

## Cross-cutting packages and proxies

Validation, scheduling, retry, caching, rate limiting and method security all add behavior around a method call. They depend on generated proxies, which means:

- The target class must be proxyable: not `final`, `sealed`, `base` or a `mixin class`.
- The annotation must be processed, which usually means `@Enable*` plus `jl build`.
- A self-invocation bypasses the proxy, so the annotation does nothing.

If an annotation appears to be ignored, check the generated proxy before changing the annotation. The [proxy generation guide](/guides/guide/proxy-generation) explains the rules.

## Version alignment

The packages are published separately. Keep the Jetleaf line consistent across them, and let `pub` resolve the matching versions. A mixed set of versions is the usual cause of a pod that exists in one package and not another.

Check the package page on pub.dev or the [installation page](../getting-started/installation.md) when you pin versions.

## Choosing what to add

- A REST API needs `jetleaf_web`, `jetson` (through web), `jetleaf_data`, `jetleaf_validation` and `jetleaf_security`.
- A server-rendered site needs `jetleaf_web`, `jtl`, `jetleaf_validation`, and session-based security.
- A CLI or worker needs the core plus `jetleaf_scheduling`, `jetleaf_retry` and whichever data access it uses.
- An API edge adds `jetleaf_resource` for rate limiting and `jetleaf_actuator` for visibility.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Annotation has no effect | Missing `@Enable*` | Add the enabling annotation |
| Interceptor never runs | Stale build or a non-proxyable class | Rebuild and remove `final` |
| Pod is missing | Package version mismatch | Align the Jetleaf versions |
| Serialization fails | No converter for the media type | Register a converter or use Jetson |
| Template not found | Wrong template root or extension | Check the path |
| Scheduled task runs twice | More than one instance | Coordinate or run one scheduler |

The web layer is documented in [Web](../web/overview.md), persistence in [Data](../data/overview.md), and identity in [Security](../security/overview.md).
