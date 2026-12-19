---
title: Architecture
description: "How the Jetleaf framework is put together: the core runtime, the AOT pipeline, the web, data and security subsystems, and how a request crosses them."
---

# Architecture

Jetleaf is a Dart application framework made of packages. One small core owns the container, the environment and the lifecycle. Everything else plugs into it: web, data, security, serialization, templating, scheduling, retry, caching, monitoring and the tooling.

This page is the map. Each subsystem has its own section for the detail.

## The layers

| Layer | Package or subsystem | Responsibility |
| --- | --- | --- |
| Core runtime | `jetleaf_core` | Container, pods, environment, events, lifecycle, logging, type system |
| AOT tooling | `jetleaf_tools` | Analyzer, code generation, proxies, resident VM, CLI |
| Web | `jetleaf_web` | HTTP server, dispatcher, controllers, filters, views, REST client |
| Data | `jetleaf_data` | Entities, repositories, queries, transactions, migrations, dialects |
| Security | `jetleaf_security` | Authentication, authorization, tokens, method security, passwords |
| Serialization | `jetson` | JSON, XML and YAML mapping |
| Templating | `jtl` | Jetleaf Template Language |
| Ecosystem | `jetleaf_validation`, `jetleaf_scheduling`, `jetleaf_retry`, `jetleaf_resource`, `jetleaf_actuator` | Constraints, scheduling, retries, caching, rate limiting, monitoring |
| Bundle | `jetleaf` | Entry point, application lifecycle and re-exports |

The bundle depends on the core and the tooling. The other packages are optional and are added as they are needed.

## The core runtime

An `ApplicationContext` is the runtime object. It owns:

- The **pod factory**: definitions, scopes, dependency resolution, instantiation and destruction.
- The **environment**: profiles and ordered property sources.
- The **event bus**: application events and typed listeners.
- The **lifecycle**: refresh, start, stop, close and the phase hooks.
- **Resource loading** and the type metadata used by `Class<T>`.

A **pod** is any object the container manages. A **pod definition** says how to build it and how to scope it. Definitions come from scanned stereotypes, `@Pod` methods in `@Configuration` classes, and programmatic registration.

The context is created and driven by `JetleafApplication`. It detects the `ApplicationType`, builds the environment, creates the context, refreshes it, runs the runners, and closes it on shutdown.

More in [Application context](../core-concepts/application-context.md) and [Dependency injection](../core-concepts/dependency-injection.md).

## The AOT pipeline

Dart native executables do not support `dart:mirrors`, and reflection defeats tree-shaking. Jetleaf therefore moves metadata work into the build:

1. `jl build` reads the package with the Dart analyzer.
2. It writes ordinary Dart registries: constructors, fields, methods, pods, types, SDK types and annotations.
3. It writes interception proxies for components that need method advice.
4. The entry point imports `lib/_jetleaf/main.dart` and passes `registerGeneratedArtifacts` to `JetleafApplication.run`.
5. `dart compile exe` compiles only what is reachable.

At runtime the generated code registers itself in `MaterializedLibrary`, and the container reads those tables. Nothing is looked up by name.

More in [AOT compilation](../core-concepts/aot.md), [Proxy generation](../tooling/proxy-generation.md) and [Packages](/packages).

## The web subsystem

The web package adds an HTTP server and a dispatch pipeline:

- The server binds the port and produces request and response objects.
- The filter chain runs around the whole request.
- The dispatcher finds a handler through the handler mapping.
- An adapter invokes it: annotated controller, framework handler, route DSL or web view.
- Argument resolvers build the method arguments.
- Message converters read and write bodies.
- Return value handlers write the response.
- Exception resolvers map failures to responses.
- Content negotiation picks the representation.

More in [Web overview](../web/overview.md).

## The data subsystem

The data package maps entities, derives queries, renders them through a dialect and executes them through a client:

- A repository is a generated proxy.
- A method name becomes a query model.
- The dialect renders it for the engine.
- The client executes it.
- Entity metadata maps rows back.
- The transaction interceptor delimits the work.

You supply the database client and register a dialect. More in [Data overview](../data/overview.md).

## Security

Security has two enforcement points: the web filter chain for URL rules, and generated method proxies for service-level checks. Providers authenticate, the security context carries the identity, and entry points or access-denied handlers shape `401` and `403`.

More in [Security overview](../security/overview.md).

## How a request crosses them

1. The server accepts a connection.
2. Security and other filters run.
3. The dispatcher matches a controller method.
4. Argument resolvers read the path, query, headers and body; Jetson converts the body.
5. Validation runs on a validated DTO.
6. The controller calls a service.
7. The service calls a repository inside a transaction.
8. The dialect renders a statement, the client executes it, and metadata maps the rows.
9. The controller returns an entity or a `ResponseBody`.
10. A return value handler negotiates and serializes the response with Jetson.
11. If anything throws, exception resolvers produce the error response.
12. Filters unwind and the server writes the bytes.

That single path touches most of the framework, which is why each subsystem documents its own slice of it.

## Design principles

- **One context.** Server, CLI, workers and functions share the same container and lifecycle.
- **Optional packages.** The core does not know what is installed. Web, data and security are added.
- **Generated over reflected.** Metadata is ordinary Dart, produced at build time.
- **Explicit types.** APIs that need type information take `Class<T>`, because the runtime cannot read it from a value.
- **Extension points.** `WebConfigurer`, `DataConfigurer`, `CacheConfigurer`, `RateLimitConfigurer` and `SchedulingConfigurer` are the supported places to change behavior.

## Build time versus runtime

| Work | When |
| --- | --- |
| Scan sources, record metadata | Build |
| Generate registries and proxies | Build |
| Tree-shake unreachable metadata | Build |
| Compile to a native executable | Build |
| Create pods and resolve dependencies | Startup |
| Match routes and handle requests | Runtime |
| Evaluate conditions and bind configuration | Startup |
| Schedule and retry | Runtime |

If something works in development but not in a compiled binary, the boundary above is where to look first.
