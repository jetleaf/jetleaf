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
import '../../../mapping/entity_metadata.dart';
import '../../../mapping/entity_metadata_registry.dart';
import './default_schema_generator.dart';

/// {@template jetleaf_schema_generation_result}
/// Immutable container holding the DDL statements generated for a single
/// `@Entity` by [SchemaGenerator].
///
/// The result keeps the entity type and table name next to the statements so a
/// caller can log, group or filter them without re-reading the metadata. For
/// example, a migration bootstrap can collect results per entity and write each
/// table's statements to its own file. The statement list is in execution
/// order: the `CREATE TABLE` first, then its indexes.
///
/// ### Contract and invariants
/// - The statement list is unmodifiable and keeps the order it was given.
/// - Every statement targets the table named by [getTableName].
/// - Equality compares the entity type, the table name and the statements.
///
/// ### See Also
/// - [SchemaGenerator]
/// - [EntityMetadata]
/// - [EntityIndex]
/// {@endtemplate}
final class SchemaGenerationResult with EqualsAndHashCode {
  /// {@template jetleaf_schema_generation_result_class}
  /// Reflective [Class] handle for [SchemaGenerationResult].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor, pairing the Dart type
  /// with its owning package. It is used for type-token lookups and equality
  /// without `dart:mirrors`, and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<SchemaGenerationResult> CLASS = Class<SchemaGenerationResult>(null, PackageNames.DATA);

  /// {@template jetleaf_schema_generation_result_entity_type_field}
  /// The entity type the statements were generated for.
  ///
  /// Read back through [getEntityType] and used to correlate a result with the
  /// entity it belongs to.
  /// {@endtemplate}
  final Type _entityType;

  /// {@template jetleaf_schema_generation_result_table_name_field}
  /// The physical table or collection name backing the entity.
  ///
  /// Read back through [getTableName]. It is the name resolved by the entity
  /// metadata, without schema or catalog qualification.
  /// {@endtemplate}
  final String _tableName;

  /// {@template jetleaf_schema_generation_result_statements_field}
  /// The ordered DDL statements, stored as an unmodifiable list.
  ///
  /// The first entry is normally the `CREATE TABLE` statement and the rest are
  /// `CREATE INDEX` statements. Read them through [getStatements].
  /// {@endtemplate}
  final List<String> _statements;

  /// {@template jetleaf_schema_generation_result_constructor}
  /// Creates a generation result.
  ///
  /// The statement list is copied, so the result is isolated from later
  /// changes to the caller's list.
  ///
  /// ### Parameters
  /// - [entityType]: the entity type the statements were generated for.
  /// - [tableName]: the physical table or collection name.
  /// - [statements]: the ordered DDL statements.
  /// {@endtemplate}
  ///
  /// {@macro jetleaf_schema_generation_result}
  SchemaGenerationResult({
    required Type entityType,
    required String tableName,
    required List<String> statements,
  })  : _entityType = entityType,
        _tableName = tableName,
        _statements = List.unmodifiable(statements);

  /// {@template jetleaf_schema_generation_result_get_entity_type}
  /// Returns the entity [Type] the DDL was generated for.
  ///
  /// ### Returns
  /// The runtime type passed to the generator, useful for keying results by
  /// entity.
  /// {@endtemplate}
  Type getEntityType() => _entityType;

  /// {@template jetleaf_schema_generation_result_get_table_name}
  /// Returns the physical table or collection name.
  ///
  /// ### Returns
  /// The name as resolved by the entity metadata, before any schema or catalog
  /// qualification.
  /// {@endtemplate}
  String getTableName() => _tableName;

  /// {@template jetleaf_schema_generation_result_get_statements}
  /// Returns the ordered DDL statements (`CREATE TABLE`, `CREATE INDEX`, etc.).
  ///
  /// ### Returns
  /// The unmodifiable statement list in execution order.
  /// {@endtemplate}
  List<String> getStatements() => _statements;

  @override
  List<Object?> equalizedProperties() => [
        _entityType,
        _tableName,
        _statements,
      ];
}

/// {@template jetleaf_schema_generator}
/// Generates DDL statements (`CREATE TABLE`, `CREATE INDEX`) from
/// [EntityMetadata] descriptors using a target [DatabaseDialect].
///
/// A generator turns the application's mapped entities into the statements
/// that create their tables and indexes. It is the first half of schema
/// migration: the differ compares snapshots, while the generator produces the
/// DDL for entities that do not exist yet.
///
/// The contract is registered as a pod by the migration auto-configuration, so
/// applications can replace it with their own implementation through
/// `@ConditionalOnMissingPod`.
///
/// ### Contract and invariants
/// - For one entity, the `CREATE TABLE` statement comes before its index
///   statements.
/// - A generator never executes statements; it only renders them.
/// - Lookup of metadata is delegated to [getMetadataRegistry], so the same
///   registry used elsewhere in the application resolves the entity.
///
/// ### Usage Example
/// ```dart
/// final SchemaGenerator generator = SchemaGenerator(const PostgreSqlDialect());
/// final result = generator.generateForType(User);
/// for (final ddl in result.getStatements()) {
///   print(ddl);
/// }
/// ```
///
/// ### See Also
/// - [SchemaGenerationResult]
/// - [DatabaseDialect]
/// - [EntityMetadata]
/// - [DefaultSchemaGenerator]
/// {@endtemplate}
abstract interface class SchemaGenerator {
  /// {@template jetleaf_schema_generator_class}
  /// Reflective [Class] handle for [SchemaGenerator].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor, pairing the Dart type
  /// with its owning package. It is used for type-token lookups and equality
  /// without `dart:mirrors`, and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<SchemaGenerator> CLASS = Class<SchemaGenerator>(null, PackageNames.DATA);

  /// {@template jetleaf_schema_generator_factory}
  /// Creates the default generator.
  ///
  /// This is a redirecting factory: it returns a [DefaultSchemaGenerator], so
  /// `SchemaGenerator(dialect)` is shorthand for the default implementation
  /// while the contract stays replaceable through the pod system.
  ///
  /// ### Parameters
  /// - [dialect]: the dialect used to render DDL.
  /// - [metadataRegistry]: the registry used to resolve entity metadata;
  ///   defaults to [EntityMetadataRegistry.instance] when omitted.
  ///
  /// ### Returns
  /// A [DefaultSchemaGenerator] bound to the given dialect and registry.
  /// {@endtemplate}
  factory SchemaGenerator(
    DatabaseDialect dialect, {
    EntityMetadataRegistry? metadataRegistry,
  }) = DefaultSchemaGenerator;

  /// {@template jetleaf_schema_generator_get_dialect}
  /// Returns the [DatabaseDialect] used to render DDL statements.
  ///
  /// ### Returns
  /// The dialect supplied at construction; it determines identifier quoting
  /// and the concrete DDL syntax.
  /// {@endtemplate}
  DatabaseDialect getDialect();

  /// {@template jetleaf_schema_generator_get_metadata_registry}
  /// Returns the [EntityMetadataRegistry] used to resolve entity metadata.
  ///
  /// ### Returns
  /// The registry that maps an entity [Type] to its [EntityMetadata].
  /// {@endtemplate}
  EntityMetadataRegistry getMetadataRegistry();

  /// {@template jetleaf_schema_generator_generate_for_type}
  /// Generates DDL statements for [entityType].
  ///
  /// The type is resolved to metadata through [getMetadataRegistry] and then
  /// rendered by [generateFor].
  ///
  /// ### Parameters
  /// - [entityType]: the entity type to resolve through [getMetadataRegistry].
  ///
  /// ### Returns
  /// A [SchemaGenerationResult] for the entity's table and indexes.
  ///
  /// ### Throws
  /// Whatever [EntityMetadataRegistry.getForType] throws when the type is not
  /// a registered entity.
  /// {@endtemplate}
  SchemaGenerationResult generateForType(Type entityType);

  /// {@template jetleaf_schema_generator_generate_for}
  /// Generates DDL statements for [metadata].
  ///
  /// This is the low-level entry point used when metadata is already resolved,
  /// for example by a schema synchronizer that introspected the database.
  ///
  /// ### Parameters
  /// - [metadata]: an already resolved entity descriptor.
  ///
  /// ### Returns
  /// A [SchemaGenerationResult] holding the `CREATE TABLE` statement followed
  /// by one `CREATE INDEX` statement per declared index.
  /// {@endtemplate}
  SchemaGenerationResult generateFor(EntityMetadata<dynamic> metadata);

  /// {@template jetleaf_schema_generator_generate_for_types}
  /// Generates DDL statements for all [entityTypes].
  ///
  /// Convenience batch form; nothing is shared between the results.
  ///
  /// ### Parameters
  /// - [entityTypes]: the entity types to generate for.
  ///
  /// ### Returns
  /// A non-growable list of results in the iteration order of [entityTypes].
  /// Each element is produced by [generateForType], so the same lookup and
  /// error behavior applies.
  /// {@endtemplate}
  List<SchemaGenerationResult> generateForTypes(Iterable<Type> entityTypes);
}
