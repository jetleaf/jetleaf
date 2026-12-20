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
import '../../../mapping/default_entity_metadata_registry.dart';
import '../../../mapping/entity_metadata.dart';
import '../../../mapping/entity_metadata_registry.dart';
import 'schema_generator.dart';

/// {@template jetleaf_default_schema_generator}
/// Default [SchemaGenerator] backed by a [DatabaseDialect] and an
/// [EntityMetadataRegistry].
/// {@endtemplate}
final class DefaultSchemaGenerator with EqualsAndHashCode implements SchemaGenerator {
  /// Reflective [Class] handle for [DefaultSchemaGenerator].
  static final Class<DefaultSchemaGenerator> CLASS = Class<DefaultSchemaGenerator>(null, PackageNames.DATA);
  final DatabaseDialect _dialect;
  final EntityMetadataRegistry _metadataRegistry;

  /// {@macro jetleaf_default_schema_generator}
  DefaultSchemaGenerator(
    this._dialect, {
    EntityMetadataRegistry? metadataRegistry,
  }) : _metadataRegistry = metadataRegistry ?? DefaultEntityMetadataRegistry.instance;

  @override
  DatabaseDialect getDialect() => _dialect;

  @override
  EntityMetadataRegistry getMetadataRegistry() => _metadataRegistry;

  @override
  SchemaGenerationResult generateForType(Type entityType) =>
      generateFor(_metadataRegistry.getForType(entityType));

  @override
  SchemaGenerationResult generateFor(EntityMetadata<dynamic> metadata) {
    final statements = <String>[
      _dialect.buildCreateTableQuery(metadata),
      for (final index in metadata.getIndexes()) _dialect.buildCreateIndexQuery(metadata, index),
    ];

    return SchemaGenerationResult(
      entityType: metadata.getEntityType(),
      tableName: metadata.getTableName(),
      statements: statements,
    );
  }

  @override
  List<SchemaGenerationResult> generateForTypes(Iterable<Type> entityTypes) =>
      entityTypes.map(generateForType).toList(growable: false);

  @override
  List<Object?> equalizedProperties() => [_dialect, _metadataRegistry];
}
