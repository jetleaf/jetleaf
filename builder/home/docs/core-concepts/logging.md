---
title: Logging
description: "The Jetleaf logging facade: tagged loggers, levels, output formats, per-tag overrides, files and what the framework logs during startup and shutdown."
---

# Logging

Jetleaf has its own logging facade. It is not `dart:developer` and not `package:logging`. A logger has a tag, a level and a structured output format, and the framework itself logs through it: startup, the active profiles, server binding, lifecycle phases and shutdown.

## Loggers and tags

Get a logger by tag and write to it:

```dart title="lib/order_service.dart"
import 'package:jetleaf_core/logging.dart';

final Log _log = LogFactory.getLog('order-service');

_log.info('Order created');
_log.warn('Retrying the payment provider');
_log.error('Import failed');
```

The tag is the unit you can filter and configure. Use one per subsystem, not one per class, so `logging.level.order-service` means something.

## Levels

| Level | Use |
| --- | --- |
| `trace` | Very fine-grained flow |
| `debug` | Development detail |
| `info` | Normal milestones |
| `warn` | Something recoverable went wrong |
| `error` | An operation failed |
| `fatal` | The process cannot continue |
| `off` | Silence |

Levels can be set globally (`logging.level`) and per tag (`logging.level.<tag>`). Enablement is separate: `logging.enabled.<tag>` turns a tag off without changing its level.

## Configuration

```yaml title="resources/application.yaml"
logging:
  type: json
  level: info
  show:
    timestamp: true
    location: false
  file: logs/app.log
logging.level.jetleaf.web: warn
logging.level.order-service: debug
```

| Property | Purpose |
| --- | --- |
| `logging.type` | Output format: `pretty`, `flat` or `json`. |
| `logging.level` | Minimum level to output. |
| `logging.steps` | Order of the parts in a line, such as `timestamp, level, tag, message`. |
| `logging.show.timestamp` | Include the time. |
| `logging.show.time-only` | Show only the time. |
| `logging.show.date-only` | Show only the date. |
| `logging.show.level` | Include the level. |
| `logging.show.tag` | Include the tag. |
| `logging.show.thread` | Include the isolate or thread id. |
| `logging.show.location` | Include `file:line`. |
| `logging.show.emoji` | Use emoji for levels. |
| `logging.use-human-readable-time` | Relative times such as "5 seconds ago". |
| `logging.file` | Also write to a file. |
| `logging.enabled` | Global switch. |

`pretty` is for a terminal, `flat` for plain text, and `json` for a log collector. Pick one per environment.

## Programmatic access

`LogProperties.instance` exposes the resolved values:

```dart title="lib/log_config.dart"
LogProperties.instance.setProperty('logging.level.api', 'debug');

final level = LogProperties.instance.getProperty('logging.level.api');
```

Use it in tests or in a small startup component that adjusts logging from the environment. Do not mutate levels from request handlers.

## Listening to log records

The logging subsystem defines a listener contract, so an integration can forward records to another sink without replacing the logger.

## Logging advice

- Log decisions and state changes, not every method entry.
- Include identifiers: order id, request id, tenant.
- Never log passwords, API keys, full tokens or request bodies that may contain them.
- Use `warn` for recovered failures and `error` for the ones that changed an outcome.
- Keep `debug` out of production unless a tag is scoped and temporary.

## When logging misbehaves

| Symptom | Cause | Fix |
| --- | --- | --- |
| Nothing is printed | `logging.enabled` is false, or the level is `off` | Check both |
| Too much output | Global level is `all` or `trace` | Set `info` and a per-tag override |
| A tag's logs are missing | The tag differs from the one configured | Match the exact tag string |
| JSON is not parsed by the collector | `logging.type` is not `json` | Set it |
| The log file is empty | The path is not writable | Check the directory and permissions |
| Timestamps are odd | Human-readable time is on | Disable it |
| Logs stop during shutdown | The logging subsystem closes at the end of shutdown | Flush or capture earlier if you need late records |
