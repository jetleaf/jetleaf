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
import 'package:jetleaf_core/pod.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import '../postgres/supabase_postgres_connection_factory.dart';
import '../postgres/supabase_postgres_data_configurer.dart';
import '../postgres/supabase_postgres_database_client_factory.dart';
import '../postgrest/postgrest_gateway.dart';
import '../postgrest/supabase_postgrest_connection_factory.dart';
import '../postgrest/supabase_postgrest_database_client.dart';
import '../postgrest/supabase_postgrest_gateway.dart';
import '../supabase_package_names.dart';
import './supabase_config.dart';

/// {@template jetleaf_supabase_auto_configuration}
/// Auto-configuration for both Supabase surfaces.
///
/// It registers one shared [SupabaseConfig] as a configuration-properties pod
/// and then registers a `ConnectionFactory` for whichever surface is
/// configured: Postgres when `supabase.host` and `supabase.database` exist,
/// PostgREST when `supabase.url` and `supabase.anon-key` exist. Pod methods
/// carry the conditions; the class itself does not, so it stays visible to the
/// AOT pod writer.
///
/// The client pods are declared against the abstractions
/// ([SupabasePostgrestDatabaseClient], [PostgrestGateway] and
/// [SupabasePostgresDatabaseClientFactory]) and back off when the application
/// provides its own. The defaults are
/// [DefaultSupabasePostgrestDatabaseClient], [SupabasePostgrestGateway] and
/// [DefaultSupabasePostgresDatabaseClientFactory].
///
/// It also registers the [SupabasePostgresDataConfigurer] that installs the
/// Postgres dialect when a Postgres host is configured.
///
/// ### Properties
/// | Property | Default | Used by |
/// | --- | --- | --- |
/// | `supabase.url` | empty | PostgREST |
/// | `supabase.anon-key` | empty | PostgREST |
/// | `supabase.service-key` | empty | PostgREST |
/// | `supabase.schema` | `public` | PostgREST |
/// | `supabase.host` | empty | Postgres |
/// | `supabase.port` | `5432` | Postgres |
/// | `supabase.database` | `postgres` | Postgres |
/// | `supabase.username` | `postgres` | Postgres |
/// | `supabase.password` | empty | Postgres |
/// | `supabase.ssl` | `true` | Postgres |
/// | `supabase.max-connections` | `10` | both |
/// | `supabase.connection-timeout` | `30s` | both |
///
/// ### Notes
/// The Jetleaf Data auto-configuration expects at most one `ConnectionFactory`
/// pod. Configure one Supabase surface per application; use the other surface's
/// client directly when you need both.
///
/// ### See Also
/// - [SupabaseConfig]
/// - [SupabasePostgresConnectionFactory]
/// - [SupabasePostgrestConnectionFactory]
/// {@endtemplate}
@AutoConfiguration()
@Named(SupabaseAutoConfiguration.NAME)
final class SupabaseAutoConfiguration {
  /// {@template jetleaf_supabase_auto_configuration_class}
  /// Reflective [Class] handle for [SupabaseAutoConfiguration].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; it identifies this configuration to the pod registry
  /// without mirrors.
  ///
  /// ### See Also
  /// - [SupabaseAutoConfiguration]
  /// {@endtemplate}
  static final Class<SupabaseAutoConfiguration> CLASS = Class<SupabaseAutoConfiguration>(null, PackageNames.DATA);

  /// {@template jetleaf_supabase_auto_configuration_name}
  /// Pod name of this configuration: `jetleaf.data.supabase.configuration`.
  /// {@endtemplate}
  static const String NAME = 'jetleaf.data.supabase.configuration';

  /// {@template jetleaf_supabase_auto_configuration_config_pod_name}
  /// Pod name of the shared [SupabaseConfig].
  /// {@endtemplate}
  static const String CONFIG_POD_NAME = 'jetleaf.data.supabaseConfig';

  /// {@template jetleaf_supabase_auto_configuration_postgres_factory_pod_name}
  /// Pod name of the Postgres `ConnectionFactory`.
  /// {@endtemplate}
  static const String POSTGRES_CONNECTION_FACTORY_POD_NAME = 'jetleaf.data.supabasePostgresConnectionFactory';

  /// {@template jetleaf_supabase_auto_configuration_postgres_client_factory_pod_name}
  /// Pod name of the [SupabasePostgresDatabaseClientFactory].
  /// {@endtemplate}
  static const String POSTGRES_DATABASE_CLIENT_FACTORY_POD_NAME = 'jetleaf.data.supabasePostgresDatabaseClientFactory';

  /// {@template jetleaf_supabase_auto_configuration_postgres_configurer_pod_name}
  /// Pod name of the Postgres [DataConfigurer].
  /// {@endtemplate}
  static const String POSTGRES_DATA_CONFIGURER_POD_NAME = 'jetleaf.data.supabasePostgresDataConfigurer';

  /// {@template jetleaf_supabase_auto_configuration_postgrest_factory_pod_name}
  /// Pod name of the PostgREST `ConnectionFactory`.
  /// {@endtemplate}
  static const String POSTGREST_CONNECTION_FACTORY_POD_NAME = 'jetleaf.data.supabasePostgrestConnectionFactory';

  /// {@template jetleaf_supabase_auto_configuration_postgrest_gateway_pod_name}
  /// Pod name of the [PostgrestGateway].
  /// {@endtemplate}
  static const String POSTGREST_GATEWAY_POD_NAME = 'jetleaf.data.supabasePostgrestGateway';

  /// {@template jetleaf_supabase_auto_configuration_postgrest_client_pod_name}
  /// Pod name of the [SupabasePostgrestDatabaseClient].
  /// {@endtemplate}
  static const String POSTGREST_DATABASE_CLIENT_POD_NAME = 'jetleaf.data.supabasePostgrestDatabaseClient';

  /// {@template jetleaf_supabase_auto_configuration_constructor}
  /// Creates the configuration and registers this package with
  /// [DataPackageNames].
  ///
  /// Registration is idempotent and matches the dialect contributor, so
  /// creating the configuration more than once is harmless.
  /// {@endtemplate}
  SupabaseAutoConfiguration() {
    DataPackageNames.register(
      SupabasePackageNames.KEY,
      SupabasePackageNames.PACKAGE,
    );
  }

  /// {@template jetleaf_supabase_auto_configuration_supabase_config}
  /// Registers the shared [SupabaseConfig] as a configuration-properties pod.
  ///
  /// The configuration-property processor binds the fields of
  /// [SupabaseConfig] from `supabase.*` properties, converting each value to
  /// the field's type. Duration fields accept the conversion service's forms,
  /// such as `500ms`, `30s`, `10m`, `2h`, `1d`, `1:30`, `1:30:45.500`,
  /// a bare number of seconds or ISO-8601 (`PT30S`). Every field has a neutral
  /// default, so the pod exists even when Supabase is not configured; the
  /// surface pods decide whether to use it.
  ///
  /// ### Returns
  /// An immutable [SupabaseConfig] with bound values.
  ///
  /// ### Throws
  /// A conversion error when a configured value cannot be converted to its
  /// field type, for example a malformed `supabase.connection-timeout`.
  ///
  /// ### Behavior
  /// Backs off when the application already defines a [SupabaseConfig].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: CONFIG_POD_NAME)
  @ConditionalOnMissingPod(values: [SupabaseConfig])
  SupabaseConfig supabaseConfig() => SupabaseConfig();

  /// {@template jetleaf_supabase_auto_configuration_postgres_connection_factory}
  /// Registers the Postgres `ConnectionFactory` when a host and database are
  /// configured.
  ///
  /// ### Parameters
  /// - [config]: the shared settings.
  /// - [clientFactory]: creates the Postgres client for each leased session;
  ///   a user pod replaces the default factory.
  ///
  /// ### Returns
  /// A [SupabasePostgresConnectionFactory].
  ///
  /// ### Behavior
  /// Backs off when any `ConnectionFactory` already exists, so an application
  /// pool wins. Requires `supabase.host` and `supabase.database`.
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: POSTGRES_CONNECTION_FACTORY_POD_NAME)
  @ConditionalOnMissingPod(values: [ConnectionFactory])
  @ConditionalOnProperty(prefix: 'supabase', names: ['host', 'database'])
  ConnectionFactory supabasePostgresConnectionFactory(
    SupabaseConfig config,
    SupabasePostgresDatabaseClientFactory clientFactory,
  ) => SupabasePostgresConnectionFactory(config, clientFactory: clientFactory);

  /// {@template jetleaf_supabase_auto_configuration_postgres_database_client_factory}
  /// Registers the factory that creates direct Postgres clients.
  ///
  /// A connection lease needs a fresh client per session, so the replaceable
  /// seam is a factory rather than a singleton client. The default creates
  /// [DefaultSupabasePostgresDatabaseClient] instances.
  ///
  /// ### Returns
  /// The registered [SupabasePostgresDatabaseClientFactory].
  ///
  /// ### Behavior
  /// Backs off when the application already defines a
  /// [SupabasePostgresDatabaseClientFactory]. The pod is named
  /// [POSTGRES_DATABASE_CLIENT_FACTORY_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: POSTGRES_DATABASE_CLIENT_FACTORY_POD_NAME)
  @ConditionalOnMissingPod(values: [SupabasePostgresDatabaseClientFactory])
  SupabasePostgresDatabaseClientFactory supabasePostgresDatabaseClientFactory() =>
      const DefaultSupabasePostgresDatabaseClientFactory();

  /// {@template jetleaf_supabase_auto_configuration_postgres_data_configurer}
  /// Registers the [DataConfigurer] that contributes the Postgres dialect when
  /// a Postgres host is configured.
  ///
  /// ### Returns
  /// A [SupabasePostgresDataConfigurer].
  ///
  /// ### Behavior
  /// Backs off when the application already defines one. Requires
  /// `supabase.host`.
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: POSTGRES_DATA_CONFIGURER_POD_NAME)
  @ConditionalOnMissingPod(values: [SupabasePostgresDataConfigurer])
  @ConditionalOnProperty(prefix: 'supabase', names: ['host'])
  DataConfigurer supabasePostgresDataConfigurer() =>
      const SupabasePostgresDataConfigurer();

  /// {@template jetleaf_supabase_auto_configuration_postgrest_gateway}
  /// Registers the PostgREST transport when a URL and key are configured.
  ///
  /// ### Parameters
  /// - [config]: the shared settings; the gateway validates the PostgREST
  ///   subset in its constructor.
  ///
  /// ### Returns
  /// A [SupabasePostgrestGateway] exposed through the [PostgrestGateway]
  /// contract.
  ///
  /// ### Behavior
  /// Backs off when the application already defines a [PostgrestGateway].
  /// Requires `supabase.url` and `supabase.anon-key`. The pod is named
  /// [POSTGREST_GATEWAY_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: POSTGREST_GATEWAY_POD_NAME)
  @ConditionalOnMissingPod(values: [PostgrestGateway])
  @ConditionalOnProperty(prefix: 'supabase', names: ['url', 'anon-key'])
  PostgrestGateway supabasePostgrestGateway(SupabaseConfig config) =>
      SupabasePostgrestGateway(config);

  /// {@template jetleaf_supabase_auto_configuration_postgrest_database_client}
  /// Registers the PostgREST document client.
  ///
  /// ### Parameters
  /// - [gateway]: the transport the client sends its table and RPC calls
  ///   through.
  ///
  /// ### Returns
  /// A [DefaultSupabasePostgrestDatabaseClient] exposed through the
  /// [SupabasePostgrestDatabaseClient] contract.
  ///
  /// ### Behavior
  /// Backs off when the application already defines a
  /// [SupabasePostgrestDatabaseClient]. Requires `supabase.url` and
  /// `supabase.anon-key`. The pod is named
  /// [POSTGREST_DATABASE_CLIENT_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: POSTGREST_DATABASE_CLIENT_POD_NAME)
  @ConditionalOnMissingPod(values: [SupabasePostgrestDatabaseClient])
  @ConditionalOnProperty(prefix: 'supabase', names: ['url', 'anon-key'])
  SupabasePostgrestDatabaseClient supabasePostgrestDatabaseClient(PostgrestGateway gateway) =>
      DefaultSupabasePostgrestDatabaseClient(gateway);

  /// {@template jetleaf_supabase_auto_configuration_postgrest_connection_factory}
  /// Registers the PostgREST `ConnectionFactory` when a URL and key are
  /// configured.
  ///
  /// ### Parameters
  /// - [config]: the shared settings.
  /// - [client]: the document client every lease forwards to; a user pod
  ///   replaces the default client.
  ///
  /// ### Returns
  /// A [SupabasePostgrestConnectionFactory].
  ///
  /// ### Behavior
  /// Backs off when any `ConnectionFactory` already exists. Requires
  /// `supabase.url` and `supabase.anon-key`.
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: POSTGREST_CONNECTION_FACTORY_POD_NAME)
  @ConditionalOnMissingPod(values: [ConnectionFactory])
  @ConditionalOnProperty(prefix: 'supabase', names: ['url', 'anon-key'])
  ConnectionFactory supabasePostgrestConnectionFactory(
    SupabaseConfig config,
    SupabasePostgrestDatabaseClient client,
  ) => SupabasePostgrestConnectionFactory(config, client: client);
}
