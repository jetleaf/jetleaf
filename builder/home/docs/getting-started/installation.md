---
title: Installation
description: Install Jetleaf, add packages, and prepare a project for development and AOT builds.
---

# Installation

Jetleaf applications are standard Dart packages. You can scaffold one with the [Jetleaf Project Builder](https://create.jetleaf.hapnium.com) or set one up by hand.

## Requirements

| Tool | Version | Notes |
| --- | --- | --- |
| Dart SDK | `^3.13.0` | The runtime packages themselves require `^3.9.0`, but `jetleaf` depends on `jetleaf_tools`, which requires `^3.13.0`. |
| Git | Any recent version | Optional, for version control. |
| Editor | VS Code, IntelliJ, or Neovim | The `jl` CLI works independently of any editor extension. |

Check your SDK:

```bash
dart --version
```

## Install the CLI

The short command is optional, but it is the one used throughout the docs:

```bash
dart pub global activate jetleaf_tools
jl version
```

`dart pub global activate` installs the executable in the pub cache. If the shell cannot find `jl`, add the pub cache bin directory to `PATH`: `$HOME/.pub-cache/bin` on macOS and Linux, `%LOCALAPPDATA%\Pub\Cache\bin` on Windows.

## Add Jetleaf to an existing project

Add the framework and its tooling to `pubspec.yaml`:

```yaml title="pubspec.yaml"
name: my_api
description: A Jetleaf API.
version: 0.1.0

environment:
  sdk: ^3.13.0

dependencies:
  jetleaf: ^2.1.2
  jetleaf_web: ^2.1.2

dev_dependencies:
  jetleaf_tools: ^1.1.3
  test: ^1.29.0
```

Fetch dependencies:

```bash
dart pub get
```

Then generate the AOT registry for the first time:

```bash
dart run jetleaf_tools build
```

This creates the `.jetleaf/` build cache and the generated registry under `lib/_jetleaf/`. `lib/_jetleaf/` is generated output and should not be edited by hand. Add it to your ignore configuration if your team regenerates it in CI.

`lib/_jetleaf/main.dart` is a facade that re-exports `main/registry.g.dart`; it is not an executable entry point.

:::info
`dart run jetleaf_tools build` and `dart run jetleaf_tools:jl build` are equivalent. If you prefer the short `jl` command, install the CLI globally:

```bash
dart pub global activate jetleaf_tools
jl build
```
:::

## Verify the setup

```bash
dart --version
jl version
jl build
```

A successful `jl build` creates `lib/_jetleaf/` with the generated facade and registries. If that directory does not appear, a compiled production binary cannot start; development runs (`dart run`, `jl run`, `jl dev`) can still regenerate the registry on demand.

## Add optional packages

Add only the packages your application uses:

```bash
dart pub add jetleaf_scheduling jetleaf_validation jetleaf_retry
dart pub add jetleaf_data jetleaf_security jetleaf_resource
dart pub add jetleaf_actuator
```

| Package | Typical reason to add it |
| --- | --- |
| `jetleaf_web` | You are exposing HTTP or REST endpoints. |
| `jetleaf_data` | You need repositories, queries, transactions, or migrations. |
| `jetson` | You want annotation-driven JSON/XML/YAML mapping (pulled in by `jetleaf_web`). |
| `jtl` | You render HTML templates on the server. |
| `jetleaf_security` | You need authentication, JWT/OAuth2, or authorization. |
| `jetleaf_scheduling` | You run cron or background tasks. |
| `jetleaf_retry` | You want declarative retries with backoff. |
| `jetleaf_validation` | You validate request DTOs or method inputs. |
| `jetleaf_resource` | You need caching or rate limiting. |
| `jetleaf_actuator` | You want runtime monitoring: performance records, memory readings, process information. |

## Configuration basics

Configuration comes from `resources/` files in the project (and its dependencies): `application.yaml`/`.yml`, `.json`, `.properties`, `application*.dart` and `.env` files. Profile files use a `-` or `_` suffix (`application-dev.yaml`, `application_dev.yaml`) and are grouped by the active profile, `jetleaf.profiles.active` (or `jetleaf.profiles.default`).

The precedence, highest first, is: command-line arguments, VM system properties, OS environment variables, active-profile sources, the default-profile source, then other sources. Command-line arguments use `--key=value`. Placeholders `#{key:fallback}` and `${key}` resolve properties. [Project structure](./project-structure.md#configuration-and-resources) covers the layout and [Configuration properties](../reference/configuration-properties.md) the full rules.

## Application type and banner

`ApplicationType` has two values: `WEB` and `NONE` (a CLI or worker). Select one with `--jetleaf.application.type=web|none`, with `setApplicationType` in code, or let Jetleaf detect `WEB` when `jetleaf_web` is present.

The startup banner prints by default (`BannerMode.CONSOLE`); use `setBannerMode(BannerMode.OFF)` to silence it, or `banner.text` / `banner.location` to replace it.

## Editor setup

Use any editor with Dart support. `dart format .` and `dart analyze` work without an IDE, and an `analysis_options.yaml` that includes `package:lints/recommended.yaml` keeps the analyzer consistent across machines.

## Development workflow

During development, run your application through the Jetleaf VM manager for resident, fast reloads:

```bash
jl dev
```

The manager discovers entries annotated with `@JetleafEntry`/`@JetleafTest` (or starter files under `lib/`), warms the build cache, and parks one VM per entry. It does not serve requests by itself: start an entry with `jl run bin/main.dart`, and use `jl test`, `jl status` and `jl stop` for the rest. You can also start without the resident manager:

```bash
dart run bin/main.dart
```

In development mode Jetleaf automatically ensures the generated runtime metadata is available, so you rarely need to invoke the generator manually. Run `jl build` when you want a clean production manifest, or when generated code looks stale after a large refactor.

## Production build

Generate the production manifest:

```bash
jl build
```

Import the generated registrar in your entry point and pass it to `JetleafApplication.run`:

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:my_api/_jetleaf/main.dart';

void main(List<String> args) async {
  await JetleafApplication.run(
    MyApplication(),
    args,
    aotRegistrar: registerGeneratedArtifacts,
  );
}
```

Compile a native executable:

```bash
dart compile exe bin/main.dart -o build/server
./build/server
```

The binary is self-contained with respect to the Dart SDK: the target machine does not need Dart installed. It is not self-contained with respect to configuration and assets, which are read from disk at runtime, so ship `resources/` beside the binary (as the Dockerfile below does). A production binary without a generated registrar throws `MissingAotRegistrarException` at startup.

## Workspaces and monorepos

`jetleaf_tools` understands Dart pub workspaces. If your root `pubspec.yaml` declares a `workspace:`, running `jl build`, `jl dev`, or `jl proxy` from the workspace root fans out to every member sequentially. Each member keeps its own `.jetleaf/` and `lib/_jetleaf/` output.

## Container builds

A minimal multi-stage Dockerfile for a Jetleaf service:

```dockerfile title="Dockerfile"
FROM dart:stable AS build
WORKDIR /app

COPY pubspec.* ./
RUN dart pub get

COPY . .
RUN dart run jetleaf_tools build
RUN dart compile exe bin/main.dart -o /app/server

FROM debian:bookworm-slim
WORKDIR /app
COPY --from=build /app/server /app/server
COPY --from=build /app/resources /app/resources

EXPOSE 8080
CMD ["/app/server"]
```

See the [Deployment configuration](../deployment/configuration.md) for profiles, configuration, and health checks in production.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `jl: command not found` | The pub cache bin directory is not on `PATH` | Add it and restart the shell |
| An SDK version error | Dart is older than the packages require | Upgrade; tools need 3.13+ |
| `dart pub get` cannot resolve | SDK constraint or package version conflict | Align the constraints |
| `lib/_jetleaf/` is missing | The build was never run | Run `jl build` |
| A compiled binary will not run | Missing execute permission | `chmod +x` the file |
| A container binary fails on another machine | Different CPU architecture | Build on the target platform |
