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

import './migration_customization.dart';
import './migration_properties.dart';

/// {@template jetleaf_data_migration_configuration_migration_configurer_migration_configurer}
/// Hook for customizing the migration engine before it is created.
///
/// The migration initializer assembles a mutable [MigrationCustomization] and
/// then offers it to every [MigrationConfigurer] pod, sorted in ascending
/// [getOrder]. A configurer can:
/// - replace any collaborator field (resolver, checksum, strategy, history
///   repository, lock manager, operations factory, ...);
/// - add or remove `sources` entries, since that list is growable;
/// - replace `callbacks` entries. The default initializer supplies a
///   fixed-length list, so adding or removing callbacks throws.
///
/// The engine factory consumes the customization afterwards, so changes made
/// here are what the engine is built from.
///
/// ### Example
/// ```dart
/// @Service()
/// final class TunedMigrationConfigurer implements MigrationConfigurer {
///   @override
///   int getOrder() => 10;
///
///   @override
///   void configure(
///     MigrationProperties properties,
///     MigrationCustomization customization,
///   ) {
///     // Replace a collaborator with a different implementation.
///     customization.checksum = const FnV1aMigrationChecksum();
///   }
/// }
/// ```
/// {@endtemplate}
abstract interface class MigrationConfigurer implements Ordered {
  /// {@template jetleaf_data_migration_configuration_migration_configurer_class}
  /// Reflective [Class] handle for [MigrationConfigurer].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()` comparisons
  /// and lookups work without mirrors.
  ///
  /// The initializer uses it to resolve every registered configurer.
  ///
  /// ### See Also
  /// - [MigrationConfigurer]
  /// {@endtemplate}
  static final Class<MigrationConfigurer> CLASS = Class<MigrationConfigurer>(null, PackageNames.DATA);

  @override
  int getOrder() => 0;

  /// {@template jetleaf_data_migration_configuration_migration_configurer_configure}
  /// Applies changes to [customization] using the bound [properties].
  ///
  /// ### Parameters
  /// - [properties]: the migration configuration.
  /// - [customization]: the mutable collaborator bag, changed in place.
  ///
  /// ### Behavior
  /// It is called once during startup, before the engine is created, in
  /// ascending [getOrder].
  ///
  /// ### Throws
  /// Any exception propagates out of the initializer and aborts startup, so
  /// only throw for a configuration that genuinely cannot run.
  /// {@endtemplate}
  void configure(MigrationProperties properties, MigrationCustomization customization);
}