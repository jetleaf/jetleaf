---
title: Glossary
description: The terms Jetleaf uses, from pod and context to AOT, proxy, dialect and zone.
---

# Glossary

Jetleaf uses some terms differently from other frameworks. "Pod" instead of "bean", "context" for the runtime, "dialect" for the database-specific layer. This page defines the ones you will meet in the docs.

| Term | Meaning |
| --- | --- |
| **Adapter** | The component that invokes a particular kind of handler, such as an annotated controller or a route DSL handler. |
| **Advice** | Code applied around a method or a handler. Controller advice maps exceptions; method advice wraps calls. |
| **Annotation metadata** | The records generated at build time for annotations on scanned declarations. |
| **AOT** | Ahead-of-time compilation. Dart is compiled to a native executable, with metadata generated at build time. |
| **Application type** | The outer runtime: `WEB` starts an HTTP server, `NONE` (CLI) does not. |
| **ApplicationContext** | The runtime object that owns pods, environment, events, resources and lifecycle. |
| **Argument resolver** | The component that turns request data into a handler method parameter. |
| **Authority** | A granted permission string, such as `ROLE_ADMIN` or `REPORT_READ`. |
| **Auto-configuration** | Framework configuration imported automatically when a package is present, usually conditional. |
| **Backoff** | The delay policy between retry attempts. |
| **Binder** | The part of the environment that converts string property values to Dart types. |
| **Broker** | An external message system. Jetleaf's event bus is in-process; a broker is a separate concern. |
| **Chain** | An ordered set of filters or security rules. Each link decides whether to continue. |
| **Class&lt;T&gt;** | An explicit runtime type token, used because AOT cannot read a value's type reflectively. |
| **Client** | A `DatabaseClient`, the execution boundary for statements. |
| **Component** | A class the container manages, usually marked by a stereotype. |
| **Component scan** | Discovery of stereotyped classes in a package scope from generated metadata. |
| **Condition** | A predicate that decides whether a definition is registered, such as a profile or a missing pod. |
| **Configuration property** | A typed class bound to a group of environment keys with `@ConfigurationProperty`. |
| **Connection pool** | A bounded set of database connections shared by the process. |
| **Constraint** | A validation rule, such as `@NotBlank` or a custom annotation. |
| **Content negotiation** | Choosing a response representation from `Accept`, `produces` and the available converters. |
| **Context path** | `server.context-path`, the prefix applied to every route. |
| **Controller** | A class whose methods handle requests. `@RestController` serializes returns; `@Controller` returns views. |
| **Converter** | A component that converts between types, for configuration or for request bodies. |
| **DataVersion** | The field used for optimistic locking, incremented on update. |
| **Delegate** | The real pod wrapped by a proxy. |
| **Dependency injection** | Supplying an object's dependencies from the container instead of constructing them itself. |
| **Derived query** | A repository method whose query is parsed from its name. |
| **Dialect** | The database-specific implementation that renders statements and DDL for one engine. |
| **Dispatcher** | The component that receives a request, finds a handler and drives the pipeline. |
| **DTO** | Data transfer object. A shape for moving data across a boundary. |
| **Entity** | A Dart class mapped to a table or a collection. |
| **Entity metadata** | The generated description of an entity: table, columns, id, relationships, indexes. |
| **Entry point** | In security, the component that writes a `401`. In CLI, the `main` function. |
| **Environment** | The object holding active profiles and ordered property sources. |
| **Event bus** | `ApplicationEventBus`, the in-process publisher of application events. |
| **Evict** | Remove an entry from a cache. |
| **Exception resolver** | The component that turns a thrown exception into a response. |
| **Extension** | A supported mechanism for changing framework behavior, such as `WebConfigurer`. |
| **Factory method** | A `@Pod` method in a `@Configuration` class that produces an object. |
| **Filter** | The outer request chain component. It runs before routing and around the whole exchange. |
| **Fixed delay** | Scheduling interval measured after the previous run finishes. |
| **Fixed rate** | Scheduling interval measured from the start of one run to the start of the next. |
| **Generated registry** | The Dart files under `lib/_jetleaf/` that register metadata at runtime. |
| **Group** | A validation tag that selects which constraints apply to a call. |
| **Handler adapter** | See adapter. |
| **Handler mapping** | The component that matches a request to a registered handler. |
| **Hot reload** | Applying source changes to a running development VM without a full restart. |
| **Hot restart** | Restarting the application contexts inside the warm VM, resetting in-memory state. |
| **HTTP message converter** | Reads request bodies and writes response bodies for specific media types. |
| **Idempotent** | Safe to repeat with the same result. Important for retries. |
| **Injection point** | A constructor parameter, field or method parameter the container fills. |
| **Interceptor** | A dispatcher-level hook around a matched handler, with access to its metadata. |
| **Isolate** | A Dart unit of concurrency with its own memory and event loop. |
| **Isolation** | The database transaction level: read committed, repeatable read, serializable. |
| **Jetson** | Jetleaf's object mapper for JSON, XML and YAML. |
| **JQL** | Jetleaf Query Language, a portable subset for declared queries. |
| **JTL** | Jetleaf Template Language, for server-rendered HTML. |
| **JWK set** | The published set of signing keys used to verify tokens from an identity provider. |
| **JWT** | A signed, compact claim set. Signed, not encrypted. |
| **Key generator** | The component that derives a cache key from a method invocation. |
| **Lifecycle** | The startup and shutdown phases, and the hooks attached to them. |
| **Listener** | A component that receives events, through `@EventListener` or an interface. |
| **MaterializedLibrary** | The runtime table set that generated code registers metadata into. |
| **Media type** | A content type such as `application/json`. |
| **Migration** | A versioned schema change applied and recorded by the migration runner. |
| **Multipart** | A request body carrying several parts, typically files and form fields. |
| **Naming strategy** | The rule that maps Dart field names to JSON keys (camel, snake, kebab). |
| **Native executable** | A compiled binary that does not need the Dart SDK on the target machine. |
| **Object mapper** | See Jetson. |
| **Optimistic locking** | Detecting concurrent updates by comparing a version column. |
| **Order** | The `@Order(n)` precedence for filters, listeners and injected collections. Lower runs first. |
| **Page / Pageable** | A slice of results plus its metadata, and the request that describes it. |
| **Path variable** | A URI template segment bound to a handler parameter. |
| **Placeholder** | A `#{key}` or `#{key:default}` expression resolved from the environment. |
| **Platform transaction manager** | The component that begins, commits and rolls back transactions. |
| **Pod** | A managed object in the Jetleaf container. The equivalent of a Spring bean. |
| **Pod definition** | The metadata that describes how to create and scope a pod. |
| **Pod factory** | The container that creates and manages pods. |
| **Primary** | The preferred candidate when several pods match a type. |
| **Principal** | The authenticated identity. |
| **Profile** | A named environment such as `dev` or `prod`, activating files and conditions. |
| **Projection** | A partial result shape, such as a map or a record, instead of a whole entity. |
| **Propagation** | How a transactional call joins or starts a transaction. |
| **Property source** | One layer of configuration: command line, environment, file, defaults. |
| **Prototype** | A pod scope that creates a new instance per request. |
| **Provider** | An `AuthenticationProvider` that validates a kind of authentication token. |
| **Proxy** | The generated wrapper that applies method advice around a pod. |
| **Qualifier** | A name used to choose one pod among several candidates. |
| **Query derivation** | Parsing a repository method name into a query model. |
| **Rate limit** | A cap on calls per identifier per window. |
| **Readiness / liveness** | Whether a service can serve traffic, versus whether the process is alive. |
| **Registrar** | The generated function that registers metadata, passed as `aotRegistrar`. |
| **Repository** | A persistence facade over an entity, backed by a generated proxy. |
| **Request matcher** | A predicate over a request, used to select paths, methods or host. |
| **Resident VM** | The warm development process managed by `jl dev`. |
| **Resolution** | Finding the value for an injection point: by qualifier, by type, primary, or failure. |
| **Resource** | An asset or file loaded through the framework, and the Jetleaf module for caching and rate limiting. |
| **Response body** | The return value written to the HTTP response, possibly with an explicit status. |
| **Retry** | Repeating a failed call under a policy, with backoff and optional recovery. |
| **Return value handler** | The component that turns a handler's return value into a response. |
| **Role** | An authority conventionally prefixed with `ROLE_`. |
| **Runner** | `CommandLineRunner` or `ApplicationRunner`, executing after the context is ready. |
| **Scope** | The lifetime of a pod: singleton, prototype or refresh. |
| **Security context** | The holder of the current authentication. |
| **Service** | A stereotype for business logic and orchestration. |
| **Session** | Server-side state keyed by a cookie, if the application is stateful. |
| **Shared package** | A pure Dart package used by both a Jetleaf server and a Flutter app. |
| **Singleton** | One instance per context, the default scope. |
| **Stereotype** | An annotation that marks a class as a component, such as `@Service`. |
| **Stream** | Dart's asynchronous sequence, the basis for reactive-style operators. |
| **Subsystem** | A cohesive area of framework functionality, such as the web subsystem. |
| **Template** | A JTL file rendered against a model, or a generic term for a reusable text source. |
| **Token** | A credential: an authentication token, an access token or a refresh token. |
| **Transaction** | A unit of work that commits or rolls back together. |
| **Tree-shaking** | The compiler removing unreachable code. Generated metadata must stay reachable. |
| **Trigger** | The scheduling rule that computes the next execution time. |
| **URI template** | A URL with named placeholders, expanded by the REST client. |
| **Validation report** | The result of validation: violations, their properties and messages. |
| **View / ViewContext** | The rendered representation, and the request data available to it. |
| **Warm VM** | A VM that keeps compiled libraries and resources for fast reloads. |
| **Web server factory** | The component that creates and configures the HTTP server. |
| **Worker** | A long-lived CLI application reacting to a schedule or a queue. |
| **Workspace** | A Dart pub workspace: one root resolving several member packages. |
| **Zone** | Dart's ambient execution context. Jetleaf binds request and transaction state to a forked zone across awaits. |
