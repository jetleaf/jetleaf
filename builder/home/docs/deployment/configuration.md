---
title: Configuration for deployment
description: "Externalized configuration in production: profiles, environment overrides, secrets, startup validation and an immutable image."
---

# Configuration for deployment

The point of externalized configuration is that one binary runs in several environments. The same compiled application should run locally, in CI, in staging and in production, with only the environment changing.

This page is about the production side of that promise. For the resolution rules themselves, see [Configuration](../core-concepts/configuration.md).

## The immutable artifact

Build once, deploy everywhere. Bake code and resources into the image or binary. Do not bake environment-specific values, and do not rebuild for each environment.

- Code, templates and static assets: in the artifact.
- Host, port, database URL, credentials, feature flags: in the environment.

If changing a value requires a rebuild, it is in the wrong place.

## Profiles per environment

```yaml title="resources/application.yaml"
server:
  port: 8080

jetleaf:
  profiles:
    active: dev
```

```yaml title="resources/application-prod.yaml"
server:
  host: 0.0.0.0
  port: 8080

jetleaf:
  data:
    ddl-auto: validate

logging:
  type: json
  level: info
```

Activate the profile from the platform:

```bash title="terminal"
./build/app --jetleaf.profiles.active=prod
```

Profile files should hold defaults that differ by environment. Values that change per deployment instance, such as a database URL or a secret, come from the environment.

## Precedence in practice

Command-line arguments beat environment variables, which beat profile files, which beat the base file. That gives each layer a clear job:

| Layer | Holds |
| --- | --- |
| Command line | Per-run switches: port, profile, debug |
| Environment | Secrets and per-instance values |
| Profile file | Environment-wide defaults |
| Base file | Local defaults |

## Secrets

Never commit a secret, and never log one. Read it from the environment:

```dart title="lib/database_config.dart"
@Configuration()
class DatabaseConfig {
  @Pod()
  DatabaseDialect dialect() => const PostgreSqlDialect();

  @Pod()
  String databaseUrl() => Env<String>('DATABASE_URL').value();
}
```

`Env<T>('KEY').value()` throws a clear error when the key is missing. `valueOrNull()` returns null for optional values.

## Validate at startup

Bad configuration should fail the process, not the first request. A `@ConfigurationProperty(validate: true)` class or a small `@PostConstruct` check does that:

```dart title="lib/app_properties.dart"
@ConfigurationProperty(prefix: 'app', validate: true)
class AppProperties {
  late String name;
  late Uri publicBaseUrl;
  int pageSize = 20;
}
```

A missing value stops startup with a message that names the field.

## Server binding

- In a container: `server.host: 0.0.0.0`, so the port is reachable.
- Behind a same-host proxy: bind `127.0.0.1`.
- Health checks: a controller you write, protected appropriately. The monitoring package does not expose HTTP endpoints.

## Logging

Set `logging.type: json` in production if your collector parses JSON, and keep `logging.level` at `info` unless a tag needs more. See [Logging](../core-concepts/logging.md).

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| A value differs from local | A profile file or environment overrides it | Print the resolved value at startup |
| Startup fails on a missing key | No default and no env value | Provide the env var or a default |
| A secret appears in logs | It was logged or included in an error | Remove it from log messages |
| The port is not reachable | Bound to localhost in a container | Bind `0.0.0.0` |
| The image differs per environment | Values baked at build time | Move them to the environment |
| Schema changes on deploy | `ddl-auto: update` | Use `validate` and migrations |
| Config works in shell, not in the service | The unit file has a different environment | Check the service's environment |

For a complete deployment walkthrough, see the [deployment guide](../guides/deployment.md).
