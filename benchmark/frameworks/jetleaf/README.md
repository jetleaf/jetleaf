# Jetleaf reference implementation

The production Jetleaf app measured by the benchmark. It exposes the four
standardized endpoints with real framework machinery: stereotyped controllers,
injected services, JSON deserialization, and a bounded 20-connection PostgreSQL
pool.

## Structure

- `lib/benchmark_app.dart` — `@JetleafApplicationStarter` declaring the pool pod.
- `lib/controller/api_controller.dart` — the four REST endpoints.
- `lib/service/` — system, order, user and audit services.
- `lib/model/` — request/result models.
- `lib/main.dart` — `JetleafApplication.run(..., aotRegistrar: ...)`.
- `bin/main.dart` — stable compile entry point.
- `Dockerfile` — native AOT binary in a slim runtime image.

## Build and run locally

```bash
dart pub get
dart run jetleaf_tools build
dart compile exe bin/main.dart -o server
SERVER_PORT=8080 DB_HOST=localhost /path/to/server
```

The compiled binary requires the generated AOT registrar, so `jetleaf_tools
build` must run before compilation.

## Fairness notes

- No caching, no shortcut routing, no disabled DI.
- `/ping` resolves an injected `SystemService`.
- `/users/:id` is a real indexed primary-key read.
- `/audit` uses a real `runTx` transaction with `RETURNING id`.
- The pool is capped at exactly 20 connections.

## Verified locally

The compiled binary boots and serves `GET /api/v1/ping` →
`{"status":"ok"}` and `POST /api/v1/orders/validate` with real pricing. The two
database endpoints require the seeded PostgreSQL instance from `db/init.sql`.
The final Docker image keeps the project source tree because Jetleaf's AOT type
materializer needs it at runtime (see the roadmap's image-size caveat).
