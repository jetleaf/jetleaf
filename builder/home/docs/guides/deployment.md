---
title: Deployment
description: Package a Jetleaf application for production — profiles, externalized configuration, secrets, logging, TLS, health checks, migrations, graceful shutdown, and containers.
---

# Deployment

A Jetleaf application compiles to an ordinary Dart AOT executable and listens on an HTTP port. Deploying it means controlling configuration, secrets, process lifecycle, and networking around that binary.

This guide uses the blog API from the [previous tutorial](./build-a-blog-api.md), but the steps apply to any Jetleaf web application.

## 1. Separate configuration by profile

Keep shared settings in `resources/application.yaml` and override environment-specific values in profile files:

```yaml title="resources/application.yaml"
server:
  host: 0.0.0.0
  port: 8080

jetleaf:
  application:
    name: blog-api

app:
  page-size: 20
```

```yaml title="resources/application-prod.yaml"
server:
  port: 8080

jetleaf:
  data:
    ddl-auto: validate

logging:
  type: json
  level: info
  show:
    timestamp: true
    location: false
```

Activate the profile at startup:

```bash
./build/blog-api --jetleaf.profiles.active=prod
```

You can define a default profile for cases where the operator does not pass one:

```yaml title="resources/application.yaml"
jetleaf:
  profiles:
    default: prod
```

Property precedence, highest first:

1. Command-line arguments (`--server.port=9090`, `--jetleaf.profiles.active=prod`).
2. DVM system properties (`System.getProperty()`).
3. OS environment variables (the property name is the lookup key, so pass values as `key=value` pairs or through `Env<T>` as shown below).
4. The active profile's `application-<profile>.yaml` / `.properties` files.
5. `application.yaml` / `application.properties`.
6. Defaults and `#{key:default}` fallbacks.

See [Configuration](../core-concepts/configuration.md) for the full property source behavior.

## 2. Externalize secrets

Never commit credentials, signing keys, or database passwords. There are two clean ways to inject them:

**Environment variables read explicitly with `Env<T>`:**

```dart title="lib/src/config/database_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

@Configuration()
class DatabaseConfig {
  @Pod()
  DatabaseDialect dialect() => const PostgreSqlDialect();

  @Pod()
  ConnectionPool connectionPool() {
    final url = Env<String>('DATABASE_URL').value();
    final maxConnections = Env<int>('DATABASE_POOL_SIZE', defaultValue: 20).value();

    return DefaultConnectionPool(
      clientFactory: () async => PgDatabaseClient(await openConnection(url)),
      configuration: PoolConfiguration(maxConnections: maxConnections),
    );
  }
}
```

`Env<T>('KEY').value()` throws a clear error when a required variable is missing; `valueOrNull()` returns `null` for optional values. Supported types are converted with the environment's conversion service.

**Command-line arguments or orchestrator-mounted config files:**

```bash
./build/blog-api \
  --jetleaf.profiles.active=prod \
  --server.port=8080
```

On Kubernetes, mount `application-prod.yaml` from a ConfigMap and secrets as environment variables read through `Env<T>`. Either way, keep the same image for every environment.

:::note
If your hosting platform only offers variables whose names cannot contain dots, read them through `Env<T>` and pass the values to beans programmatically. Dotted property keys still come from files and command-line arguments.
:::

## 3. Configure logging

The root `jetleaf` package exposes logging settings under `logging.*`:

| Property | Values | Default |
| --- | --- | --- |
| `logging.type` | `pretty`, `flat`, `json` | `pretty` |
| `logging.level` | `all`, `trace`, `debug`, `info`, `warn`, `error`, `off` | `info` |
| `logging.steps` | Ordered comma-separated list such as `timestamp, level, tag, message, error, stacktrace` | built-in order |
| `logging.show.timestamp` | `true` / `false` | `true` |
| `logging.show.time-only` | `true` / `false` | `false` |
| `logging.show.date-only` | `true` / `false` | `false` |
| `logging.show.level` | `true` / `false` | `true` |
| `logging.show.tag` | `true` / `false` | `true` |
| `logging.show.thread` | `true` / `false` | `false` |
| `logging.show.location` | `true` / `false` | `false` |
| `logging.show.emoji` | `true` / `false` | `true` |
| `logging.use-human-readable-time` | `true` / `false` | `false` |
| `logging.file` | File path | console only |
| `logging.enabled` | `true` / `false` | `true` |

Per-tag overrides let you quiet noisy components while keeping your own logs verbose:

```yaml title="resources/application-prod.yaml"
logging:
  type: json
  level: info
  show:
    location: false
logging.level.jetleaf.web: warn
logging.level.blog: debug
```

Use `pretty` or `flat` locally and `json` in production if your log aggregator parses structured lines. Write to files only when your process supervisor expects log files; containers normally log to stdout.

## 4. Terminate TLS at the edge or configure a security context

`IoWebServer` binds plain HTTP unless you supply an `IoWebServerSecurityContextFactory`. Most deployments terminate TLS at a reverse proxy, load balancer, or Cloudflare Tunnel and forward plain HTTP to the app on a private interface:

```text
Internet ── HTTPS ──▶ Cloudflare / load balancer ── HTTP (private) ──▶ Jetleaf :8080
```

Run the app on `127.0.0.1` or a private network address when a proxy runs on the same host or in the same cluster:

```yaml title="resources/application-prod.yaml"
server:
  host: 127.0.0.1
  port: 8080
```

For a direct TLS listener, register a security context factory pod. The factory creates Dart's `SecurityContext` with your certificate chain and private key; `shouldRequestClientCertificate()` controls mutual TLS:

```dart
@Configuration()
class TlsConfig {
  @Pod()
  IoWebServerSecurityContextFactory securityContextFactory() => MyTlsContextFactory(
        certificatePath: Env<String>('TLS_CERT_PATH').value(),
        privateKeyPath: Env<String>('TLS_KEY_PATH').value(),
        privateKeyPassword: Env<String>('TLS_KEY_PASSWORD').valueOrNull(),
      );
}
```

```dart
class MyTlsContextFactory implements IoWebServerSecurityContextFactory {
  final String certificatePath;
  final String privateKeyPath;
  final String? privateKeyPassword;

  MyTlsContextFactory({
    required this.certificatePath,
    required this.privateKeyPath,
    this.privateKeyPassword,
  });

  @override
  SecurityContext createContext() => SecurityContext()
    ..useCertificateChain(certificatePath)
    ..usePrivateKey(privateKeyPath, password: privateKeyPassword);

  @override
  bool shouldRequestClientCertificate() => false;
}
```

Even behind a proxy, keep `server.host` scoped to the proxy network. Never expose the plain HTTP port directly.

If the app sits behind a reverse proxy, make sure forwarded headers are handled consistently by the proxy. For CORS, register the public origins in your web/security configuration rather than allowing `*` with credentials. See [Middleware](../web/middleware.md) and [Security](../ecosystem/security.md).

## 5. Provide a health endpoint

`jetleaf_actuator` monitors the process in memory; it does not expose HTTP endpoints. Add a small controller for your platform's liveness and readiness probes:

```dart title="lib/src/controllers/health_controller.dart"
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

@RestController()
class HealthController {
  final DatabaseClient _client;

  HealthController(this._client);

  @GetMapping(path: '/health/live')
  Map<String, Object?> live() => {'status': 'UP'};

  @GetMapping(path: '/health/ready')
  Future<ResponseBody<Map<String, Object?>>> ready() async {
    try {
      await _client.execute('SELECT 1');
      return ResponseBody.of(HttpStatus.OK, {'status': 'UP'});
    } catch (error) {
      return ResponseBody.of(HttpStatus.SERVICE_UNAVAILABLE, {
        'status': 'DOWN',
        'reason': 'database',
      });
    }
  }
}
```

- **Liveness** answers quickly without dependencies; a failing liveness check should restart the process.
- **Readiness** checks dependencies such as the database; a failing readiness check removes the instance from rotation without restarting it.
- Do not expose internal details, stack traces, or hostnames on public endpoints. Restrict `/health/**` to the probe network or require authentication if it is public.

## 6. Manage schema migrations

Run schema changes as an explicit release step, not on every replica start. Keep `ddl-auto` disabled in production:

```yaml title="resources/application-prod.yaml"
jetleaf:
  data:
    ddl-auto: none
```

Apply migrations from a dedicated entry point, a startup runner guarded by a lock, or a deployment job:

```dart title="bin/migrate.dart"
import 'package:blog_api/blog_api.dart';
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

Future<void> main(List<String> args) async {
  final app = JetleafApplication(MigrateApplication())
    ..setBannerMode(BannerMode.OFF)
    ..setApplicationType(ApplicationType.NONE);
  final context = await app.create(args);
  if (context == null) return;

  try {
    final client = await context.getPod<DatabaseClient>('databaseClient');
    final dialect = await context.getPod<DatabaseDialect>('databaseDialect');
    final runner = MigrationRunner(client, dialect);
    final result = await runner.migrate([CreateBlogTables()]);
    print('Applied ${result.getApplied().length} migration(s).');
  } finally {
    await context.close();
  }
}
```

For PostgreSQL-backed deployments, run the migration job once and serialize concurrent jobs with an external lock or a single-replica job. Verify with `validate` before deployment if you want a hard guarantee that the schema is current. See [Migrations and schema management](../data/migrations.md) for runner APIs and checksum validation.

## 7. Handle shutdown cleanly

When the process receives `SIGINT` or `SIGTERM`, Jetleaf:

1. Stops accepting new requests and scheduled work.
2. Publishes stopping events and calls `@OnApplicationStopping`.
3. Destroys singleton pods (`@PreDestroy`, `@Cleanup`, `DisposablePod.onDestroy`), in reverse dependency order.
4. Publishes stopped events, closes logging, and exits.

In containers, give the process enough time to finish in-flight requests:

```yaml title="docker-compose.yml"
services:
  blog-api:
    image: blog-api:2.1.0
    stop_grace_period: 30s
```

Keep `@PreDestroy` cleanup fast and idempotent. Long-running background loops should check a shutdown flag and stop; use the lifecycle hooks covered in [Lifecycle](../core-concepts/lifecycle.md).

## 8. Build the production image

Compile the AOT executable in a build stage and copy only the binary and runtime resources into a minimal runtime image:

```dockerfile title="Dockerfile"
FROM dart:stable AS build

WORKDIR /src
COPY pubspec.yaml pubspec.lock ./
RUN dart pub get

COPY . .
RUN dart run jetleaf_tools build
RUN dart compile exe bin/main.dart -o /out/server

FROM debian:bookworm-slim

RUN apt-get update \
  && apt-get install --no-install-recommends -y ca-certificates \
  && rm -rf /var/lib/apt/lists/*

COPY --from=build /out/server /app/server
COPY --from=build /src/resources /app/resources

RUN useradd --system --uid 10001 appuser
USER appuser
WORKDIR /app

EXPOSE 8080
ENTRYPOINT ["/app/server"]
CMD ["--jetleaf.profiles.active=prod", "--server.host=0.0.0.0", "--server.port=8080"]
```

Notes:

- Run `jl build` (or `dart run jetleaf_tools build`) during the image build so `lib/_jetleaf/main.dart` exists before compilation. Commit nothing generated; rebuild it each time. See [AOT compilation](../core-concepts/aot.md).
- Copy `resources/` to the working directory (or next to the executable, depending on how your app resolves assets) so configuration files load at runtime. Confirm your resource loader sees `application-prod.yaml` by starting the image locally.
- Use a non-root user and pin the Dart base image for reproducible builds.
- The compiled binary is platform-specific; build on the same OS/architecture family as the runtime image.

Serve it behind the proxy:

```bash
docker run --rm -p 127.0.0.1:8080:8080 \
  -e DATABASE_URL='postgres://blog:secret@db:5432/blog' \
  blog-api:2.1.0
```

## 9. CI/CD checklist

A release pipeline should:

1. `dart pub get` in the application package.
2. `dart run jetleaf_tools build --test` so generated metadata is present and test entries are included in the manifest.
3. `dart test` (or `jl dev` + `jl test --all`) with a disposable database.
4. `dart analyze` and `dart format --output=none --set-exit-if-changed .` if you enforce formatting.
5. `jl build` then `dart compile exe bin/main.dart -o build/server`.
6. Apply migrations once as a release job.
7. Start the new version, wait for `/health/ready`, then shift traffic; keep the old version until probes pass.

Roll the binary forward and back by image tag. Configuration changes should be deployable without rebuilding; schema changes should be backward compatible for one release so the previous binary can still run during rollback.

## 10. Operational limits and failure behavior

- **Startup fails fast** on missing dependencies, unknown routes, and invalid configuration. Treat crash loops as configuration bugs, not transient failures.
- **Request failures** should be shaped by `@RestControllerAdvice` handlers. See [Error handling](../web/error-handling.md).
- **Outbound calls** need explicit timeouts and retries. Configure `RestClient` timeouts and apply `@Retryable` only to idempotent operations with bounded attempts. See [REST client](../web/rest-client.md) and [Retry](../ecosystem/retry.md).
- **Scheduled work** multiplies across replicas. Run schedulers on one instance, or use a coordination mechanism so each replica does not repeat the same job. See [Scheduling](../ecosystem/scheduling.md).
- **Rate limits and caches** live in process by default. For multiple replicas, back `CacheStorage` and `RateLimitStorage` with a shared store such as Redis. See [Caching and rate limiting](../ecosystem/resource.md).

## Next steps

- [Testing](./testing.md) — build a test suite that runs in CI.
- [Performance](./performance.md) — tune caches, queries, and monitoring.
- [Configuration properties reference](../reference/configuration-properties.md)
- [Security](../ecosystem/security.md)
