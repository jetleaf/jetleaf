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
import 'package:meta/meta_meta.dart';


/// {@template jetleaf_entity_annotation}
/// Marks a class as a **persistent domain entity** mapped to a relational
/// table or document store collection.
///
/// ### Features
/// - Identifies the class for metadata extraction by `EntityMetadataBuilder`.
/// - Participates in automatic DDL generation via `SchemaGenerator`.
/// - Supports optional explicit table/collection naming via [tableName].
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// class User {
///   @Id()
///   String? id;
///
///   String? email;
/// }
/// ```
///
/// ### Design Notes
/// - Every `@Entity` class must declare an `@Id` field (directly or in a
///   superclass) and provide a zero-argument constructor for row hydration.
/// - Can be combined with `@Table` for catalog and schema placement.
///
/// ### See Also
/// - [Table]
/// - [Id]
/// - [Column]
/// {@endtemplate}
@Target({TargetKind.classType})
final class Entity extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_entity_class}
  /// Reflective [Class] handle for [Entity].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor. It identifies the
  /// annotation in the runtime registry under [PackageNames.DATA] so
  /// `Class<T>()` comparisons and lookups resolve without mirrors.
  /// {@endtemplate}
  static final Class<Entity> CLASS = Class<Entity>(null, PackageNames.DATA);

  /// {@template jetleaf_entity_table_name}
  /// Optional explicit table or collection name.
  ///
  /// When `null`, the mapping layer derives the physical name from the entity
  /// class through its naming strategy. It is read while metadata is built and
  /// wins over the derived name.
  ///
  /// ### See Also
  /// - [Table]
  /// {@endtemplate}
  final String? tableName;

  /// {@macro jetleaf_entity_annotation}
  const Entity({this.tableName});

  @override
  Type get annotationType => Entity;

  @override
  List<Object?> equalizedProperties() => [tableName];
}

/// {@template jetleaf_table_annotation}
/// Specifies the **physical table or collection placement** of an `@Entity`.
///
/// Complements [Entity] by carrying physical storage coordinates including
/// the table [name], database [catalog], and [schema].
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// @Table(name: 'users', schema: 'public')
/// class User {
///   @Id()
///   String? id;
/// }
/// ```
///
/// ### See Also
/// - [Entity]
/// - [Index]
/// - [Indexes]
/// {@endtemplate}
@Target({TargetKind.classType})
final class Table extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_table_class}
  /// Reflective [Class] handle for [Table].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<Table> CLASS = Class<Table>(null, PackageNames.DATA);

  /// {@template jetleaf_table_name}
  /// The physical table or collection name.
  ///
  /// `null` lets the mapping layer derive it from the entity class name.
  /// {@endtemplate}
  final String? name;

  /// {@template jetleaf_table_catalog}
  /// Optional database catalog qualifier.
  ///
  /// `null` when the entity uses the connection's default catalog.
  /// {@endtemplate}
  final String? catalog;

  /// {@template jetleaf_table_schema}
  /// Optional database schema qualifier.
  ///
  /// `null` when the entity uses the connection's default schema.
  /// {@endtemplate}
  final String? schema;

  /// {@macro jetleaf_table_annotation}
  const Table({this.name, this.catalog, this.schema});

  @override
  Type get annotationType => Table;

  @override
  List<Object?> equalizedProperties() => [name, catalog, schema];
}

/// {@template jetleaf_column_annotation}
/// Maps an entity field to a **relational column** or **document property key**
/// and customizes its DDL constraints and write participation.
///
/// ### Features
/// - Overrides the physical column/key [name].
/// - Configures `NOT NULL` ([nullable]) and `UNIQUE` ([unique]) constraints.
/// - Configures string [length] and decimal [precision]/[scale].
/// - Supports custom SQL DDL overrides via [columnDefinition].
/// - Controls participation in `INSERT` ([insertable]) and `UPDATE` ([updatable])
///   statements.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// class User {
///   @Id()
///   String? id;
///
///   @Column(name: 'email_address', nullable: false, unique: true, length: 320)
///   String? email;
/// }
/// ```
///
/// ### See Also
/// - [Entity]
/// - [Transient]
/// {@endtemplate}
@Target({TargetKind.field})
final class Column extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_column_class}
  /// Reflective [Class] handle for [Column].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<Column> CLASS = Class<Column>(null, PackageNames.DATA);

  /// {@template jetleaf_column_name}
  /// Physical column or document field name.
  ///
  /// `null` keeps the Dart property name, or whatever the naming strategy
  /// produces from it.
  /// {@endtemplate}
  final String? name;

  /// {@template jetleaf_column_nullable}
  /// Whether the column permits `NULL` values; defaults to `true`.
  ///
  /// Set it to `false` to emit a `NOT NULL` constraint when the schema is
  /// generated.
  /// {@endtemplate}
  final bool nullable;

  /// {@template jetleaf_column_unique}
  /// Whether the column enforces a `UNIQUE` constraint; defaults to `false`.
  /// {@endtemplate}
  final bool unique;

  /// {@template jetleaf_column_length}
  /// Maximum character length for variable-length string/binary columns.
  ///
  /// `null` lets the dialect pick its default length type.
  /// {@endtemplate}
  final int? length;

  /// {@template jetleaf_column_precision}
  /// Precision for numeric/decimal columns: the total number of significant
  /// digits. `null` lets the dialect choose.
  /// {@endtemplate}
  final int? precision;

  /// {@template jetleaf_column_scale}
  /// Scale for numeric/decimal columns: the digits kept after the decimal
  /// point. `null` lets the dialect choose.
  /// {@endtemplate}
  final int? scale;

  /// {@template jetleaf_column_definition}
  /// Custom DDL fragment overriding standard type mapping.
  ///
  /// When set, it is emitted verbatim as the column type instead of the type
  /// the dialect would render. `null` keeps the standard mapping.
  /// {@endtemplate}
  final String? columnDefinition;

  /// {@template jetleaf_column_insertable}
  /// Whether the column is included in `INSERT` statements; defaults to
  /// `true`.
  /// {@endtemplate}
  final bool insertable;

  /// {@template jetleaf_column_updatable}
  /// Whether the column is included in `UPDATE` statements; defaults to
  /// `true`.
  /// {@endtemplate}
  final bool updatable;

  /// {@macro jetleaf_column_annotation}
  const Column({
    this.name,
    this.nullable = true,
    this.unique = false,
    this.length,
    this.precision,
    this.scale,
    this.columnDefinition,
    this.insertable = true,
    this.updatable = true,
  });

  @override
  Type get annotationType => Column;

  @override
  List<Object?> equalizedProperties() => [
    name,
    nullable,
    unique,
    length,
    precision,
    scale,
    columnDefinition,
    insertable,
    updatable,
  ];
}

/// {@template jetleaf_transient_annotation}
/// Excludes a field from **entity persistence mapping**.
///
/// Fields annotated with [Transient] are ignored by `EntityMetadataBuilder`,
/// never read from or written to the database, and omitted from DDL schema
/// generation.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// class User {
///   @Id()
///   String? id;
///
///   @Transient()
///   String? temporaryToken;
/// }
/// ```
///
/// ### See Also
/// - [Entity]
/// - [Column]
/// {@endtemplate}
@Target({TargetKind.field})
final class Transient extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_transient_class}
  /// Reflective [Class] handle for [Transient].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<Transient> CLASS = Class<Transient>(null, PackageNames.DATA);

  /// {@macro jetleaf_transient_annotation}
  const Transient();

  @override
  Type get annotationType => Transient;

  @override
  List<Object?> equalizedProperties() => [Transient];
}

/// {@template jetleaf_attribute_override_annotation}
/// Renames **one nested column** produced by an `@Embedded` or embedded
/// identifier.
///
/// [name] selects the nested attribute. It may be the bare field name
/// (`city`), a relative path (`geo.lat`) or the full path from the owning
/// entity (`address.city`). [column] supplies the replacement [Column]
/// declaration, so its `name`, nullability, length and other options all apply
/// to the expanded column.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// class User {
///   @Id()
///   String? id;
///
///   @Embedded()
///   @AttributeOverride(name: 'city', column: Column(name: 'town'))
///   Address? address;
///
///   User();
/// }
/// ```
///
/// ### See Also
/// - [AttributeOverrides]
/// - [Embedded]
/// {@endtemplate}
@Target({TargetKind.field})
final class AttributeOverride extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_attribute_override_class}
  /// Reflective [Class] handle for [AttributeOverride].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<AttributeOverride> CLASS = Class<AttributeOverride>(null, PackageNames.DATA);

  /// {@template jetleaf_attribute_override_name}
  /// The nested attribute to rename: a field name, a relative path or a full
  /// path from the owning entity.
  ///
  /// {@endtemplate}
  final String name;

  /// {@template jetleaf_attribute_override_column}
  /// The column declaration applied to the expanded nested column.
  ///
  /// Every option of [Column] (name, nullability, length, ...) applies to the
  /// nested column it renames.
  /// {@endtemplate}
  final Column column;

  /// {@macro jetleaf_attribute_override_annotation}
  const AttributeOverride({required this.name, required this.column});

  @override
  Type get annotationType => AttributeOverride;

  @override
  List<Object?> equalizedProperties() => [name, column];
}

/// {@template jetleaf_attribute_overrides_annotation}
/// Container for several [AttributeOverride] declarations on one field.
///
/// Dart annotations are not repeatable, so group multiple overrides with this
/// annotation when more than one nested column needs a custom declaration.
///
/// ### Usage Example
/// ```dart
/// @Embedded()
/// @AttributeOverrides([
///   AttributeOverride(name: 'city', column: Column(name: 'town')),
///   AttributeOverride(name: 'street', column: Column(name: 'line1')),
/// ])
/// Address? address;
/// ```
///
/// ### See Also
/// - [AttributeOverride]
/// - [Embedded]
/// {@endtemplate}
@Target({TargetKind.field})
final class AttributeOverrides extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_attribute_overrides_class}
  /// Reflective [Class] handle for [AttributeOverrides].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<AttributeOverrides> CLASS = Class<AttributeOverrides>(null, PackageNames.DATA);

  /// {@template jetleaf_attribute_overrides_overrides}
  /// The grouped overrides, applied in declaration order.
  ///
  /// {@endtemplate}
  final List<AttributeOverride> overrides;

  /// {@macro jetleaf_attribute_overrides_annotation}
  const AttributeOverrides(this.overrides);

  @override
  Type get annotationType => AttributeOverrides;

  @override
  List<Object?> equalizedProperties() => [overrides];
}