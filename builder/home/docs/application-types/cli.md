---
title: CLI applications
description: "The CLI runtime classes: JetleafApplication, ApplicationType, CommandLineRunner, ApplicationRunner, ApplicationArguments, ExitCodeGenerator and the exit-code pipeline."
---

# CLI applications

`ApplicationType.NONE` is the shape with no HTTP server. The context starts, your entry point and runners execute, the exit code is determined, and the context closes.

It is named `CLI` in the enum, but it covers command-line tools, migration jobs, workers and serverless functions.

## The classes

| Class or interface | Package | Role |
| --- | --- | --- |
| `JetleafApplication` | `jetleaf` | Bootstraps the app, creates the context, runs and exits. |
| `ApplicationType` | `jetleaf_core` | `WEB` or `NONE` (named CLI). |
| `CommandLineRunner` | `jetleaf_core` | `run(List<String> args)` after the context is ready. |
| `ApplicationRunner` | `jetleaf_core` | `run(ApplicationArguments args)` with parsed arguments. |
| `ApplicationArguments` | `jetleaf_core` | Raw args, option names and values, non-option args. |
| `ExitCodeGenerator` | `jetleaf_core` | Supplies one process exit code. |
| `ExitCodeExceptionHandler` | `jetleaf_core` | Maps an exception to an exit code. |
| `ExitCodeEvent` | `jetleaf_core` | Published while the code is being determined. |
| `ExitCodeGenerators` | `jetleaf_core` | Collects generators and computes the final code. |

## Runners

Both interfaces are plain pod contracts. `@Order(n)` decides their sequence, lower first.

```dart title="lib/report_runner.dart"
@Service()
@Order(10)
class ReportRunner implements CommandLineRunner {
  final ReportService _reports;

  ReportRunner(this._reports);

  @override
  Future<void> run(List<String> args) async {
    await _reports.generate(args);
  }
}

@Service()
@Order(20)
class AuditRunner implements ApplicationRunner {
  final AuditService _audit;

  AuditRunner(this._audit);

  @override
  Future<void> run(ApplicationArguments args) async {
    await _audit.record(args.getSourceArgs());
  }
}
```

Use `CommandLineRunner` when the raw list is enough, and `ApplicationRunner` when you want the parsed options.

## ApplicationArguments

```dart title="lib/audit_service.dart"
Future<void> record(ApplicationArguments args) async {
  final raw = args.getSourceArgs();
  final options = args.getOptionNames();

  if (args.containsOption('dry-run')) {
    // no writes
  }

  final values = args.getOptionValues('format');
  final format = (values == null || values.isEmpty) ? 'text' : values.first;
  // ...
}
```

- `getSourceArgs()` returns the exact strings passed to the application.
- `getOptionNames()` returns the names of `--` options, without the dashes.
- `containsOption(name)` tests whether one was supplied.
- `getOptionValues(name)` returns its values, or null.
- Positional arguments are exposed through the environment under `nonOptionArgs`.

The same argument list feeds the environment. That is why `--server.port=9090` or `--jetleaf.profiles.active=prod` work with no code.

## Exit codes

```dart title="lib/import_failure.dart"
class ImportFailure implements ExitCodeGenerator {
  final int code;

  const ImportFailure(this.code);

  @override
  int getExitCode() => code;
}

class ImportExceptionMapper implements ExitCodeExceptionHandler {
  @override
  int getExitCode(Exception exception) =>
      exception is FormatException ? 65 : 1;
}
```

`JetleafApplication.exit(context, generators)` collects the generators, publishes `ExitCodeEvent`, closes the context and returns the code. `ExitCodeGenerators` combines the results.

```dart title="bin/main.dart"
import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:my_tool/my_tool.dart';

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(MyApplication(), args);
  final code = await JetleafApplication.exit(context!, [const ImportFailure(2)]);
  exitCode = code;
}
```

Use `exitCode = code` rather than `exit(code)` so pending writes can flush.

You can also observe the event:

```dart title="lib/exit_logger.dart"
@EventListener()
void onExit(ExitCodeEvent event) {
  print('Exiting with ${event.getExitCode()}');
}
```

## Workers

A worker is a CLI app whose work does not end on its own. It stays alive because it has scheduled tasks or an open subscription, not because of the application type. Close them on shutdown or the process will not exit.

## Testing

Test the runner method directly with fakes. Test the compiled binary once for argument parsing and the exit code. The second test is what catches a tool that always exits 0.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| The process exits immediately | No runner and no pending work | Add a runner or await the work |
| The process never exits | A subscription, timer or pool is open | Close it on shutdown |
| An option is ignored | The runner does not read it | Parse it or use it as a property |
| An option is not in `getOptionNames` | It was passed positionally | Use `--name=value` |
| The exit code is always 0 | No generator is collected | Use `JetleafApplication.exit` |
| The exit code is unexpected | Several generators ran | Inspect `ExitCodeGenerators` |
| A runner is skipped | Order or registration | Check `@Order` and scanning |
| A scheduled worker stops | Scheduling is not enabled | Add `@EnableScheduling` |

For the type-selection rules see [Application types](./overview.md), and for scheduling see [Scheduling](../ecosystem/scheduling.md).
