---
title: Web applications
description: "ApplicationType.WEB: the embedded server, the server web context, port binding, startup and shutdown, and how to combine it with data, security and scheduling."
---

# Web applications

`ApplicationType.WEB` is the long-running shape: an embedded HTTP server is started as part of the application, and the process stays alive until shutdown.

Choose it when the application answers requests: a JSON API, a server-rendered site, a webhook receiver, or a health endpoint next to a worker.

## How it starts

1. Detection sees `jetleaf_web` (or you set the type explicitly).
2. The context is created as a `ServerWebApplicationContext`.
3. The server factory binds `server.host` and `server.port`.
4. Filters, the dispatcher and the handler mapping are registered.
5. The server starts listening (inside context setup).
6. `@OnApplicationStarted` and the startup events run.
7. Runners execute after the server is listening.
8. On `SIGINT` or `SIGTERM`, the server closes with `force: true` (in-flight requests are not drained), pods are destroyed in reverse order, and the process closes.

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:my_app/my_app.dart';

void main(List<String> args) async {
  final context = await JetleafApplication.run(MyApplication(), args);
  if (context == null) return;
  await JetleafApplication.exit(context, []);
}
```

## The server web context

`JetleafApplication.run` returns a `ConfigurableApplicationContext`. For a web app it is a `ServerWebApplicationContext`, which exposes the running server:

```dart title="lib/server_info.dart"
final uri = (context as ServerWebApplicationContext).getWebServer().getUri();
print('Listening on $uri');
```

That is how a test on port 0 discovers the chosen port, and how a startup component logs the real address.

## Configuration

```yaml title="resources/application.yaml"
server:
  host: localhost
  port: 8080
  context-path: /

jetleaf:
  web:
    cors:
      enabled: false
    csrf:
      enabled: false
```

Bind to `0.0.0.0` inside a container, and `127.0.0.1` behind a same-host proxy. Use port `0` when you want the operating system to choose.

The `jetleaf.web.csrf.enabled` key belongs to the web layer's own CSRF filter, which is opt-in. The `jetleaf_security` filter chain enables CSRF by default, so a token API must disable it there explicitly with `csrf((csrf) => csrf.disable())`.

## Combining with other subsystems

The type only decides the outer runtime. Everything else composes normally:

- `jetleaf_data` repositories and transactions.
- `jetleaf_security` filter chains.
- `@Scheduled` tasks, which run alongside the server.
- Application events and lifecycle hooks.

A web app with a scheduler is still one context with one shutdown sequence.

## The deployment shape

A web application is a long-running process. In production it usually sits behind a reverse proxy or load balancer that terminates TLS, with the app bound to a private interface. It is a poor fit for a short-lived function.

## Testing it

Start on port 0 so parallel tests do not collide, and close the context:

```dart title="test/api_test.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/context.dart';
import 'package:my_app/_jetleaf/main.dart' show registerGeneratedArtifacts;
import 'package:my_app/my_app.dart';

final app = JetleafApplication(MyApplication())
  ..setBannerMode(BannerMode.OFF)
  ..setAotRegistrar(registerGeneratedArtifacts);

final context = await app.create(['--server.host=127.0.0.1', '--server.port=0']);
if (context == null) throw StateError('The application did not start');

final server = (context as ServerWebApplicationContext).getWebServer();
final base = server.getUri()!;

// call base.resolve('/api/articles')

await context.close();
```

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Address already in use | Another process holds the port | Change the port or stop it |
| The server is unreachable from another machine | Bound to localhost | Bind `0.0.0.0` |
| Requests return 404 | Stale generated routes | Rebuild |
| Runners never run | The server failed to start | Check the startup log |
| The process will not exit | A non-server resource is alive | Close pools and timers |
| Tests collide on a port | A fixed port | Use port 0 |
| A function deployment times out | The web type keeps the process alive | Use the CLI type for functions |

For the request pipeline itself, see [Web overview](../web/overview.md), including [HTTPS](../web/overview.md#https) and protocol upgrades. For the non-web shape, see [Application types](./overview.md).
