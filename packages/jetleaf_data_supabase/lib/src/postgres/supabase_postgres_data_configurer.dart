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

import './supabase_postgres_dialect_contributor.dart';

/// {@template jetleaf_supabase_postgres_data_configurer}
/// [DataConfigurer] that installs the Supabase Postgres dialect.
///
/// The Jetleaf Data repository context runs every registered configurer at
/// startup, before repositories resolve a dialect. This one applies
/// [SupabasePostgresDialectContributor] to the application's
/// [ConfigurableDialectRegistry] and registers the package name with
/// [DataPackageNames].
///
/// ### Example
/// ```dart
/// const configurer = SupabasePostgresDataConfigurer();
/// configurer.configureDialects(DefaultDialectRegistry());
/// ```
///
/// ### See Also
/// - [SupabasePostgresDialectContributor]
/// - [DataConfigurer]
/// {@endtemplate}
final class SupabasePostgresDataConfigurer extends DataConfigurer {
  /// {@template jetleaf_supabase_postgres_data_configurer_class}
  /// Reflective [Class] handle for [SupabasePostgresDataConfigurer].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; it identifies the configurer to the container and
  /// reflection utilities.
  ///
  /// ### See Also
  /// - [SupabasePostgresDataConfigurer]
  /// {@endtemplate}
  static final Class<SupabasePostgresDataConfigurer> CLASS = Class<SupabasePostgresDataConfigurer>(null, PackageNames.DATA);

  /// {@template jetleaf_supabase_postgres_data_configurer_constructor}
  /// Creates the configurer.
  ///
  /// It holds no state, so a single `const` instance can be shared.
  /// {@endtemplate}
  const SupabasePostgresDataConfigurer();

  @override
  void configureDialects(ConfigurableDialectRegistry registry) {
    const SupabasePostgresDialectContributor().contribute(registry);
  }
}
