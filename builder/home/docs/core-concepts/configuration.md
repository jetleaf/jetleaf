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

When an application starts, Jetleaf assembles an environment from these sources, highest priority first:

1. Command-line arguments (`--server.port=9090`, `--jetleaf.profiles.active=prod`).
2. VM system properties.
3. OS environment variables.
4. Active-profile resource files, in the order the profiles are listed.
5. The default-profile source.
6. Every other property source, including inactive profile files.
7. Programmatic defaults registered through `DefaultPropertiesPropertySource` or `JetleafApplication.setDefaultProperties`.

A property found in a higher source shadows the same key in lower sources.

Two common misconceptions:

- An environment variable does **not** map to a dotted key. `SERVER_PORT=9090` is visible only as the literal key `SERVER_PORT`, because the environment source is a plain map with exact-key lookup. Use `--server.port=9090`, or `@Env('SERVER_PORT')`.
- Inactive profile files are still loaded and still contribute properties at low precedence. Profiles reorder sources; they do not gate them.

Within a profile tier, package precedence is: root application, then `jetleaf`, then other Jetleaf packages, then Dart, then others. An existing value wins. Nested maps are flattened to dotted keys, and comma-separated strings become lists unless they look like file paths.

Placeholder defaults such as `#{key:default}` are not a property source: they are applied by the placeholder resolver when the key is missing.

## Configuration files

Place files in `resources/` at the project root (or another resource root):

```text
resources/
├── application.yaml
├── application-dev.yaml
├── application-prod.yaml
└── banners/
    └── production.txt   # only used when banner.location points here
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

Supported formats are `.yaml`/`.yml`, `.json`, `.properties`, `application*.dart` and `.env` files. The YAML, JSON, properties and Dart parsers require the asset path to contain `/resources/`; `.env` files do not. Profile suffixes use `-` or `_` (`application-dev.yaml` or `application_dev.yaml`), and basenames other than `application` (such as `config-prod.yaml`) are also parsed.

## Profiles

Profiles activate a named set of configuration files and conditional components. Activate them with:

```bash
# Command-line switch
dart run bin/main.dart --jetleaf.profiles.active=dev

# Multiple profiles
dart run bin/main.dart --jetleaf.profiles.active=dev,docker
```

or in a file:

```yaml title="resources/application.yaml"
jetleaf:
  profiles:
    active: dev
```

Profile files are merged over the base file: keys from `application-dev.yaml` replace individual keys from `application.yaml`; other base keys remain visible. When several profiles are active, sources from the earlier profile in the list outrank later ones.

Use profiles to register environment-specific components:

```dart
@Service()
@Profile(['prod'])
class ProdDatabaseService implements DatabaseService { /* ... */ }

@Service()
@Profile(['dev', 'test'])
class InMemoryDatabaseService implements DatabaseService { /* ... */ }
```

`@Profile(['dev', 'test'])` requires **both** profiles; `@Profile.not([...])` requires none; `@ConditionalOnProfile([...])` requires any. See [Components and scanning](./components-and-scanning.md#conditional-components).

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

- The placeholder syntax is `#{property.key}` or `#{property.key:default}`. `${...}` is also accepted as a fallback.
- `@{}` references a pod, and `&{expression}` evaluates a registered pod expression. Non-string expressions are supported through `PodExpression`.
- `@Env('KEY', defaultValue: ...)` binds an environment value with the same machinery.
- Values are converted to the declared field type (`int`, `double`, `bool`, `Duration`, `DateTime`, enums, and collections).
- `@Value` is processed on writable fields. It is declared for parameters, but the core runtime processor does not resolve it on constructor or `@Pod` method parameters; only AOT-generated suppliers bind those. Prefer a field or a `@ConfigurationProperty` object when the code must work in both modes.
- A literal with no placeholder, or an unresolvable placeholder with no default, throws `IllegalArgumentException` at startup.

## Relaxed binding

Relaxed matching applies to `@ConfigurationProperty` fields, not to `@Value` (which uses the literal key). For a field named `maxPoolSize`, the binder tries, in order:

1. `maxPoolSize` (exact)
2. `max-pool-size` (kebab)
3. `max_pool_size` (snake, lower-case)

`MAX_POOL_SIZE` is not tried.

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

Options on `@ConfigurationProperty`:

| Attribute | Default | Effect |
| --- | --- | --- |
| `prefix` | `''` | Key prefix stripped before matching fields. |
| `ignoreUnknownFields` | `true` | When `false`, log a warning for each field that has no matching property. It does not inspect unknown keys under the prefix. |
| `validate` | `false` | Throw at startup for any field with no matching property. Dart initializer defaults and nullability do not satisfy it. |

```dart title="lib/database_config.dart"
@ConfigurationProperty(prefix: 'database', validate: true)
class DatabaseConfig {
  late String url;
  late String username;
  late String password;
  int maxPoolSize = 10; // still required when validate is true
}
```

How binding works:

1. The class is registered as a pod (by scanning or the AOT pod registry).
2. Before instantiation, the binder looks up `prefix.fieldName` for each field: exact, kebab, then snake.
3. A missing value for a complex field type creates a nested instance, whose own `prefix` is ignored - only its `validate`/`ignoreUnknownFields` are read.
4. Values are converted through the pod factory's conversion service.
5. The first constructor with parameters is used, arguments matched by parameter name; missing positional arguments become `null` and missing named arguments are omitted. Remaining writable fields are populated afterwards.
6. If `validate` is true, any still-missing field throws `IllegalStateException`.

`@ConfigurationProperty` is a specialized `@Configuration`, so its classes are pods: inject them into services or `@Configuration` methods.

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

Neither is a replacement for the environment when a framework component owns the key. Do not redefine `server.port` in your own config class and expect the server to follow it.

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

  @Pod(value: 'createHttpClient')
  HttpClient httpClient(Environment env) {
    final timeoutMs = env.getPropertyAs('http.timeout', Class<int>()) ?? 5000;
    return HttpClient()..connectionTimeout = Duration(milliseconds: timeoutMs);
  }
}
```

`@Pod` takes named parameters only: `value`, `autowireMode`, `initMethods`, `destroyMethods`, `enforceInitMethods` and `enforceDestroyMethods`.

One important default: `@Configuration` has `proxyPodMethods = true`, which forces every `@Pod` method's result to **singleton** scope, overriding even a method-level `@Scope('prototype')`. Set `@Configuration(proxyPodMethods: false)` if you need prototype factory methods.

## Enabling optional modules

Feature packages ship `@Enable*` annotations that import their configuration:

```dart title="lib/app.dart"
@EnableScheduling()
@EnableResource()
@EnableWebSecurity()
@JetleafApplicationStarter()
class MyApplication {}
```

Caching and rate limiting both come from `jetleaf_resource` via `@EnableResource()`; there is no `@EnableCaching`.

Auto-configuration is enabled through `@JetleafApplicationStarter()`. You can exclude specific auto-configurations:

```dart title="lib/app.dart"
@EnableAutoConfiguration(exclude: [ClassType<SomeAutoConfiguration>()])
```

`jetleaf.disableautoconfiguration` is a **list of package or class names**, not a boolean:

```properties
jetleaf.disableautoconfiguration[0]=jetleaf_web
```

The complementary `jetleaf.enableautoconfiguration` key also exists.

## Banner and application metadata

```yaml title="resources/application.yaml"
jetleaf:
  application:
    type: web
banner:
  location: resources/banners/production.txt
```

`banner.location` selects a banner asset to print on startup; `banner.text` supplies inline banner text when no asset matches. Toggle printing in code with an application instance: `app.setBannerMode(BannerMode.OFF)` (`BannerMode` is `CONSOLE` or `OFF`).

See [Configuration properties reference](../reference/configuration-properties.md) for the full key catalogue (that page is still a stub).

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Startup throws on a `@Value` placeholder | Missing key and no default | Add the property or `#{key:fallback}` |
| Bound object has no values | Wrong `prefix` | Match the YAML path exactly |
| Startup fails with `validate: true` | A field has no property | Provide the property; a Dart default does not help |
| Profile file is ignored | Wrong file name | Use `application-<profile>.yaml` or `application_<profile>.yaml` |
| Environment variable is not seen | Env keys are exact and not dotted | Use the literal key with `@Env`, or pass `--key=value` |
| Conversion fails | The target type has no converter | Register a `Converter` |
| A secret is in git | It was put in a YAML file | Move it to the environment |
