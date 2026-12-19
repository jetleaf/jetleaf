---
title: Introduction
description: What Jetleaf is, how it compiles Dart to a native backend without runtime reflection, and where to go next.
slug: /intro
---

# Introduction

Jetleaf is an application framework for Dart. It provides dependency injection, component scanning, configuration, lifecycle management and CLI runners, plus optional HTTP, data and security layers. The programming model will be familiar if you have used Spring. Web services are one application type; command-line tools, workers and batch jobs use the same container.

It is built for ahead-of-time compilation. Dart native executables do not support `dart:mirrors`, so Jetleaf's tooling reads your source at build time with the Dart analyzer and generates plain Dart code: constructor calls, field setters, method invokers and route handlers. Your application imports that code, which keeps it reachable for the tree-shaker. Nothing is resolved by name at startup.

```dart
import 'package:jetleaf/jetleaf.dart';

@RestController('/api/greetings')
class GreetingController {
  @GetMapping(path: '/{name}')
  Map<String, String> greet(@PathVariable(value: 'name') String name) {
    return {'message': 'Hello, $name!'};
  }
}

@JetleafApplicationStarter()
class GreetingApplication {}

void main(List<String> args) async {
  await JetleafApplication.run(GreetingApplication(), args);
}
```

## What is in the framework

| Area | Package | What it gives you |
| --- | --- | --- |
| Core runtime | [`jetleaf_core`](https://pub.dev/packages/jetleaf_core) | IoC container, pods, lifecycle, environment, properties, events, logging, type conversion |
| Web | [`jetleaf_web`](https://pub.dev/packages/jetleaf_web) | HTTP server, REST controllers, routing, content negotiation, multipart, CORS, CSRF, exception advice |
| Data | [`jetleaf_data`](https://pub.dev/packages/jetleaf_data) | Repositories, derived queries, paging and sorting, transactions, migrations, SQL and document dialects |
| Serialization | [`jetson`](https://pub.dev/packages/jetson) | JSON, XML, and YAML mapping without reflection |
| Templates | [`jtl`](https://pub.dev/packages/jtl) | Jetleaf Template Language for server-rendered HTML |
| Security | [`jetleaf_security`](https://pub.dev/packages/jetleaf_security) | Authentication, JWT, OAuth2/OIDC, authorization, method security, password hashing |
| Scheduling | [`jetleaf_scheduling`](https://pub.dev/packages/jetleaf_scheduling) | `@Scheduled` tasks with cron, fixed-rate, fixed-delay, and periodic triggers |
| Retry | [`jetleaf_retry`](https://pub.dev/packages/jetleaf_retry) | Declarative retries, backoff policies, and `@Recover` fallbacks |
| Validation | [`jetleaf_validation`](https://pub.dev/packages/jetleaf_validation) | Constraint annotations and executable validators |
| Resources | [`jetleaf_resource`](https://pub.dev/packages/jetleaf_resource) | Caching, rate limiting, and key generation |
| Actuator | [`jetleaf_actuator`](https://pub.dev/packages/jetleaf_actuator) | Runtime monitoring: performance records, memory readings, process information |
| Tooling | [`jetleaf_tools`](https://pub.dev/packages/jetleaf_tools) | `jl` CLI, static AST scanner, resident compiler, AOT registry and proxy generation |

## How an application boots

<div class="boot-diagram">
<svg viewBox="0 0 900 400" role="img" aria-label="Jetleaf boot sequence">
  <defs>
    <marker id="boot-arrowhead" viewBox="0 0 6 6" refX="5" refY="3" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
      <path d="M0,0 L6,3 L0,6 z" class="boot-arrowhead" />
    </marker>
  </defs>
  <line x1="270" y1="65" x2="330" y2="65" class="boot-edge" marker-end="url(#boot-arrowhead)" />
  <line x1="570" y1="65" x2="630" y2="65" class="boot-edge" marker-end="url(#boot-arrowhead)" />
  <line x1="750" y1="100" x2="750" y2="165" class="boot-edge" marker-end="url(#boot-arrowhead)" />
  <line x1="630" y1="200" x2="570" y2="200" class="boot-edge" marker-end="url(#boot-arrowhead)" />
  <line x1="330" y1="200" x2="270" y2="200" class="boot-edge" marker-end="url(#boot-arrowhead)" />
  <line x1="150" y1="235" x2="150" y2="300" class="boot-edge" marker-end="url(#boot-arrowhead)" />
  <line x1="270" y1="335" x2="330" y2="335" class="boot-edge" marker-end="url(#boot-arrowhead)" />
  <line x1="570" y1="335" x2="630" y2="335" class="boot-edge" marker-end="url(#boot-arrowhead)" />
  <g>
    <rect x="30" y="30" width="240" height="70" class="boot-node" />
    <text x="46" y="52" class="boot-node-index">01</text>
    <text x="46" y="72" class="boot-node-text">main()</text>
    <text x="46" y="88" class="boot-node-sub">Entry point starts</text>
  </g>
  <g>
    <rect x="330" y="30" width="240" height="70" class="boot-node" />
    <text x="346" y="52" class="boot-node-index">02</text>
    <text x="346" y="72" class="boot-node-text">Load environment</text>
    <text x="346" y="88" class="boot-node-sub">Arguments, profiles, properties</text>
  </g>
  <g>
    <rect x="630" y="30" width="240" height="70" class="boot-node" />
    <text x="646" y="52" class="boot-node-index">03</text>
    <text x="646" y="72" class="boot-node-text">Scan components</text>
    <text x="646" y="88" class="boot-node-sub">Generated metadata is read</text>
  </g>
  <g>
    <rect x="630" y="165" width="240" height="70" class="boot-node" />
    <text x="646" y="187" class="boot-node-index">04</text>
    <text x="646" y="207" class="boot-node-text">Register pods</text>
    <text x="646" y="223" class="boot-node-sub">Definitions and conditions</text>
  </g>
  <g>
    <rect x="330" y="165" width="240" height="70" class="boot-node" />
    <text x="346" y="187" class="boot-node-index">05</text>
    <text x="346" y="207" class="boot-node-text">Create singletons</text>
    <text x="346" y="223" class="boot-node-sub">Wiring and post-construct</text>
  </g>
  <g>
    <rect x="30" y="165" width="240" height="70" class="boot-node" />
    <text x="46" y="187" class="boot-node-index">06</text>
    <text x="46" y="207" class="boot-node-text">Start server and runners</text>
    <text x="46" y="223" class="boot-node-sub">Web, CLI or worker</text>
  </g>
  <g>
    <rect x="30" y="300" width="240" height="70" class="boot-node" />
    <text x="46" y="322" class="boot-node-index">07</text>
    <text x="46" y="342" class="boot-node-text">Publish ready</text>
    <text x="46" y="358" class="boot-node-sub">Ready events and hooks</text>
  </g>
  <g>
    <rect x="330" y="300" width="240" height="70" class="boot-node" />
    <text x="346" y="322" class="boot-node-index">08</text>
    <text x="346" y="342" class="boot-node-text">Serve traffic</text>
    <text x="346" y="358" class="boot-node-sub">Requests or scheduled work</text>
  </g>
  <g>
    <rect x="630" y="300" width="240" height="70" class="boot-node" />
    <text x="646" y="322" class="boot-node-index">09</text>
    <text x="646" y="342" class="boot-node-text">Close context</text>
    <text x="646" y="358" class="boot-node-sub">Pre-destroy and cleanup</text>
  </g>
</svg>
</div></div>
</div>

Read [AOT compilation](./core-concepts/aot.md) for the mechanics behind component scanning and generated registries, or start with the [installation guide](./getting-started/installation.md).

## Requirements

- Dart SDK **3.9 or newer** for the runtime packages. The `jetleaf_tools` CLI currently requires Dart **3.13 or newer**.
- No external runtime. Applications are plain Dart processes or compiled executables.
- Any editor with Dart support. The `jl dev` command works with any editor and IDE.

## Where to go next

- **New to Jetleaf?** Follow [Installation](./getting-started/installation.md) and [Your first application](./getting-started/first-application.md).
- **Coming from Spring?** Read the [Platform](/platform).
- **Building an HTTP API?** Start with the [Web overview](./web/overview.md) and the tutorial [Guides](/guides).
- **Persisting data?** See [Data access overview](./data/overview.md).
- **Curious how it works?** Read [AOT compilation](./core-concepts/aot.md) and [Architecture](./reference/architecture.md).
