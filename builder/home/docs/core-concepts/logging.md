---
title: Logging
description: "The Jetleaf logging facade: tagged loggers, levels, output formats, per-tag overrides, files and what the framework logs during startup and shutdown."
---

# Logging

Jetleaf has its own logging facade. It is not `dart:developer` and not `package:logging`. A `Log` has a tag and a `canPublish` flag; the level and output format are configuration held globally. The framework logs through it: startup, active profiles, server binding, lifecycle phases and shutdown.

## Loggers and tags

Get a logger by tag and write to it:

```dart title="lib/order_service.dart"
import 'package:jetleaf_core/logging.dart';

final Log _log = LogFactory.getLog('order-service');

_log.info('Order created');
_log.warn('Retrying the payment provider');
_log.error('Import failed');
```

`LogFactory.getLog` returns a new `Log` each time; there is no logger registry. Output goes to the logger's own listener or the global one, and if neither is set nothing is emitted. `LogFactory.setGlobalLoggingListener(...)` installs one, which the framework does during bootstrap.

The tag is the unit you filter and configure, and matching is exact. The framework uses class names as tags (for example `DefaultMethodInterceptor`), so per-tag keys must use the exact same string. Pick one convention per application and stick to it.

## Levels

| Level | Config value | Use |
| --- | --- | --- |
| `TRACE` | `trace` | Very fine-grained flow |
| `DEBUG` | `debug` | Development detail |
| `INFO` | `info` | Normal milestones |
| `WARN` | `warning` | Something recoverable went wrong |
| `ERROR` | `error` | An operation failed |
| `FATAL` | `fatal` | The process cannot continue |
| `OFF` | `off` | Silence |

The level is named `WARNING`; configuration parsing matches the enum name, so use `warning`. One factory check compares the literal `warn` instead, so the two subsystems disagree on the spelling.

### How level filtering actually behaves

This is the part that surprises people:

- Global `logging.level` is currently **not applied**. Neither the logger factory nor the application listener reads it for filtering.
- `logging.level.<tag>` is an **exact-match selector** in the logger factory: setting a tag to `debug` allows only `DEBUG` for that tag, not "debug and above".
- The application listener treats the same value as a threshold, but its comparison is inverted relative to the name: a configured level drops messages *more severe* than it. With no per-tag level, the listener defaults to `INFO`, which means `WARN`, `ERROR` and `FATAL` are dropped while `TRACE`, `DEBUG` and `INFO` pass.
- `logging.enabled.<tag>` turns a tag off; it falls back to global `logging.enabled`.

Until this is fixed, verify what actually appears for a tag instead of assuming `warning` means "warning and above".

## Configuration

```yaml title="resources/application.yaml"
logging:
  type: flat_structured
  show:
    timestamp: true
    location: false
logging.level.order-service: debug
```

| Property | Purpose |
| --- | --- |
| `logging.type` | Output format: `flat`, `flat_structured`, `pretty`, `pretty_structured`, `prefix`, `fmt`, `simple` or `hybrid`. Default `flat`. |
| `logging.level` | Declared, but not applied to filtering. |
| `logging.level.<tag>` | Per-tag level (see the caveats above). |
| `logging.enabled` / `logging.enabled.<tag>` | Enable or disable output. |
| `logging.steps` | Order of the parts in a line, such as `timestamp, level, tag, message`. |
| `logging.show.timestamp` | Include the time. |
| `logging.show.time-only` | Show only the time. |
| `logging.show.date-only` | Show only the date. |
| `logging.show.level` | Include the level. |
| `logging.show.tag` | Include the tag. |
| `logging.show.thread` | Reserved: the printers currently emit a placeholder, not an isolate or thread id. |
| `logging.show.location` | Include `file:line`. |
| `logging.show.emoji` | Use emoji for levels. |
| `logging.use-human-readable-time` | Relative times such as "5 seconds ago". |
| `logging.file` | Redirect output to a file instead of the console. |
| `logging.file.<tag>` | Per-tag file path. |

There is no JSON printer. For a log collector use `flat_structured` or `pretty_structured`; `logging.type: json` is rejected by the parser and logging fails when it tries to format a record.

`logging.file` does not *also* write to the console: when it is set, console output is skipped and each record is appended, flushed and closed on the file. If the write fails, output falls back to the console.

Per-tag forms exist for `type`, `steps`, every `show.*` flag and `file`, not only for `level` and `enabled`.

## How a log line is produced

1. The call enters `LogFactory`, which checks the per-tag gates (`logging.enabled.<tag>`, `logging.level.<tag>`).
2. `ApplicationLoggingListener` applies its own enable and level checks, reads the format and step configuration, and builds a printer.
3. The tag's `Logger` (a `DefaultLoggingListener`, `INFO` by default) checks again.
4. The `LogPrinter` formats a `LogRecord`.
5. The line is printed, or appended to the configured file.

Filtering therefore happens at three stages, and the strictest one wins.

## Programmatic access

`LogProperties.instance` exposes the values the logger factory reads:

```dart title="lib/log_config.dart"
LogProperties.instance.setProperty('logging.level.api', 'debug');

final level = LogProperties.instance.getProperty('logging.level.api');
```

It affects only the `LogFactory` gates. It does not update the `Environment`, and it does not change the application listener's format, steps, file or threshold. Use it in tests or a small startup component, not in request handlers.

## Listening to log records

The listener contract is `LoggingListener.onLog(level, message, {tag, error, stackTrace})`. `DefaultLoggingListener` is the standard implementation, and `Logger` (with the global `console`) is a higher-level wrapper that holds a listener and can add more with `addListener`. The built-in printers are exported from `package:jetleaf_core/printers.dart`: `FlatPrinter`, `FlatStructuredPrinter`, `FmtPrinter`, `HybridPrinter`, `PrefixPrinter`, `PrettyPrinter`, `PrettyStructuredPrinter` and `SimplePrinter`.

To forward records to another sink, implement `LoggingListener` and install it globally:

```dart
LogFactory.setGlobalLoggingListener(MyForwardingListener());
```

A `Log(canPublish: false)` buffers records instead of emitting them; `publish()` flushes the buffer. `LogFactory.clearGlobalLoggingListener()` removes the global listener.

## What the framework logs

Startup prints the application name and type, the AOT or DILL mode, Jetleaf and Dart versions, the pid, the active and default profiles, and a "Started ... in N seconds" line. The web server adds binding, started, running-at-URI and shutdown messages. Shutdown logs its phases and then disposes the environment logging listener and cancels signal hooks; the global logging listener is not closed, and on a signal the process exits.

## Logging advice

- Log decisions and state changes, not every method entry.
- Include identifiers: order id, request id, tenant.
- Never log passwords, API keys, full tokens or request bodies that may contain them.
- Use `warn` for recovered failures and `error` for the ones that changed an outcome.
- Keep `debug` out of production unless a tag is scoped and temporary.

## When logging misbehaves

| Symptom | Cause | Fix |
| --- | --- | --- |
| Nothing is printed | No listener installed, `logging.enabled` is false, or the level is off | Install a listener and check both switches |
| `WARN`/`ERROR` never appear | The listener's inverted threshold (default `INFO`) drops them | Set and verify a per-tag level |
| Setting a tag to `debug` hides `INFO` | The factory treats the level as exact match | Expect only `DEBUG` for that tag |
| A tag's logs are missing | The tag differs from the configured one | Match the exact tag string |
| Logging throws on format | `logging.type` is `json` | Use `flat_structured` or `pretty_structured` |
| Console output disappears when a file is set | `logging.file` redirects rather than duplicates | Remove it to keep console output |
| The log file is empty | The path is not writable | Check the directory and permissions |
| Timestamps are odd | Human-readable time is on | Disable it |
| Logs stop during shutdown | Signal shutdown exits the process | Flush or capture earlier if you need late records |
