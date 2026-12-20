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

import '../../../dialect/base/database_dialect.dart';
import '../../../mapping/default_entity_metadata_registry.dart';
import '../../../mapping/entity_metadata.dart';
import '../../../mapping/entity_metadata_registry.dart';
import './schema_generator.dart';

/// {@template jetleaf_default_schema_generator}
/// Default [SchemaGenerator] backed by a [DatabaseDialect] and an
/// [EntityMetadataRegistry].
///
/// The dialect renders the DDL and the registry resolves an entity [Type] to
/// its [EntityMetadata]. Both are held as dependencies for the lifetime of the
/// generator, so a generator is bound to one target database syntax.
///
/// For one entity, [generateFor] emits the dialect's `CREATE TABLE` statement
/// followed by a `CREATE INDEX` statement for every declared index. The
/// statements are returned, never executed.
///
/// ### Contract and invariants
/// - When no registry is supplied, the shared
///   [DefaultEntityMetadataRegistry] instance is used, so metadata built
///   elsewhere in the application is visible here.
/// - Equality is based on the dialect and the registry, not on any cached
///   output.
///
/// ### See Also
/// - [SchemaGenerator]
/// - [SchemaGenerationResult]
/// - [DatabaseDialect]
/// {@endtemplate}
final class DefaultSchemaGenerator with EqualsAndHashCode implements SchemaGenerator {
  /// {@template jetleaf_default_schema_generator_class}
  /// Reflective [Class] handle for [DefaultSchemaGenerator].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor, pairing the Dart type
  /// with its owning package. It is used for type-token lookups and equality
  /// without `dart:mirrors`, and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<DefaultSchemaGenerator> CLASS = Class<DefaultSchemaGenerator>(null, PackageNames.DATA);

  /// {@template jetleaf_default_schema_generator_dialect_field}
  /// The dialect that renders identifier quoting and DDL syntax.
  ///
  /// Exposed through [getDialect]. It fixes the SQL flavor of every statement
  /// this generator produces.
  /// {@endtemplate}
  final DatabaseDialect _dialect;

  /// {@template jetleaf_default_schema_generator_metadata_registry_field}
  /// The registry that resolves entity types to metadata.
  ///
  /// Exposed through [getMetadataRegistry]. It is either the registry passed
  /// to the constructor or the shared [DefaultEntityMetadataRegistry.instance].
  /// {@endtemplate}
  final EntityMetadataRegistry _metadataRegistry;

  /// {@template jetleaf_default_schema_generator_constructor}
  /// Creates a generator bound to [dialect] and an optional registry.
  ///
  /// Because the default registry is a process-wide singleton, two generators
  /// created with the same dialect and no explicit registry resolve entities
  /// identically.
  ///
  /// ### Parameters
  /// - [dialect]: the dialect used to render DDL.
  /// - [metadataRegistry]: the registry used to resolve entity metadata;
  ///   defaults to [DefaultEntityMetadataRegistry.instance] when omitted.
  /// {@endtemplate}
  ///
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
