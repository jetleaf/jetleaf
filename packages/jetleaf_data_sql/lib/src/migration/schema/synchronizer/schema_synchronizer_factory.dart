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
import './schema_synchronizer.dart';
/// {@template jetleaf_default_schema_synchronizer_factory}
/// Default [SchemaSynchronizerFactory] that builds an [AutoSchemaSynchronizer].
///
/// Migration auto-configuration registers it as a pod only when the
/// application provides no other factory, and the repository context falls
/// back to a `const` instance when nothing is registered at all. Because it
/// holds no state, every [create] call returns a fresh synchronizer without
/// the factory itself needing to be rebuilt.
///
/// ### See Also
/// - [SchemaSynchronizerFactory]
/// - [AutoSchemaSynchronizer]
/// {@endtemplate}
final class DefaultSchemaSynchronizerFactory implements SchemaSynchronizerFactory {
  /// {@template jetleaf_default_schema_synchronizer_factory_class}
  /// Reflective [Class] handle for [DefaultSchemaSynchronizerFactory].
  ///
  /// A [Class] describes a Dart type to the pod container. Auto-configuration
  /// and the repository context use it to recognize this factory as the
  /// default [SchemaSynchronizerFactory] when none was registered explicitly.
  ///
  /// ### See Also
  /// - [SchemaSynchronizerFactory.CLASS]
  /// {@endtemplate}
  static final Class<DefaultSchemaSynchronizerFactory> CLASS = Class<DefaultSchemaSynchronizerFactory>(null, PackageNames.DATA);
  /// {@macro jetleaf_default_schema_synchronizer_factory}
  const DefaultSchemaSynchronizerFactory();

  @override
  SchemaSynchronizer create({
    DatabaseClient? client,
    ConnectionFactory? connectionFactory,
    required DatabaseDialect dialect,
    EntityMetadataRegistry? metadataRegistry,
    DdlAutoMode mode = DdlAutoMode.update,
  }) => AutoSchemaSynchronizer(
    client: client,
    connectionFactory: connectionFactory,
    dialect: dialect,
    metadataRegistry: metadataRegistry,
    mode: mode,
  );
}