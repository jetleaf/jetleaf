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
import 'package:postgres/postgres.dart';

import './supabase_postgres_database_client.dart';
import './supabase_postgres_exception_translator.dart';

/// {@template jetleaf_supabase_postgres_database_client_factory}
/// Creates a [SupabasePostgresDatabaseClient] for one Postgres [Session].
///
/// A direct connection lease gets a fresh client per session, so the
/// replaceable seam is a factory rather than a singleton client.
/// `SupabasePostgresConnectionFactory` asks it for every lease it hands out,
/// and auto-configuration registers [DefaultSupabasePostgresDatabaseClientFactory]
/// unless the application declares its own factory pod.
///
/// ### Contract and invariants
/// - [create] returns a client that uses the supplied session and never opens
///   another one.
/// - The returned client is not shared between calls; each session gets its
///   own instance.
///
/// ### Example
/// ```dart
/// class TracingClientFactory implements SupabasePostgresDatabaseClientFactory {
///   const TracingClientFactory();
///
///   @override
///   SupabasePostgresDatabaseClient create(
///     Session session, {
///     DatabaseExceptionTranslator translator = const SupabasePostgresExceptionTranslator(),
///   }) => DefaultSupabasePostgresDatabaseClient(session, translator: translator);
/// }
/// ```
///
/// ### See Also
/// - [SupabasePostgresDatabaseClient]
/// - [DefaultSupabasePostgresDatabaseClientFactory]
/// {@endtemplate}
abstract interface class SupabasePostgresDatabaseClientFactory {
  /// {@template jetleaf_supabase_postgres_database_client_factory_class}
  /// Reflective [Class] handle for [SupabasePostgresDatabaseClientFactory].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; the container uses it to match a user factory pod
  /// against the auto-configured default.
  ///
  /// ### See Also
  /// - [SupabasePostgresDatabaseClientFactory]
  /// {@endtemplate}
  static final Class<SupabasePostgresDatabaseClientFactory> CLASS = Class<SupabasePostgresDatabaseClientFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_supabase_postgres_database_client_factory_create}
  /// Creates a client over [session].
  ///
  /// ### Parameters
  /// - [session]: the driver session the client will run statements on.
  /// - [translator]: translates driver errors into Jetleaf Data exceptions;
  ///   defaults to [SupabasePostgresExceptionTranslator].
  ///
  /// ### Returns
  /// A new client bound to [session].
  /// {@endtemplate}
  SupabasePostgresDatabaseClient create(
    Session session, {
    DatabaseExceptionTranslator translator = const SupabasePostgresExceptionTranslator(),
  });
}

/// {@template jetleaf_default_supabase_postgres_database_client_factory}
/// Default [SupabasePostgresDatabaseClientFactory].
///
/// It creates [DefaultSupabasePostgresDatabaseClient] instances, so the
/// connection factory keeps working without any application configuration.
/// Applications replace it by declaring a
/// [SupabasePostgresDatabaseClientFactory] pod.
///
/// ### See Also
/// - [SupabasePostgresDatabaseClientFactory]
/// - [DefaultSupabasePostgresDatabaseClient]
/// {@endtemplate}
final class DefaultSupabasePostgresDatabaseClientFactory implements SupabasePostgresDatabaseClientFactory {
  /// {@template jetleaf_default_supabase_postgres_database_client_factory_class}
  /// Reflective [Class] handle for
  /// [DefaultSupabasePostgresDatabaseClientFactory].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA].
  ///
  /// ### See Also
  /// - [DefaultSupabasePostgresDatabaseClientFactory]
  /// {@endtemplate}
  static final Class<DefaultSupabasePostgresDatabaseClientFactory> CLASS = Class<DefaultSupabasePostgresDatabaseClientFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_default_supabase_postgres_database_client_factory_constructor}
  /// Creates the default factory.
  ///
  /// The factory is stateless, so a single `const` instance is enough.
  /// {@endtemplate}
  const DefaultSupabasePostgresDatabaseClientFactory();

  @override
  SupabasePostgresDatabaseClient create(
    Session session, {
    DatabaseExceptionTranslator translator = const SupabasePostgresExceptionTranslator(),
  }) => DefaultSupabasePostgresDatabaseClient(session, translator: translator);
}
