---
title: Application types
description: "What ApplicationType controls: WEB starts an HTTP server, NONE runs your entry point. How it is detected, what stays alive, and how runners and exit codes fit."
---

# Application types

Jetleaf is not only a web framework. The same container runs an HTTP service, a command-line tool, a background worker or a serverless function. `ApplicationType` decides which outer runtime starts, and nothing else about your code.

## The two types

`ApplicationType` has two values:

| Type | Value | Runtime | Process stays alive |
| --- | --- | --- | --- |
| Web | `ApplicationType.WEB` | Embedded HTTP server | Until shutdown |
| CLI | `ApplicationType.NONE` | Your entry point and runners | Until the work completes or you stop it |

The enum value is `NONE`; `CLI` is its display name. It covers every non-web application: command-line tools, workers and functions.

## What the type changes

- Whether an HTTP server is started and bound to `server.port`.
- Whether the process is kept alive by the server after startup.
- Whether runners still execute. They do in both types; in a web app they run after the server starts listening.
- Which context implementation is created at bootstrap.

It does not change injection, configuration, events, AOP proxies or the lifecycle hooks. Those are the container.

## How the type is detected

The detection order is:

1. An explicit API call, `setApplicationType(...)`.
2. The `jetleaf.application.type` command-line argument or environment property.
3. `ApplicationType.WEB` when the web package is present.
4. `ApplicationType.NONE`.

The property is parsed case-insensitively against the enum names `WEB` and `NONE`. Any other value, including `cli` or `batch`, falls back to `NONE`.

In practice, importing `jetleaf_web` makes an application web. A CLI app that never imports it is a CLI app.

Force a type when the detection is wrong for your host:

```bash title="terminal"
dart run bin/main.dart --jetleaf.application.type=web
```

```dart title="bin/main.dart"
final app = JetleafApplication(MyApplication())
  ..setApplicationType(ApplicationType.NONE);
```

## The shapes you actually build

| Shape | Type | Keeps running because |
| --- | --- | --- |
| HTTP API | WEB | The server |
| CLI tool | NONE | A runner finishes |
| Worker | NONE | Scheduling or a queue subscription |
| Serverless function | NONE | The handler returns |

A worker is a CLI application whose work never ends on its own. A function is a CLI application whose context is created and closed per invocation.

For a non-web process that must stay alive without a runner or subscription, call `setKeepAlive(true)` on the application. It registers a `KeepAlive` listener that holds the process until the context is closed.

## Runners and exit codes

`CommandLineRunner` and `ApplicationRunner` run after the context is ready. Exit codes decide what the process reports to the shell or the platform:

```dart title="bin/main.dart"
void main(List<String> args) async {
  final context = await JetleafApplication.run(MyApplication(), args);
  if (context == null) return;
  await JetleafApplication.exit(context, []);
}
```

`exit` collects every `ExitCodeGenerator` pod plus the generators you pass, publishes `ExitCodeEvent` when the resulting code is non-zero, closes the context and returns the code.

## Testing each type

- For a web app, start on port 0 and call the server.
- For a CLI app, test the runner directly with fakes, and the compiled binary once.
- For a worker, test the job method, not the timer.
- For a function, test the handler with a sample event and assert that the context closes.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| A web server starts in a CLI tool | `jetleaf_web` is imported somewhere | Remove it, or force `ApplicationType.NONE` |
| A CLI exits immediately | No runner and no work keeping it alive | Add a runner or await the work |
| A runner never runs | It is not a registered pod | Check scanning |
| The exit code is always 0 | Nothing collects a generator | Use `JetleafApplication.exit` |
| Tests bind a real port | The web type is active | Use port 0 or force NONE |
| A worker stops after startup | Scheduling is not enabled | Add `@EnableScheduling` |
| A function hangs | The context is never closed | Close it per invocation |

The [first application](../getting-started/first-application.md) is a web example, and [lifecycle](../core-concepts/lifecycle.md) explains the phases each type follows.
