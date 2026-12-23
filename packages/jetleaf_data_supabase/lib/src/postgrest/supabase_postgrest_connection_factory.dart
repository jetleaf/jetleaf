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

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import '../config/supabase_config.dart';
import './supabase_postgrest_database_client.dart';
import './supabase_postgrest_gateway.dart';

/// {@template jetleaf_supabase_postgrest_connection_factory}
/// [ConnectionFactory] for the PostgREST surface.
///
/// HTTP requests are stateless, so there is nothing to pool: every lease is a
/// [PooledConnection] over the same [SupabasePostgrestDatabaseClient], and
/// closing a lease only resets its bookkeeping. The factory exists so the Jetleaf 
/// Data auto-configuration can wire PostgREST through the same
/// [ConnectionFactory] seam it uses for pooled SQL drivers.
///
/// ### Contract and invariants
/// - All leases share one underlying client and one HTTP isolate.
/// - Closing a lease never closes the shared client.
/// - [close] closes the shared client once; later [getConnection] calls throw
///   [IllegalStateException].
///
/// ### Example
/// ```dart
/// final factory = SupabasePostgrestConnectionFactory(config);
/// final lease = await factory.getConnection();
/// final rows = await lease.findDocuments('todos', {'done': false});
/// await lease.close();
/// await factory.close();
/// ```
///
/// ### See Also
/// - [SupabasePostgrestDatabaseClient]
/// - [ConnectionFactory]
/// {@endtemplate}
final class SupabasePostgrestConnectionFactory implements ConnectionFactory {
  /// {@template jetleaf_supabase_postgrest_connection_factory_class}
  /// Reflective [Class] handle for [SupabasePostgrestConnectionFactory].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; it identifies the factory to the container and
  /// reflection utilities.
  ///
  /// ### See Also
  /// - [SupabasePostgrestConnectionFactory]
  /// {@endtemplate}
  static final Class<SupabasePostgrestConnectionFactory> CLASS = Class<SupabasePostgrestConnectionFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_supabase_postgrest_connection_factory_config}
  /// PostgREST settings validated by the constructor.
  /// {@endtemplate}
  final SupabaseConfig _config;

  /// {@template jetleaf_supabase_postgrest_connection_factory_client}
  /// The single document client every lease forwards to.
  /// {@endtemplate}
  final SupabasePostgrestDatabaseClient _client;

  /// {@template jetleaf_supabase_postgrest_connection_factory_closed}
  /// Whether [close] has run.
  /// {@endtemplate}
  bool _closed = false;

  /// {@template jetleaf_supabase_postgrest_connection_factory_constructor}
  /// Creates a factory for [config].
  ///
  /// ### Parameters
  /// - [config]: PostgREST settings.
  /// - [client]: the document client every lease forwards to. When omitted,
  ///   the factory creates a [DefaultSupabasePostgrestDatabaseClient] over a
  ///   [SupabasePostgrestGateway].
  ///
  /// ### Throws
  /// [IllegalArgumentException] when the URL, key or schema is missing.
  /// {@endtemplate}
  SupabasePostgrestConnectionFactory(
    SupabaseConfig config, {
    SupabasePostgrestDatabaseClient? client,
  }) : _config = config,
       _client = client ?? DefaultSupabasePostgrestDatabaseClient(SupabasePostgrestGateway(config))
  {
    config.validateForPostgrest();
  }

  /// {@template jetleaf_supabase_postgrest_connection_factory_get_config}
  /// Returns the settings this factory was built with.
  ///
  /// ### Returns
  /// The shared [SupabaseConfig].
  /// {@endtemplate}
  SupabaseConfig getConfig() => _config;

  /// {@template jetleaf_supabase_postgrest_connection_factory_is_closed}
  /// Reports whether [close] has already run.
  ///
  /// ### Returns
  /// `true` after [close], `false` before.
  /// {@endtemplate}
  bool isClosed() => _closed;

  @override
  Future<PooledConnection> getConnection() async {
    if (_closed) {
      throw IllegalStateException('This SupabasePostgrestConnectionFactory has already been closed');
    }
    return PooledConnection(_client);
  }

  @override
  int? getMaxConnections() => _config.maxConnections;

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _client.close();
  }
}
