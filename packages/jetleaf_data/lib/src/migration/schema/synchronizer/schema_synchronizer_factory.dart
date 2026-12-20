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

import '../../../dialect/database_dialect.dart';
import '../../../driver/connection_factory.dart';
import '../../../driver/database_client.dart';
import '../../../mapping/entity_metadata_registry.dart';
import 'schema_synchronizer.dart';

/// {@template jetleaf_schema_synchronizer_factory}
/// Creates the [SchemaSynchronizer] used by the repository context.
///
/// Registered as a pod so applications can substitute their own synchronizer
/// without touching `DefaultRepositoryContext`.
/// {@endtemplate}
abstract interface class SchemaSynchronizerFactory {
  /// Reflective [Class] handle for [SchemaSynchronizerFactory].
  static final Class<SchemaSynchronizerFactory> CLASS =
      Class<SchemaSynchronizerFactory>(null, PackageNames.DATA);

  /// Creates a synchronizer.
  SchemaSynchronizer create({
    DatabaseClient? client,
    ConnectionFactory? connectionFactory,
    required DatabaseDialect dialect,
    EntityMetadataRegistry? metadataRegistry,
    DdlAutoMode mode = DdlAutoMode.update,
  });
}

/// {@template jetleaf_default_schema_synchronizer_factory}
/// Default [SchemaSynchronizerFactory] producing [AutoSchemaSynchronizer].
/// {@endtemplate}
final class DefaultSchemaSynchronizerFactory implements SchemaSynchronizerFactory {
  /// Reflective [Class] handle for [DefaultSchemaSynchronizerFactory].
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
  }) =>
      AutoSchemaSynchronizer(
        client: client,
        connectionFactory: connectionFactory,
        dialect: dialect,
        metadataRegistry: metadataRegistry,
        mode: mode,
      );
}
