# `jetleaf_data_sql` offline example

A small command-line application that exercises the SQL dialect layer of
`jetleaf_data_sql` without a database server, a driver, or the generated AOT
registry.

It renders the same sample `User` mapping with PostgreSQL, MySQL/MariaDB and
SQLite so the dialect differences are visible side by side.

## Run it

From the package directory:

```bash
cd packages/jetleaf_data_sql
dart run example/main.dart
```

The process prints one section per demonstration and exits with code `0` when
every demo succeeds, or `1` when one throws.

## What it demonstrates

| Demo | File | Shows |
| --- | --- | --- |
| Entity metadata | `demo/metadata_demo.dart` | Table and identifier coordinates, every column with its property, physical name, Dart type and roles, the derived INSERT/UPDATE/SELECT sets, and the snake_case naming strategy. |
| Query rendering | `demo/query_demo.dart` | `SELECT` and `DELETE` criteria built from `PartCriterion`/`CompositeCriterion`, plus the `INSERT`, `UPDATE` and `DELETE` DML builders, rendered per dialect. |
| DDL generation | `demo/ddl_demo.dart` | `CREATE TABLE`, `CREATE INDEX`, `ALTER TABLE ... ADD COLUMN` and `DROP TABLE` per dialect. |
| Type mapping | `demo/type_mapping_demo.dart` | How Dart types (strings with and without length, numbers, booleans, dates, collections, version columns) become column types on each engine. |
| Migration script | `demo/migration_demo.dart` | A `SchemaDiff` between an older hand-written snapshot and the current `User` snapshot, written as a migration script for PostgreSQL and SQLite. |

## Layout

```text
example/
  main.dart                 # thin orchestrator: registers the demos
  domain/user.dart          # sample entity + its EntityMetadata description
  demo/*.dart               # one self-contained demonstration per topic
  support/demo.dart         # Demo value type, runner and output helpers
  support/dialects.dart     # the three dialects with display labels
```

## Notes

- Everything is rendered from `EntityMetadata`; no statement is executed.
- The metadata is assembled with the public `EntityMetadata` and
  `ColumnMetadata` constructors. `EntityMetadataBuilder` reads annotations
  through the AOT runtime registry, which plain `dart run` does not populate
  (that registry is produced by `jl build`). In an application, the builder
  produces the same descriptor from `@Entity`/`@Id`/`@Column` annotations.
- The parameter values for `endingWith`/`containing` include their `%`
  wildcards: the repository parameter binder normally adds them before the
  dialect renders the statement.
- SQLite uses type affinity, so booleans become `INTEGER` and dates and
  collections become `TEXT`; the converter registry restores the Dart types
  when rows are read back.
