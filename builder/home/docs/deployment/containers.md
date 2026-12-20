---
title: Containers
description: "A multi-stage image for a Jetleaf service: generate AOT metadata, compile a native binary, copy resources, run as non-root and shut down gracefully."
---

# Containers

A Jetleaf service is a Dart executable plus its `resources/`. A good image is small, reproducible and runs as a non-root user.

The build has two stages: one with the Dart SDK that generates metadata and compiles, and one that only carries the binary and resources.

## The Dockerfile

```dockerfile title="Dockerfile"
FROM dart:stable AS build

WORKDIR /src

COPY pubspec.yaml pubspec.lock ./
RUN dart pub get

COPY . .
RUN dart run jetleaf_tools build
RUN dart compile exe bin/main.dart -o /out/server

FROM debian:bookworm-slim

RUN apt-get update \
  && apt-get install --no-install-recommends -y ca-certificates \
  && rm -rf /var/lib/apt/lists/*

COPY --from=build /out/server /app/server
COPY --from=build /src/resources /app/resources

RUN useradd --system --uid 10001 appuser
USER appuser
WORKDIR /app

EXPOSE 8080
ENTRYPOINT ["/app/server"]
CMD ["--jetleaf.profiles.active=prod", "--server.host=0.0.0.0", "--server.port=8080"]
```

Why each step matters:

- **Copy `pubspec` first.** Dependency resolution is cached until the lockfile changes.
- **Run `jl build` in the image.** The generated registry must exist before `dart compile exe`, and it must match the source in this image.
- **Compile in the build stage.** The runtime image does not need the SDK.
- **Copy `resources/`.** Configuration, templates and static assets are read at runtime.
- **Use a non-root user.** The process does not need root to bind 8080.

## .dockerignore

```text title=".dockerignore"
.git
.jetleaf
lib/_jetleaf
build
.dart_tool
node_modules
*.log
```

The generated `lib/_jetleaf/` is excluded because the image regenerates it. If you commit it deliberately, remove that line and skip the build step instead.

## Run it

```bash title="terminal"
docker build -t my-service:1.0 .
docker run --rm -p 8080:8080 \
  -e DATABASE_URL='postgres://user:pass@db:5432/app' \
  -e JWT_SECRET='change-me' \
  my-service:1.0
```

Secrets belong in the environment or a secret store, not in the Dockerfile.

## Shutdown

Jetleaf handles `SIGTERM` with an orderly shutdown. Docker sends `SIGTERM` to PID 1, so use an exec-form `ENTRYPOINT` (as above) rather than a shell form that swallows the signal.

Give the container enough time to drain:

```yaml title="docker-compose.yml"
services:
  api:
    image: my-service:1.0
    stop_grace_period: 30s
```

## Health checks

There are no actuator HTTP endpoints. Add a small controller if you need a probe:

```dart title="lib/health_controller.dart"
@RestController()
class HealthController {
  @GetMapping(path: '/health/live')
  Map<String, String> live() => {'status': 'UP'};
}
```

Then a `HEALTHCHECK` can call it, if the runtime image has a client such as `curl`.

## Image size and architecture

- The runtime image only needs the binary, `resources/` and CA certificates.
- Build for the architecture you deploy to. A binary compiled on ARM will not run on x86.
- For multi-architecture images, build each platform separately or use a buildx pipeline.

## Debugging a container

If the app starts but a template or config file is missing, check the working directory. `resources/` is resolved relative to the process, so it must be next to the binary or in the working directory your loader expects.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| `lib/_jetleaf/` is missing at compile time | The build step was skipped | Run `jl build` in the image |
| Config or templates are not found | `resources/` was not copied | Copy it and set the working directory |
| The port is unreachable | Bound to localhost | Pass `--server.host=0.0.0.0` |
| The container is killed after 10s | Shutdown takes longer than the grace period | Raise `stop_grace_period` |
| The binary fails with an exec error | Wrong architecture | Build for the target platform |
| Permission denied on start | The binary is not executable for the user | Fix ownership and mode |
| Secrets appear in `docker history` | They were passed as build args | Use runtime environment variables |

For production configuration see [Configuration](./configuration.md).
