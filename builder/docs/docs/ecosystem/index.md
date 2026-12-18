---
title: Ecosystem overview
description: Supporting packages for JSON/XML/YAML mapping, templating, scheduling, retries, validation, security, caching, and monitoring.
---

# Ecosystem overview

Jetleaf is split into packages. You add the capabilities your service needs, and the core container wires them through the same pod, configuration, and AOT model.

| Package | Capability | Guide |
| --- | --- | --- |
| `jetson` | JSON, XML, and YAML object mapping, naming strategies, custom serializers | [Jetson](./jetson.md) |
| `jtl` | JTL template language for server-rendered HTML and emails | [JTL templates](./jtl.md) |
| `jetleaf_scheduling` | `@EnableScheduling`, `@Scheduled`, cron triggers, task scheduling | [Scheduling](./scheduling.md) |
| `jetleaf_retry` | `@Retryable`, backoff policies, `@Recover` | [Retry](./retry.md) |
| `jetleaf_validation` | Validation constraints on method parameters and fields | [Validation](./validation.md) |
| `jetleaf_security` | Authentication, authorization, JWT, OAuth2/OIDC, filter chains | [Security](./security.md) |
| `jetleaf_resource` | Declarative caching, cache eviction, rate limiting | [Caching and rate limiting](./resource.md) |
| `jetleaf_actuator` | Memory readings, performance tracking, monitoring reports | [Monitoring](./actuator.md) |

## Adding a package

All ecosystem packages work with the `jetleaf` bundle. Add the one you need:

```bash
dart pub add jetson jtl
dart pub add jetleaf_scheduling jetleaf_retry jetleaf_validation
dart pub add jetleaf_security jetleaf_resource jetleaf_actuator
```

Then import it:

```dart
import 'package:jetson/jetson.dart';
import 'package:jtl/jtl.dart';
import 'package:jetleaf_scheduling/jetleaf_scheduling.dart';
import 'package:jetleaf_retry/jetleaf_retry.dart';
import 'package:jetleaf_validation/jetleaf_validation.dart';
import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:jetleaf_resource/jetleaf_resource.dart';
import 'package:jetleaf_actuator/jetleaf_actuator.dart';
```

`pub` resolves the version that matches your SDK. If you pin versions, check the package's `pubspec.yaml` or the [installation page](../getting-started/installation.md) for the Jetleaf line you use. After adding annotation-based features such as `@Scheduled` or `@Validated`, run `jl build` so the generated AOT registry includes the new methods.

## How they work together

```mermaid
flowchart TB
    W["jetleaf_web<br/>Controllers, filters, REST client"]
    D["jetleaf_data<br/>Entities, repositories, transactions"]
    S["jetleaf_security<br/>Filter chains, JWT, method security"]
    J["jetson<br/>JSON / XML / YAML mapping"]
    T["jtl<br/>Views and templates"]
    R["jetleaf_resource<br/>Cache, rate limit"]
    SC["jetleaf_scheduling<br/>@Scheduled tasks"]
    RT["jetleaf_retry<br/>@Retryable"]
    V["jetleaf_validation<br/>Constraints"]
    A["jetleaf_actuator<br/>Monitoring and reports"]

    W --> J
    W --> T
    W --> D
    W --> S
    W --> R
    W --> V
    D --> V
    S --> J
    R --> A
    SC -. "runs any pod method" .-> D
    RT -. "wraps any pod method" .-> W
```

Typical combinations:

- **REST API**: `jetleaf_web`, `jetson`, `jetleaf_data`, `jetleaf_validation`, `jetleaf_security`.
- **Server-rendered site**: `jetleaf_web`, `jtl`, `jetleaf_validation`, with `jetleaf_security` form login or session authentication.
- **Background worker**: `jetleaf_scheduling`, `jetleaf_retry`, `jetleaf_data`, `jetleaf_actuator`.
- **API edge**: `jetleaf_web`, `jetleaf_security`, and `jetleaf_resource` for rate limiting.

## Next steps

- [Jetson object mapping](./jetson.md)
- [JTL templates](./jtl.md)
- [Security](./security.md)
- [Release notes](../release-notes.md)
