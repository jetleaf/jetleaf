---
title: Configuration properties
description: The Jetleaf configuration keys by subsystem, with the defaults documented by the framework and the ones that depend on the environment.
---

# Configuration properties

Every key Jetleaf reads comes from the environment: command line, environment variables, profile files and the base file, in that precedence order.

Where a default is part of the documented contract it is listed below. Where the framework picks a value internally, the cell says "implementation default" and the source is the authority.

## Application and server

| Key | Default | Purpose |
| --- | --- | --- |
| `server.host` | `localhost` | Bind address. Use `0.0.0.0` in a container. |
| `server.port` | `8080` | TCP port. `0` chooses an ephemeral port. |
| `server.context-path` | `/` | Prefix applied to every route. |
| `jetleaf.application.name` | Package name | Application name used in logs and autoconfiguration. |
| `jetleaf.application.type` | Detected | `web` or `cli`. Overrides detection. |
| `jetleaf.application.version` | From pubspec | Reported version. |
| `jetleaf.application.pid` | Process id | Reported process id. |
| `jetleaf.profiles.active` | None | Comma-separated active profiles. |
| `jetleaf.profiles.default` | `default` | Profiles used when none are active. |
| `jetleaf.disableautoconfiguration` | `false` | Turn off auto-configuration globally. |
| `jetleaf.getenv.ignore` | `false` | Suppress access to OS environment variables. |

## Banner

| Key | Default | Purpose |
| --- | --- | --- |
| `banner.location` | None | Banner asset to print at startup. |
| `banner.text` | None | Inline banner used when no asset matches. |

## Logging

| Key | Purpose |
| --- | --- |
| `logging.type` | `pretty`, `flat` or `json`. |
| `logging.level` | Minimum level: `all`, `trace`, `debug`, `info`, `warn`, `error`, `off`. |
| `logging.level.<tag>` | Per-tag level override. |
| `logging.enabled` | Global switch. |
| `logging.enabled.<tag>` | Per-tag switch. |
| `logging.steps` | Order of the parts in a line. |
| `logging.show.timestamp`, `logging.show.time-only`, `logging.show.date-only` | Timestamp shape. |
| `logging.show.level`, `logging.show.tag`, `logging.show.thread`, `logging.show.location` | Which parts to include. |
| `logging.show.emoji` | Emoji level markers. |
| `logging.use-human-readable-time` | Relative times. |
| `logging.file` | Also write to a file. |

## Web

| Key | Default | Purpose |
| --- | --- | --- |
| `jetleaf.web.cors.enabled` | `false` | Enable the CORS filter. |
| `jetleaf.web.cors.allowed-origins` | None | Comma-separated origins. |
| `jetleaf.web.cors.allowed-methods` | None | Allowed methods. |
| `jetleaf.web.cors.allowed-headers` | None | Allowed request headers. |
| `jetleaf.web.cors.exposed-headers` | None | Headers exposed to the browser. |
| `jetleaf.web.cors.allow-credentials` | `false` | Send credentials. Cannot combine with a wildcard origin. |
| `jetleaf.web.cors.max-age` | None | Preflight cache seconds. |
| `jetleaf.web.csrf.enabled` | `false` | Enable CSRF enforcement. |
| `jetleaf.web.csrf.header-name` | `X-CSRF-TOKEN` | Header carrying the token. |
| `jetleaf.web.csrf.parameter-name` | `_csrf` | Form parameter carrying the token. |
| `jetleaf.web.csrf.token-attribute-name` | `_csrf` | Request attribute holding the token. |
| `jetleaf.web.exception.throw-if-handler-not-found` | Implementation default | Fail instead of falling back when no handler matches. |
| `jetleaf.web.multipart.max.upload.size` | 50 MB | Whole multipart request. |
| `jetleaf.web.multipart.max.upload.size.per.file` | 10 MB | One file part. |
| `jetleaf.web.multipart.file.size.threshold` | 10 KB | Above this, parts go to disk. |
| `jetleaf.web.multipart.buffer-size` | 65536 | Read buffer in bytes. |
| `jetleaf.web.multipart.charset` | UTF-8 | Encoding for text parts. |
| `jetleaf.web.multipart.preserve.file.name` | `true` | Keep the client file name. |
| `jetleaf.web.multipart.upload.directory` | System temp | Where temporary parts are written. |
| `jetleaf.jetson.naming-strategy` | Implementation default | JSON naming strategy for web serialization. |
| `jetleaf.jetson.pretty-print` | Implementation default | Pretty JSON output. |
| `jetson.timezone` | System zone | Timezone used by Jetson date handling. |

## Data

| Key | Default | Purpose |
| --- | --- | --- |
| `jetleaf.data.ddl-auto` | `update` when a client and dialect exist | Schema synchronization: `none`, `validate`, `update`, `create`, `create-drop`, `generate`. |
| `jetleaf.data.migration.*` | See [Data configuration](../data/configuration.md) | Versioned migrations: locations, mode, history table, baseline, validation, placeholders, locking, generation. |
| `jetleaf.data.sql.init.*` | See [Data configuration](../data/configuration.md) | Non-versioned `schema.sql`/`data.sql` initialization after migrations. |

## Scheduling

| Key | Default | Purpose |
| --- | --- | --- |
| `jetleaf.scheduler.maxConcurrency` | `10` | Tasks running at once. |
| `jetleaf.scheduler.queueCapacity` | `1000` | Pending tasks queued. |
| `jetleaf.scheduler.timezone` | System zone | Default trigger zone. |
| `jetleaf.scheduler.name-prefix` | Implementation default | Prefix for task names. |

## Caching and rate limiting

| Key | Purpose |
| --- | --- |
| `jetleaf.cache.ttl` | Default cache entry TTL. |
| `jetleaf.cache.timezone` | Timezone for expiry. |
| `jetleaf.cache.eviction-policy` | Eviction policy for bounded caches. |
| `jetleaf.cache.maxEntries` | Maximum entries per cache. |
| `jetleaf.cache.enable.events` | Emit cache events. |
| `jetleaf.cache.enable.metrics` | Record cache metrics. |
| `jetleaf.cache.enable.auto-creation` | Create missing storage. |
| `jetleaf.cache.enable.fail-on-missing` | Fail when a configured cache is missing. |
| `jetleaf.rate-limit.timezone` | Timezone for windows. |
| `jetleaf.rate-limit.enable.events` | Emit rate-limit events. |
| `jetleaf.rate-limit.enable.metrics` | Record rate-limit metrics. |
| `jetleaf.rate-limit.enable.auto-creation` | Create missing storage. |
| `jetleaf.rate-limit.enable.fail-on-missing` | Fail when storage is missing. |

## Monitoring

| Key | Default | Purpose |
| --- | --- | --- |
| `jetleaf.monitor.interval` | `5000` ms | Memory sampling interval. |
| `jetleaf.monitor.interval.analytics` | `3600000` ms | Analytics computation interval. |
| `jetleaf.monitor.init.window.analysis.start` | `3` minutes | Start of the initial analysis window. |
| `jetleaf.monitor.init.window.analysis.end` | `13` minutes | End of the initial analysis window. |

For how these layers resolve, see [Configuration](../core-concepts/configuration.md).
