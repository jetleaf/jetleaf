---
title: Logging in production
description: "Structured logs for deployed Jetleaf services: stdout, JSON, levels, correlation, what never to log, retention and cost."
---

# Logging in production

In a container, logs are an output stream, not a file. The platform collects stdout, ships it, indexes it and expires it. Your job is to make each line useful, cheap and safe.

For the logging facade itself see [Logging](../core-concepts/logging.md).

## Write to stdout

- Let the platform collect stdout and stderr.
- Do not write to a file inside an ephemeral container unless a volume is mounted and rotated.
- Keep startup and shutdown lines. They are the first thing you look for after a crash.

## Prefer structured output

```yaml title="resources/application-prod.yaml"
logging:
  type: json
  level: info
  show:
    timestamp: true
    location: false
logging.level.jetleaf.web: warn
logging.level.order-service: info
```

JSON lets the collector index by level, tag and message instead of regexing text. `pretty` is for your terminal; `flat` is for plain logs; `json` is for production.

## Levels

- `info` globally in production.
- `warn` for chatty framework tags.
- `debug` only for a specific tag, temporarily, with a reason.
- `trace` never in production.

A level change should not require a rebuild. Prefer a configuration override.

## Correlation

A request id is the cheapest debugging tool you have. Generate one at the edge if the platform does not, return it in a response header, and include it in log lines for the request.

Do not invent one per log line. One id per request, passed through the work.

## What to log

- Startup: version, active profile, bound port.
- Shutdown: signal received, resources closed.
- Failures: the operation, the identifiers, the exception and the stack trace.
- Slow operations: duration and the parameters that make it slow.
- Security events: login success and failure, authorization denial. Never the credential.

## What never to log

- Passwords, hashes, API keys, signing secrets.
- Full bearer tokens or cookies.
- Request bodies that may contain them.
- Personal data you do not need.

Redact at the source. A log line cannot be unshipped.

## Cost and retention

Logs are priced by volume and retention. High-volume `debug` lines cost more than they return. Keep short retention for noisy tags and longer for errors and audit lines.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Logs are missing | Written to a file in an ephemeral container | Log to stdout |
| The collector cannot parse them | Not JSON | Set `logging.type: json` |
| Volume is too high | Debug globally | Raise the level and scope overrides |
| A secret appears in logs | It was logged | Remove it and rotate the secret |
| No way to trace a request | No request id | Add one in a filter |
| Logs stop near shutdown | The logging subsystem closes | Capture what you need before close |
| Timestamps do not line up | Human-readable time or mixed zones | Use ISO timestamps and UTC |

For the filter that adds a request id, see [Middleware](../web/middleware.md).
