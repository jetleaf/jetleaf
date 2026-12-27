# Changelog

All notable changes to `jetleaf_data_supabase` are documented here. The format
follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the package
follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed

- `SupabaseConfig` is registered directly as a `@ConfigurationProperty` pod.
  The auto-configuration no longer constructs it from a list of `@Value`
  parameters: the configuration-property processor binds `supabase.*` values,
  including `Duration` for `supabase.connection-timeout`.
- Removed the package-private duration parser; the shared
  `StringToDurationConverter` handles the `Duration` field.
- `SupabasePostgrestDatabaseClient` and `SupabasePostgresDatabaseClient` are
  now abstract contracts. The original constructors keep working as
  redirecting factories to the default implementations.
- Auto-configuration depends on the client abstractions and registers
  `DefaultSupabasePostgrestDatabaseClient`, `SupabasePostgrestGateway`,
  `DefaultSupabasePostgresDatabaseClientFactory` (through
  `SupabasePostgresDatabaseClientFactory`) only when no user pod of the
  contract type exists.

### Added

- `DefaultSupabasePostgrestDatabaseClient` and
  `DefaultSupabasePostgresDatabaseClient`.
- `SupabasePostgresDatabaseClientFactory` and
  `DefaultSupabasePostgresDatabaseClientFactory`, the per-session override
  point for the direct Postgres surface.
- `SupabasePostgrestConnectionFactory` accepts an optional client, and
  `SupabasePostgresConnectionFactory` accepts an optional client factory, so
  both can be built with replaced clients.

## [1.0.0] - 2026-12-22

### Added

- `SupabaseConfig`: shared, validated settings for the Postgres and PostgREST
  surfaces.
- Direct Postgres surface (`package:jetleaf_data_supabase/postgres.dart`):
  - `SupabasePostgresDatabaseClient` over the `postgres` package, with
    transactions, isolation levels, savepoints and generated-key capture.
  - `SupabasePostgresConnectionFactory`, a bounded lease pool with FIFO
    waiters and a configurable opener.
  - `SupabasePostgresDialectContributor` and `SupabasePostgresDataConfigurer`
    registering `PostgreSqlDialect` for Supabase.
  - `SupabasePostgresExceptionTranslator` mapping SQLSTATE codes to JetLeaf
    Data exceptions.
- PostgREST surface (`package:jetleaf_data_supabase/postgrest.dart`):
  - `SupabasePostgrestDatabaseClient`, a document-capable `DatabaseClient`
    over PostgREST.
  - `PostgrestGateway` and `SupabasePostgrestGateway`, the transport seam and
    its `supabase` package implementation.
  - `PostgrestFilter`, `PostgrestSort` and `PostgrestFilterEncoder` for
    translating JetLeaf document criteria.
  - `SupabasePostgrestConnectionFactory`.
  - `SupabasePostgrestExceptionTranslator`.
- `SupabaseAutoConfiguration` registering both surfaces conditionally from
  application properties, plus `SupabasePackageNames` registration with
  `DataPackageNames`.
- `resources/meta_config/resource_configure.yaml` for auto-configuration
  discovery.
- Example application and offline unit tests.
- PostgREST RPC support: `PostgrestRpcResult`, `PostgrestRpcShape` and the RPC call surface on `SupabasePostgrestDatabaseClient`, for invoking database functions through PostgREST.
