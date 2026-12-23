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
import 'package:meta/meta_meta.dart';

/// {@template jetleaf_collection_table_annotation}
/// Describes the **child table** that stores the values of an
/// [ElementCollection].
///
/// [name] is the table (or document key) holding one row per element and
/// [joinColumn] is the column referencing the owning entity's identifier. A
/// [valueColumn] may be supplied for the element value itself.
///
/// ### Usage Example
/// ```dart
/// @ElementCollection()
/// @CollectionTable(name: 'user_tags', joinColumn: 'user_id', valueColumn: 'tag')
/// List<String> tags = [];
/// ```
///
/// ### See Also
/// - [ElementCollection]
/// {@endtemplate}
@Target({TargetKind.field})
final class CollectionTable extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_CollectionTable_class}
  /// Reflective [Class] handle for [CollectionTable].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<CollectionTable> CLASS = Class<CollectionTable>(null, PackageNames.DATA);

  /// {@template jetleaf_collection_table_name}
  /// The child table or collection name; `null` lets the builder derive one.
  ///
  /// The derived name usually combines the owning entity and the collection
  /// property.
  /// {@endtemplate}
  final String? name;

  /// {@template jetleaf_collection_table_join_column}
  /// The column referencing the owning entity's identifier.
  ///
  /// Every row of the child table carries it so elements can be grouped back
  /// under their owner.
  /// {@endtemplate}
  final String? joinColumn;

  /// {@template jetleaf_collection_table_value_column}
  /// The column storing the element value.
  ///
  /// `null` lets the builder derive it from the element type or the property
  /// name.
  /// {@endtemplate}
  final String? valueColumn;

  /// {@macro jetleaf_collection_table_annotation}
  const CollectionTable({this.name, this.joinColumn, this.valueColumn});

  @override
  Type get annotationType => CollectionTable;

  @override
  List<Object?> equalizedProperties() => [name, joinColumn, valueColumn];
}

/// {@template jetleaf_element_collection_annotation}
/// Maps a collection of **simple values or embeddables** that does not have its
/// own entity identity.
///
/// Unlike a `@OneToMany`, the elements are not entities: they live in a child
/// table described by [CollectionTable] (or an embedded document key), keyed by
/// the owning entity's identifier. The metadata builder records this as a
/// `RelationshipType.oneToMany` relationship carrying the collection table and
/// join column, and keeps the field accessible through the entity metadata.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// class User {
///   @Id()
///   String? id;
///
///   @ElementCollection()
///   @CollectionTable(name: 'user_tags', joinColumn: 'user_id')
///   List<String> tags = [];
///
///   User();
/// }
/// ```
///
/// ### Design Notes
/// The framework records the mapping and its columns but does not yet run a
/// full child-collection persistence engine; simple element collections are
/// metadata-level mappings.
///
/// ### See Also
/// - [CollectionTable]
/// - [MappedCollection]
/// {@endtemplate}
@Target({TargetKind.field})
final class ElementCollection extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_ElementCollection_class}
  /// Reflective [Class] handle for [ElementCollection].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<ElementCollection> CLASS = Class<ElementCollection>(null, PackageNames.DATA);

  /// {@macro jetleaf_element_collection_annotation}
  const ElementCollection();

  @override
  Type get annotationType => ElementCollection;

  @override
  List<Object?> equalizedProperties() => [ElementCollection];
}

/// {@template jetleaf_mapped_collection_annotation}
/// Maps a `Map`-like or collection field onto a single named document/column
/// value when a child table is not wanted.
///
/// [name] overrides the storage key; when omitted the field name is used. The
/// annotation is recorded on `RelationshipMetadata` alongside
/// [ElementCollection], so tooling can tell a keyed collection mapping from a
/// plain child-table one.
///
/// ### Usage Example
/// ```dart
/// @MappedCollection(name: 'settings')
/// Map<String, String> attributes = {};
/// ```
///
/// ### See Also
/// - [ElementCollection]
/// {@endtemplate}
@Target({TargetKind.field})
final class MappedCollection extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_MappedCollection_class}
  /// Reflective [Class] handle for [MappedCollection].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<MappedCollection> CLASS = Class<MappedCollection>(null, PackageNames.DATA);

  /// {@template jetleaf_mapped_collection_name}
  /// The storage key; `null` means the field name.
  ///
  /// It overrides the column or document key the collection is written to.
  /// {@endtemplate}
  final String? name;

  /// {@macro jetleaf_mapped_collection_annotation}
  const MappedCollection({this.name});

  @override
  Type get annotationType => MappedCollection;

  @override
  List<Object?> equalizedProperties() => [name];
}