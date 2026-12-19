---
title: Configuration
description: Profiles, property sources, @Value expressions, typed @ConfigurationProperty binding, and @Configuration classes.
---

# Configuration

Jetleaf externalizes configuration so the same binary can run in development, test, and production. Configuration comes from layered property sources, profile-specific files, environment variables, and command-line arguments.

## How configuration is assembled

The application builds a `ConfigurableEnvironment` from an ordered stack of property sources. Resolution walks that stack from highest to lowest priority and returns the first match. Placeholders are resolved through the same stack, which is why a command-line value overrides the same key in a file.

Three consumers read the environment:

- `@Value` resolves one expression at an injection point.
- `@ConfigurationProperty` binds a whole prefix to a typed object.
- Framework components read their own keys, such as `server.port` or `jetleaf.web.csrf.enabled`.

## Property sources and precedence

When an application starts, Jetleaf assembles an environment from the following sources, highest priority first:

1. Command-line arguments (`--server.port=9090`, `--jetleaf.profiles.active=prod`).
2. Environment variables (for example `SERVER_PORT=9090`).
3. Profile-specific resource files (`application-prod.yaml`, `application-prod.properties`).
4. Base resource files (`application.yaml`, `application.properties`, `application.json`).
5. Default values declared in code (`#{key:default}`).

A property found in a higher source shadows the same key in lower sources.

## Configuration files

Place files in `resources/` at the project root:

```text
resources/
├── application.yaml
├── application-dev.yaml
├── application-prod.yaml
└── banners/
    └── production.txt
```

```yaml title="resources/application.yaml"
server:
  port: 8080
app:
  name: Relay API
  greeting: Hello
database:
  url: postgres://localhost:5432/dev_db
  pool:
    max-size: 10
```

```yaml title="resources/application-prod.yaml"
server:
  port: 80
database:
  url: postgres://prod-cluster.internal:5432/prod_db
  pool:
    max-size: 40
```

Properties files use dotted keys:

```properties title="resources/application.properties"
app.greeting=Hello
server.port=8080
```

## Profiles

Profiles activate a named set of configuration files and conditional components. Activate them with:

```bash
# Command-line switch
dart run bin/main.dart --jetleaf.profiles.active=dev

# Multiple profiles
dart run bin/main.dart --jetleaf.profiles.active=dev,docker

# Or in application.yaml
```

```yaml title="resources/application.yaml"
jetleaf:
  profiles:
    active: dev
```

Profile files are merged over the base file: keys from `application-dev.yaml` replace individual keys from `application.yaml`; other base keys remain visible.

Use profiles to register environment-specific components:

```dart
@Service()
@Profile(['prod'])
class ProdDatabaseService implements DatabaseService { /* ... */ }

@Service()
@Profile(['dev', 'test'])
class InMemoryDatabaseService implements DatabaseService { /* ... */ }
```

See [Components and scanning](./components-and-scanning.md#conditional-components) for `@ConditionalOnProfile` and other conditions.

## Injecting individual properties with `@Value`

`@Value` resolves a single expression at an injection point:

```dart title="lib/configurable_worker.dart"
@Service()
class ConfigurableWorker {
  @Value('#{server.port:8080}')
  late int port;

  @Value('#{database.url}')
  late String dbUrl;

  @Value('#{app.name:Jetleaf}')
  late String appName;
}
```

- The placeholder syntax is `#{property.key}` or `#{property.key:default}`.
- Values are converted to the declared field or parameter type (`int`, `double`, `bool`, `Duration`, `DateTime`, enums, and collections).
- `@Value` works on fields and on method/constructor parameters.

### Relaxed binding

Field names match keys by convention. A field named `maxPoolSize` matches `max-pool-size`, and relaxed matching also accepts `maxPoolSize` and `MAX_POOL_SIZE`. Exact camelCase is tried first, then kebab-case, then snake_case.

## Typed binding with `@ConfigurationProperty`

For groups of related keys, bind a class to a prefix. Jetleaf populates fields from the environment, including nested objects, using type conversion.

```dart title="lib/server_config.dart"
@ConfigurationProperty(prefix: 'server')
class ServerConfig {
  late String host;
  late int port;
  late DatabaseConfig database;
}

class DatabaseConfig {
  late String url;
  late String username;
  late String password;
}
```

Given configuration such as:

```yaml title="resources/application.yaml"
server:
  host: 0.0.0.0
  port: 8080
  database:
    url: postgres://localhost:5432/app
    username: app
    password: secret
```

Field names map to kebab-case keys by convention: `maxSize` binds `max-size`, though relaxed matching also accepts `maxSize` and `MAX_SIZE`.

Options on `@ConfigurationProperty`:

| Attribute | Default | Effect |
| --- | --- | --- |
| `prefix` | `''` | Key prefix stripped before matching fields. |
| `ignoreUnknownFields` | `true` | Ignore keys under the prefix that do not match a field. |
| `validate` | `false` | Fail startup if a field has no matching property and no default. |

```dart title="lib/database_config.dart"
@ConfigurationProperty(prefix: 'database', validate: true)
class DatabaseConfig {
  late String url;
  late String username;
  late String password;
  int maxPoolSize = 10;
}
```

`@ConfigurationProperty` classes are pods: inject them into services or `@Configuration` methods.

```dart title="lib/database_health_check.dart"
@Service()
class DatabaseHealthCheck {
  final DatabaseConfig _config;

  DatabaseHealthCheck(this._config);

  bool isConfigured() => _config.url.isNotEmpty;
}
```

## Choosing between `@Value` and `@ConfigurationProperty`

Use `@Value` for one or two values, especially with a default. Use `@ConfigurationProperty` when several keys belong together, when you want validation, or when the same group is injected in more than one place.

Neither one is a replacement for the environment when a framework component owns the key. Do not redefine `server.port` in your own config class and expect the server to follow it.

## Configuration classes and `@Pod` factories

`@Configuration` classes declare pods programmatically. Use them for third-party objects you cannot annotate, or for wiring that needs conditional logic.

```dart title="lib/app_config.dart"
@Configuration()
class AppConfig {
  @Pod()
  @Primary()
  DataSource dataSource(DatabaseConfig config) {
    return DataSource(
      url: config.url,
      username: config.username,
      password: config.password,
    );
  }

  @Pod('createHttpClient')
  HttpClient httpClient(@Value('#{http.timeout:5000}') int timeoutMs) {
    return HttpClient()..connectionTimeout = Duration(milliseconds: timeoutMs);
  }
}
```

## Enabling optional modules

Feature packages ship `@Enable*` annotations that import their configuration:

```dart title="lib/app.dart"
@EnableScheduling()
@EnableResource()
@EnableCaching()
@EnableWebSecurity()
@JetleafApplicationStarter()
class MyApplication {}
```

Auto-configuration is enabled through `@JetleafApplicationStarter()`. You can disable it globally with `jetleaf.disableautoconfiguration=true` or exclude specific auto-configurations:

```dart title="lib/app.dart"
@EnableAutoConfiguration(exclude: [ClassType<SomeAutoConfiguration>()])
```

## Banner and application metadata

```yaml title="resources/application.yaml"
jetleaf:
  application:
    type: web
banner:
  location: resources/banners/production.txt
```

`banner.location` selects a banner asset to print on startup; `banner.text` supplies inline banner text when no asset matches. Toggle printing in code with `JetleafApplication.setBannerMode(BannerMode.OFF)`.

See [Configuration properties reference](../reference/configuration-properties.md) for the full key catalogue.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| `@Value` field is null | Missing key and no default | Add the property or `#{key:fallback}` |
| Bound object has no values | Wrong `prefix` | Match the YAML path exactly |
| Startup fails with `validate: true` | A field has no property and no default | Provide it or give the field a default |
| Profile file is ignored | Wrong file name | Use `application-<profile>.yaml` |
| Environment variable is not seen | Key mismatch | Use the exact property name or `Env<T>` |
| Conversion fails | The target type has no converter | Register a `Converter` |
| A secret is in git | It was put in a YAML file | Move it to the environment |
