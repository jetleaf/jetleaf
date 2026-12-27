// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_supabase_config}
/// Immutable connection settings shared by both Supabase surfaces.
///
/// Supabase exposes the same project through two independent entry points:
/// the Postgres wire protocol (directly or through the pooler) and the
/// PostgREST HTTP API. Each surface needs a different subset of settings, so
/// this value object keeps both subsets in one place and validates only the
/// subset the surface about to connect actually uses.
///
/// ### Fields
/// | Surface | Settings |
/// | --- | --- |
/// | PostgREST | [url], [anonKey], [serviceKey], [schema] |
/// | Postgres | [host], [port], [database], [username], [password], [ssl] |
/// | Shared | [maxConnections], [connectionTimeout] |
///
/// ### Contract and invariants
/// - Instances are immutable and compare by value.
/// - It is a [ConfigurationProperty] class: the configuration-property
///   processor binds each field from `supabase.*`, supplying the final fields
///   through the constructor and converting each value to its field type
///   ([Duration] included). Registering the class as a pod is enough; no
///   `@Value` parameters are needed.
/// - Empty strings mean "not configured"; they are never sent to a server.
/// - [validateForPostgrest] and [validateForPostgres] throw
///   [IllegalArgumentException] before any network call when a required
///   setting is missing.
/// - Secrets ([anonKey], [serviceKey], [password]) are never included in
///   validation messages.
///
/// ### Example
/// ```dart
/// const config = SupabaseConfig(
///   url: 'https://abcd.supabase.co',
///   anonKey: 'anon-key',
///   host: 'db.abcd.supabase.co',
///   database: 'postgres',
///   username: 'postgres',
///   password: 'secret',
/// );
/// config.validateForPostgres();
/// ```
///
/// ### See Also
/// - `SupabasePostgresDatabaseClient`
/// - `SupabasePostgrestDatabaseClient`
/// {@endtemplate}
@ConfigurationProperty(prefix: SupabaseConfig.PREFIX)
final class SupabaseConfig with EqualsAndHashCode {
  /// {@template jetleaf_supabase_config_class}
  /// Reflective [Class] handle for [SupabaseConfig].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor. The handle records the
  /// represented type and the [PackageNames.DATA] package marker so the pod
  /// registry can identify this configuration without mirrors. It carries no
  /// instance and is never used to open a connection.
  ///
  /// ### See Also
  /// - [SupabaseConfig]
  /// {@endtemplate}
  static final Class<SupabaseConfig> CLASS = Class<SupabaseConfig>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_supabase_config_prefix}
  /// Configuration prefix, `supabase`.
  ///
  /// Every bindable field is `supabase.<kebab-case field name>`, so [host] is
  /// `supabase.host` and [anonKey] is `supabase.anon-key`. It is also the value
  /// of the [ConfigurationProperty] annotation, so binding and documentation
  /// share one source.
  /// {@endtemplate}
  static const String PREFIX = 'supabase';

  /// {@template jetleaf_supabase_config_url}
  /// Base URL of the Supabase project, for example
  /// `https://<ref>.supabase.co`.
  ///
  /// The PostgREST surface appends `/rest/v1` through [getRestUrl]; a trailing
  /// slash is tolerated. Empty when the application only uses direct Postgres.
  /// {@endtemplate}
  final String url;

  /// {@template jetleaf_supabase_config_anon_key}
  /// Publishable (anon) key used when no service key is supplied.
  ///
  /// It is sent as both the `apikey` header and a bearer token, which is what
  /// PostgREST expects. Treat it as a secret: it grants whatever Row Level
  /// Security policies allow for anonymous callers.
  /// {@endtemplate}
  final String anonKey;

  /// {@template jetleaf_supabase_config_service_key}
  /// Optional service-role key that bypasses Row Level Security.
  ///
  /// When non-empty it wins over [anonKey] in [getApiKey]. Use it only on a
  /// trusted server; it must never reach a client application.
  /// {@endtemplate}
  final String serviceKey;

  /// {@template jetleaf_supabase_config_host}
  /// Postgres host: `db.<ref>.supabase.co` for a direct connection or
  /// `<region>.pooler.supabase.com` for the Supavisor pooler.
  ///
  /// Empty when the application only uses PostgREST.
  /// {@endtemplate}
  final String host;

  /// {@template jetleaf_supabase_config_port}
  /// Postgres port.
  ///
  /// Defaults to `5432`, the direct and session-pooler port. Use `6543` for
  /// the transaction pooler, which does not support session-level features
  /// such as prepared statements across statements or `LISTEN`.
  /// {@endtemplate}
  final int port;

  /// {@template jetleaf_supabase_config_database}
  /// Postgres database name. A Supabase project uses `postgres`.
  /// {@endtemplate}
  final String database;

  /// {@template jetleaf_supabase_config_username}
  /// Postgres user.
  ///
  /// A direct connection uses `postgres`; the pooler uses
  /// `postgres.<project-ref>` (or a tenant user). Defaults to `postgres`.
  /// {@endtemplate}
  final String username;

  /// {@template jetleaf_supabase_config_password}
  /// Postgres password for [username].
  ///
  /// It may be empty when the server trusts the client (for example an
  /// authenticated proxy), which is why the validation methods do not require
  /// it. Never log this value.
  /// {@endtemplate}
  final String password;

  /// {@template jetleaf_supabase_config_ssl}
  /// Whether the Postgres connection must use TLS.
  ///
  /// Supabase requires TLS for both the direct endpoint and the pooler, so
  /// the default is `true`. Set it to `false` only against a local emulator.
  /// {@endtemplate}
  final bool ssl;

  /// {@template jetleaf_supabase_config_schema}
  /// PostgREST schema exposed to the API, `public` by default.
  ///
  /// It is sent as `Accept-Profile` for reads and `Content-Profile` for
  /// writes, so it must be one of the schemas enabled in the Supabase API
  /// settings.
  /// {@endtemplate}
  final String schema;

  /// {@template jetleaf_supabase_config_max_connections}
  /// Upper bound on physical connections a surface may open.
  ///
  /// The Postgres factory enforces it; the PostgREST factory reports it but
  /// does not need it because HTTP requests are stateless. Defaults to `10`.
  /// {@endtemplate}
  final int maxConnections;

  /// {@template jetleaf_supabase_config_connection_timeout}
  /// Maximum time to wait for a connection lease or an HTTP attempt.
  ///
  /// Used by the Postgres factory when its pool is exhausted. Defaults to
  /// thirty seconds.
  /// {@endtemplate}
  final Duration connectionTimeout;

  /// {@template jetleaf_supabase_config_constructor}
  /// Creates a configuration, taking a neutral default for every omitted
  /// setting.
  ///
  /// ### Parameters
  /// - [url]: Supabase project URL; defaults to an empty string.
  /// - [anonKey]: publishable key; defaults to an empty string.
  /// - [serviceKey]: optional service-role key; defaults to an empty string.
  /// - [host]: Postgres host; defaults to an empty string.
  /// - [port]: Postgres port; defaults to `5432`.
  /// - [database]: database name; defaults to `postgres`.
  /// - [username]: Postgres user; defaults to `postgres`.
  /// - [password]: Postgres password; defaults to an empty string.
  /// - [ssl]: whether to require TLS; defaults to `true`.
  /// - [schema]: PostgREST schema; defaults to `public`.
  /// - [maxConnections]: connection ceiling; defaults to `10`.
  /// - [connectionTimeout]: lease/request timeout; defaults to thirty
  ///   seconds.
  ///
  /// The constructor does not validate: a configuration may be built from
  /// environment values that are checked later by the surface that uses them.
  ///
  /// ### Example
  /// ```dart
  /// const config = SupabaseConfig(host: 'db.ref.supabase.co');
  /// ```
  /// {@endtemplate}
  const SupabaseConfig({
    this.url = '',
    this.anonKey = '',
    this.serviceKey = '',
    this.host = '',
    this.port = 5432,
    this.database = 'postgres',
    this.username = 'postgres',
    this.password = '',
    this.ssl = true,
    this.schema = 'public',
    this.maxConnections = 10,
    this.connectionTimeout = const Duration(seconds: 30),
  });

  /// {@template jetleaf_supabase_config_has_postgrest_credentials}
  /// Reports whether enough settings exist to talk to PostgREST.
  ///
  /// It is a pure check: it looks for a non-empty [url] and [getApiKey] and
  /// performs no I/O. Auto-configuration uses it to decide whether to register
  /// the PostgREST surface.
  ///
  /// ### Returns
  /// `true` when both a URL and a key are present.
  /// {@endtemplate}
  bool hasPostgrestCredentials() =>
      url.trim().isNotEmpty && getApiKey().isNotEmpty;

  /// {@template jetleaf_supabase_config_has_postgres_credentials}
  /// Reports whether enough settings exist to open a Postgres connection.
  ///
  /// It is a pure check: it requires a non-empty [host], [database] and
  /// [username]. The password is optional. Auto-configuration uses it to
  /// decide whether to register the direct Postgres surface.
  ///
  /// ### Returns
  /// `true` when the required Postgres settings are present.
  /// {@endtemplate}
  bool hasPostgresCredentials() =>
      host.trim().isNotEmpty &&
      database.trim().isNotEmpty &&
      username.trim().isNotEmpty;

  /// {@template jetleaf_supabase_config_get_api_key}
  /// Returns the key the PostgREST surface should send.
  ///
  /// [serviceKey] wins when it is non-empty because a server that was given a
  /// service key intends to bypass Row Level Security; otherwise [anonKey] is
  /// returned. The result may be empty when neither is set.
  ///
  /// ### Returns
  /// The trimmed service key, the trimmed anon key, or an empty string.
  /// {@endtemplate}
  String getApiKey() {
    final service = serviceKey.trim();
    return service.isNotEmpty ? service : anonKey.trim();
  }

  /// {@template jetleaf_supabase_config_get_rest_url}
  /// Returns the PostgREST base URL derived from [url].
  ///
  /// A trailing slash on [url] is removed before `/rest/v1` is appended, so
  /// both `https://ref.supabase.co` and `https://ref.supabase.co/` produce
  /// `https://ref.supabase.co/rest/v1`.
  ///
  /// ### Returns
  /// The REST endpoint, or `/rest/v1` when [url] is empty (which the
  /// validation methods reject first).
  /// {@endtemplate}
  String getRestUrl() {
    final base = url.trim().replaceFirst(RegExp(r'/+$'), '');
    return '$base/rest/v1';
  }

  /// {@template jetleaf_supabase_config_validate_for_postgrest}
  /// Validates the settings the PostgREST surface needs.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [url] or [getApiKey] is empty, or when
  /// [schema] is blank. The message names the missing setting but never its
  /// value.
  ///
  /// ### See Also
  /// - [hasPostgrestCredentials]
  /// {@endtemplate}
  void validateForPostgrest() {
    if (url.trim().isEmpty) {
      throw IllegalArgumentException('Supabase PostgREST requires a project URL (supabase.url)');
    }
    if (getApiKey().isEmpty) {
      throw IllegalArgumentException('Supabase PostgREST requires an anon or service key (supabase.anon-key or supabase.service-key)');
    }
    if (schema.trim().isEmpty) {
      throw IllegalArgumentException('Supabase PostgREST requires a schema name (supabase.schema)');
    }
  }

  /// {@template jetleaf_supabase_config_validate_for_postgres}
  /// Validates the settings the direct Postgres surface needs.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [host], [database] or [username] is
  /// blank, or when [port] is outside `1..65535`. The message names the
  /// missing setting but never the password.
  ///
  /// ### See Also
  /// - [hasPostgresCredentials]
  /// {@endtemplate}
  void validateForPostgres() {
    if (host.trim().isEmpty) {
      throw IllegalArgumentException('Supabase Postgres requires a database host (supabase.host)');
    }
    if (database.trim().isEmpty) {
      throw IllegalArgumentException('Supabase Postgres requires a database name (supabase.database)');
    }
    if (username.trim().isEmpty) {
      throw IllegalArgumentException('Supabase Postgres requires a database user (supabase.username)');
    }
    if (port < 1 || port > 65535) {
      throw IllegalArgumentException('Supabase Postgres port must be between 1 and 65535, got $port');
    }
  }

  /// {@template jetleaf_supabase_config_copy_with}
  /// Returns a copy with the given fields replaced.
  ///
  /// Omitted arguments keep the current value, so a configuration can be
  /// derived from another without repeating every setting. The original is
  /// never mutated.
  ///
  /// ### Returns
  /// A new [SupabaseConfig] equal to this one except for the supplied fields.
  /// {@endtemplate}
  SupabaseConfig copyWith({
    String? url,
    String? anonKey,
    String? serviceKey,
    String? host,
    int? port,
    String? database,
    String? username,
    String? password,
    bool? ssl,
    String? schema,
    int? maxConnections,
    Duration? connectionTimeout,
  }) {
    return SupabaseConfig(
      url: url ?? this.url,
      anonKey: anonKey ?? this.anonKey,
      serviceKey: serviceKey ?? this.serviceKey,
      host: host ?? this.host,
      port: port ?? this.port,
      database: database ?? this.database,
      username: username ?? this.username,
      password: password ?? this.password,
      ssl: ssl ?? this.ssl,
      schema: schema ?? this.schema,
      maxConnections: maxConnections ?? this.maxConnections,
      connectionTimeout: connectionTimeout ?? this.connectionTimeout,
    );
  }

  @override
  List<Object?> equalizedProperties() => [
    url,
    anonKey,
    serviceKey,
    host,
    port,
    database,
    username,
    password,
    ssl,
    schema,
    maxConnections,
    connectionTimeout,
  ];
}
