# JetLeaf Data benchmarks

Repeatable, dependency-light benchmarks for the JetLeaf Data stack
(`jetleaf_data`, `jetleaf_data_sql`, `jetleaf_data_mongo`). The goal is to make
performance claims measurable: every number in a report comes from this harness,
on the machine that ran it.

The harness has no pubspec of its own. It runs against the repository's existing
workspace resolution, so you run it from the repository root and it needs no
build step, no database and no generated AOT registry.

## Requirements

- Dart SDK `^3.9.0` (the version the workspace declares).
- Run from the repository root:

  ```bash
  cd /path/to/jetleaf
  ```

The benchmark files live in `benchmark/jetleaf_data/` and are picked up by the
root package configuration.

## Quick start

```bash
# List the suites
dart run benchmark/jetleaf_data/benchmark.dart --list

# Run everything with the default protocol
dart run benchmark/jetleaf_data/benchmark.dart

# Run two suites only
dart run benchmark/jetleaf_data/benchmark.dart --suite sql,mongo

# Shorter run while iterating
dart run benchmark/jetleaf_data/benchmark.dart --suite metadata --iterations 50 --warmup 10
```

## Suites

| Suite | What it measures |
| --- | --- |
| `metadata` | `EntityMetadata` construction, derived accessors (`getIdColumn`, insert/update/select column sets, property and name lookups, relationship lookup), attribute read/write, type conversion, naming strategies and `EntityRowMapper` hydration. |
| `repository` | `SimpleJetleafRepository` CRUD over an in-memory driver: insert/update, id and list reads, count/exists, delete and batch delete, paging, derived-query parsing, and execution of parsed trees (list/count/exists/delete). |
| `sql` | `renderQuery` for simple and nested criteria, count and delete rendering, INSERT/UPDATE/DELETE builders, `CREATE TABLE`, `CREATE INDEX`, `DROP TABLE`, column introspection and type mapping, for SQLite, PostgreSQL and MySQL. |
| `mongo` | `MongoCriteria`, `MongoUpdate` and `MongoAggregation` construction and `build()`, plus `MongoDialect` filter/sort/insert/update/id rendering. |
| `collection` | Managed collection synchronization in `DefaultPersistenceContext`: snapshot capture, added/removed diffing, and processing for one-to-many, many-to-many and element collections, plus a repository flush. |
| `schema` | `SchemaSnapshot` from entities, JSON round-trip, `SchemaDiffer` on identical/created/altered schemas, per-dialect DDL generation and migration script writing. |

Every suite is self-contained. Fixtures build entity metadata by hand and
register the field accessors the runtime needs, so no `jl build` output is
required.

## Options

| Option | Default | Meaning |
| --- | --- | --- |
| `--suite <names>` | all suites | Comma-separated suite names; repeatable. |
| `--iterations <n>` | `200` | Measured samples per benchmark. |
| `--warmup <n>` | `50` | Untimed calls before measuring. Warmup also stops after 250 ms once at least three calls ran, so slow operations do not stall the run. |
| `--target-micros <n>` | `200` | Minimum sample duration used to choose the batch size. |
| `--json <path>` | none | Write the results as a JSON baseline. |
| `--baseline <path>` | none | Compare this run against a saved baseline. |
| `--list` | - | List suites and exit. |
| `--help` | - | Print usage and exit. |

## How a benchmark is measured

For each benchmark the runner:

1. Runs warmup calls to let the JIT settle and caches fill.
2. Doubles a batch size until one batch takes at least `--target-micros`, so the
   stopwatch overhead is a small fraction of a sample.
3. Collects `--iterations` samples, timing one batch per sample.
4. Divides each sample by the batch size and reports per-operation latency.

The report shows, per benchmark:

| Column | Meaning |
| --- | --- |
| `ops/sec` | Throughput, `1e6 / mean` microseconds. |
| `p50` | Median latency. |
| `p95` / `p99` | Tail latency; the gap to `p50` is usually GC or JIT noise. |
| `mean` | Arithmetic mean latency. |
| `batch` | Operations per sample chosen by calibration. |

## Comparing against a baseline

Save a run, change the code, and compare:

```bash
# Save a baseline on the current checkout
dart run benchmark/jetleaf_data/benchmark.dart --json baseline.json

# After a change, compare against it
dart run benchmark/jetleaf_data/benchmark.dart --baseline baseline.json
```

The comparison matches benchmarks by name and prints two deltas:

- **ops/sec Δ**: positive means the new run is faster.
- **p95 Δ**: positive means the new run has a worse tail.

Baselines are machine- and load-dependent. Compare runs on the same host, with
the same Dart SDK and a quiet machine; do not compare numbers across machines.

## Reading the results honestly

- These benchmarks use an in-memory driver. They measure JetLeaf's own work
  (query building, binding, mapping, diffing, DDL text), not database or network
  latency.
- No AOT registry is loaded. Metadata is hand-built and field accessors are
  registered at runtime, which mirrors what generated code provides but skips the
  reflective annotation scan in `EntityMetadataBuilder`.
- Latency distributions are skewed. Prefer `p50`/`p95` over the mean for
  regressions, and re-run before trusting a single outlier.
- A single run is a snapshot, not a guarantee. The checked-in baseline in
  `BASELINE.md` documents one run and its host for reference only.

## Adding a suite

1. Create `src/suites/<name>_suite.dart` exporting a function that returns a
   `BenchmarkSuite`.
2. Build fixtures from `BenchFixtures` (or add entities to it) so metadata and
   field registration stay shared.
3. Register the suite in `benchmark.dart`'s list and in `_Options.allSuites`.
4. Document what each benchmark measures in its `description`.

Keep benchmark bodies repeatable: they run during warmup and many times while
sampling, so they must not depend on first-call-only state.
