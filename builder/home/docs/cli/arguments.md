---
title: Arguments
description: "ApplicationArguments: raw arguments, option names and values, non-option arguments, and how the same list feeds the environment."
---

# Arguments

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
