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

<div class="boot-sequence">
  <div class="boot-step"><span class="boot-index">01</span><div><strong>main()</strong><p>Entry point starts</p></div></div>
  <div class="boot-step"><span class="boot-index">02</span><div><strong>Load environment</strong><p>Arguments, profiles, properties</p></div></div>
  <div class="boot-step"><span class="boot-index">03</span><div><strong>Scan components</strong><p>Generated metadata is read</p></div></div>
  <div class="boot-step"><span class="boot-index">04</span><div><strong>Register pods</strong><p>Definitions and conditions</p></div></div>
  <div class="boot-step"><span class="boot-index">05</span><div><strong>Create singletons</strong><p>Wiring and post-construct</p></div></div>
  <div class="boot-step"><span class="boot-index">06</span><div><strong>Start server and runners</strong><p>Web, CLI or worker</p></div></div>
  <div class="boot-step"><span class="boot-index">07</span><div><strong>Publish ready</strong><p>Ready events and hooks</p></div></div>
  <div class="boot-step"><span class="boot-index">08</span><div><strong>Serve traffic</strong><p>Requests or scheduled work</p></div></div>
  <div class="boot-step"><span class="boot-index">09</span><div><strong>Close context</strong><p>Pre-destroy and cleanup</p></div></div>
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
