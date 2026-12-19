---
title: Exit codes
description: "The exit-code pipeline: ExitCodeGenerator, ExitCodeExceptionHandler, ExitCodeEvent, ExitCodeGenerators and JetleafApplication.exit."
---

# Exit codes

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
