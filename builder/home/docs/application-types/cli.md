---
title: CLI applications
description: "ApplicationType.NONE: runners, arguments, exit codes, keeping a worker alive, and how a CLI app differs from a web app."
---

# CLI applications

`ApplicationType.NONE` is the shape with no HTTP server. The context starts, your entry point and runners execute, the exit code is determined, and the context closes.

The enum value is `NONE` (`CLI` is its display name), and it covers command-line tools, migration jobs, workers and serverless functions.

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:my_tool/my_tool.dart';

void main(List<String> args) async {
  final context = await JetleafApplication.run(MyApplication(), args);
  if (context == null) return;
  await JetleafApplication.exit(context, []);
}
```

## The runner

`CommandLineRunner` receives the raw argument list. `ApplicationRunner` receives parsed `ApplicationArguments`.

```dart title="lib/my_application.dart"
@JetleafApplicationStarter()
class MyApplication implements CommandLineRunner {
  final ImportService _import;

  MyApplication(this._import);

  @override
  Future<void> run(List<String> args) async {
    await _import.run(args);
  }
}
```

Runners are ordinary pods. Dependencies are injected, and they run after the context is ready. In a web app they run after the server starts listening; in a CLI app they are the main work.

## Arguments

The same argument list feeds two systems:

- The **environment**, which treats `--key=value` as a configuration property. That is why `--server.port=9090` or `--jetleaf.profiles.active=prod` work without any code.
- Your **runner**, which receives the raw strings and can parse them however it wants.

Positional arguments are available through the environment under the `nonOptionArgs` key (comma-joined), and to an `ApplicationRunner` through `ApplicationArguments.getNonOptionArgs()`. A small tool can validate the list itself:

```dart title="lib/import_service.dart"
Future<void> run(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln('Usage: my_tool <file> [--dry-run]');
    exitCode = 64;
    return;
  }

  final file = args.first;
  final dryRun = args.contains('--dry-run');
  // ...
}
```

For more than a few flags, use a Dart argument-parsing package inside the runner.

## Exit codes

A process exit code tells CI, a scheduler or a shell what happened. Use `0` for success and a documented non-zero value for each failure class.

```dart title="lib/import_failure.dart"
class ImportFailure implements ExitCodeGenerator {
  @override
  int getExitCode() => 2;
}

// await JetleafApplication.exit(context, [ImportFailure()]);
```

`JetleafApplication.exit` collects generators, closes the context and returns the code; it publishes `ExitCodeEvent` only when the code is non-zero. You can also map exceptions to codes by implementing `ExitCodeExceptionHandler` (`int getExitCode(Exception exception)`).

## Workers

A worker is a CLI app whose work does not end on its own. It stays alive because it has scheduled tasks or an open subscription, not because of the application type.

- Add `@EnableScheduling` for timed work.
- Close subscriptions and schedulers on shutdown, or the process will not exit.
- Handle `SIGTERM` through the normal context shutdown.

## Testing

Test the runner method directly with fakes. Then test the compiled binary once for argument parsing and exit codes. The second test is what catches a tool that always exits `0`.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| The process exits immediately | No runner and no pending work | Add a runner or await the work |
| The process never exits | A subscription, timer or pool is still open | Close it on shutdown |
| `--flag` has no effect | The runner does not parse it | Read it in the runner, or use it as a property |
| A property flag is ignored | It has the wrong key | Check the exact property name |
| The exit code is always 0 | No generator is collected | Use `JetleafApplication.exit` |
| Arguments are missing | `main` did not forward `args` | Pass them to `run` |
| A scheduled worker stops | Scheduling is not enabled | Add `@EnableScheduling` |

For the type selection itself, see [Application types](./overview.md). For the scheduler, see [Scheduling](../ecosystem/scheduling.md).
