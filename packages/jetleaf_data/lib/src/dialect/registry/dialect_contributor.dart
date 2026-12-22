// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/lang.dart';

import './dialect_registry.dart';

/// {@template jetleaf_dialect_contributor}
/// Service-provider interface (SPI) for packages that ship database engine
/// support.
///
/// A contributor is the self-registration hook of a dialect package: instead
/// of [DefaultDialectRegistry] hardcoding PostgreSQL, MySQL, SQLite and MongoDB
/// (and the URL substrings that identify them), each engine package supplies
/// its own [DialectContributor] and the registry simply asks every contributor
/// to [contribute].
///
/// This keeps `jetleaf_data` free of engine knowledge: extracting an engine
/// into `jetleaf_data_sql` or `jetleaf_data_mongo` means moving its dialect
/// *and* its contributor together, without touching the core registry.
///
/// ### Contract and invariants
/// - [getName] is a stable, lower-case identifier for the contributor. It is
///   used for diagnostics and de-duplication, not for dialect lookup; the
///   dialect names are registered by [contribute].
/// - [contribute] is idempotent with respect to the registry: registering the
///   same names twice replaces the factories instead of failing. URL patterns
///   are appended, so contributors should register each pattern once.
/// - A contributor never opens a connection; it only registers lightweight
///   dialect factories and URL matchers.
///
/// ### Adding an engine
/// Core ships no contributors; engine packages such as `jetleaf_data_sql` and
/// `jetleaf_data_mongo` provide them. An application can add its own engine by
/// registering a contributor on a [ConfigurableDialectRegistry]:
/// ```dart
/// registry.registerContributor(const CockroachDialectContributor());
/// ```
///
/// ### See Also
/// - [ConfigurableDialectRegistry.registerContributor]
/// - [DialectRegistry]
/// - [DatabaseDialect]
/// {@endtemplate}
abstract interface class DialectContributor {
  /// {@template jetleaf_dialect_contributor_class}
  /// Reflective [Class] handle for [DialectContributor].
  ///
  /// [Class] is JetLeaf's mirror-free type descriptor. The application context
  /// and the generated AOT registry use this handle to find every registered
  /// contributor without importing the concrete implementation. It carries no
  /// instance and belongs to [PackageNames.DATA].
  ///
  /// ### See Also
  /// - [DialectContributor]
  /// {@endtemplate}
  static final Class<DialectContributor> CLASS = Class<DialectContributor>(null, PackageNames.DATA);

  /// {@template jetleaf_dialect_contributor_get_name}
  /// Returns the stable, lower-case identifier of this contributor.
  ///
  /// The name describes the engine family (for example `postgresql`), not a
  /// single dialect alias. It is used in diagnostics and to recognize a
  /// contributor that was already applied.
  ///
  /// ### Returns
  /// A non-empty identifier such as `'postgresql'` or `'mongodb'`.
  /// {@endtemplate}
  String getName();

  /// {@template jetleaf_dialect_contributor_contribute}
  /// Registers this contributor's dialects and URL patterns on [registry].
  ///
  /// Implementations typically register one factory per name or alias
  /// (`postgresql` and `postgres`) and one URL pattern per connection-string
  /// shape (`jdbc:postgresql://…`). The registry consults URL patterns in
  /// registration order, so a contributor must register the patterns it owns
  /// in the order they should be tried.
  ///
  /// ### Parameters
  /// - [registry]: the mutable registry to populate. It is never `null`.
  ///
  /// ### Behavior
  /// - Registering an existing name replaces its factory.
  /// - URL patterns are appended and are not de-duplicated by the registry.
  /// - Implementations must not resolve dialects while contributing, since
  ///   other contributors may not have run yet.
  /// {@endtemplate}
  void contribute(ConfigurableDialectRegistry registry);
}
