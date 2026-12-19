---
title: Release notes
description: Where Jetleaf release notes live, how the packages are versioned, and what to check before upgrading.
---

# Release notes

Jetleaf publishes each package separately, so there is no single release note for the whole framework. This page explains where the notes are and how to upgrade safely.

## Where the notes are

| Source | What it has |
| --- | --- |
| pub.dev package pages | The changelog for each package, version by version |
| GitHub releases | Tags and release summaries for the repository |
| The repository changelog | Changes across packages for a release line |

Because the packages resolve together, read the changelog of every package you upgrade, not only `jetleaf`.

## Versioning

Each package follows semantic versioning on its own:

- Patch: fixes that do not change the API.
- Minor: new API, backward compatible.
- Major: breaking API changes.

A package can be on a different major than another. `jetleaf_security` is on 1.x while `jetleaf_web` is on 2.x. That is expected.

The SDK constraints matter too:

| Consumer | SDK |
| --- | --- |
| Runtime packages | `^3.9.0` |
| `jetleaf_tools` | `^3.13.0` |

An upgrade that raises an SDK constraint requires a newer Dart SDK, not only a newer package.

## Before you upgrade

1. Read the changelog of every package in the dependency set.
2. Run `dart pub outdated` and resolve the set together.
3. Run `dart pub get` at the workspace root, not inside a member.
4. Run `jl build`, because annotations and proxies may have changed.
5. Run the tests.
6. Compile once, because some problems only appear in an AOT binary.

## Upgrading

```bash title="terminal"
dart pub upgrade
jl build
dart test
dart compile exe bin/main.dart -o build/server
```

If an upgrade breaks at runtime, the usual causes are a version mismatch between packages, stale generated code, or a dependency that no longer supports AOT.

## After an upgrade

- Check the generated code is current: delete `.jetleaf/` and `lib/_jetleaf/` and rebuild.
- Check the `README` and the [installation page](../getting-started/installation.md) for SDK changes.
- If a package disappeared or was renamed, check the [packages page](/packages).

## Pinning

Pin the dependency set with the workspace lockfile and commit it. A deploy should use the versions that were tested, not whatever resolves on release day.
