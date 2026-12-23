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

/// {@template jetleaf_document_reference_contract}
/// Contract for annotations that mark a property as a **reference** to
/// another persistent document.
///
/// A reference does not embed the target document. The mapping layer records
/// the property, stores the target's identifier in a dedicated field and
/// rebuilds the target from that identifier when the owner is read. Engine
/// packages provide the concrete annotation - MongoDB declares `@DBRef` in
/// `jetleaf_data_mongo` - while this contract lets the engine-neutral mapping
/// layer recognise any of them without depending on a specific database.
///
/// ### Implementations
/// An annotation implementing this contract is detected by
/// `EntityMetadataBuilder`, which maps the property to a stored reference
/// column and records it on the entity metadata. The stored field name is
/// [getFieldName] when declared, otherwise `<snake_case property>_<target id>`.
///
/// ### See Also
/// - [Document]
/// - [DBField]
/// {@endtemplate}
abstract interface class DocumentReference {
  /// {@template jetleaf_document_reference_contract_field_name}
  /// The document field that stores the reference, or `null` to derive one
  /// from the property name and the target's identifier column.
  /// {@endtemplate}
  String? getFieldName();

  /// {@template jetleaf_document_reference_contract_lazy}
  /// Whether the referenced target is resolved lazily on first access.
  ///
  /// When `true`, a read installs an identifier-only stub that the persistence
  /// layer can later resolve through its lazy-loading contracts instead of
  /// fetching the whole target eagerly.
  /// {@endtemplate}
  bool isLazy();

  /// {@template jetleaf_document_reference_contract_collection}
  /// The collection holding the target documents, or `null` to use the target
  /// entity's mapped collection.
  /// {@endtemplate}
  String? getCollection();
}

/// {@template jetleaf_tailable_query}
/// Contract for annotations that mark a repository method as returning a
/// **tailable** cursor.
///
/// The concrete annotation lives in the document engine package - MongoDB
/// declares `@Tailable` in `jetleaf_data_mongo` - while this contract lets the
/// engine-neutral repository proxy recognise it without depending on that
/// package. The proxy reads the annotation through reflection and routes the
/// stream to a `TailableQueryClient` when the active client implements it.
///
/// ### See Also
/// - `TailableQueryClient`
/// {@endtemplate}
abstract interface class TailableQuery {
  /// {@template jetleaf_tailable_query_await_data}
  /// Whether the cursor blocks briefly for new data instead of completing at
  /// the end of the result set.
  /// {@endtemplate}
  bool isAwaitData();

  /// {@template jetleaf_tailable_query_max_await_time}
  /// Maximum time in milliseconds the cursor waits for new data on each poll,
  /// or `null` for the driver default.
  /// {@endtemplate}
  int? getMaxAwaitTimeMS();
}

/// {@template jetleaf_mongo_document_annotation}
/// Maps a persistent class to a MongoDB **collection**.
///
/// It is the document-store counterpart of `Entity`/`Table`: the class is still
/// a persistent entity, and this annotation only supplies the collection name
/// used for reads and writes. When [collection] is omitted, the mapping layer's
/// default naming strategy derives the collection from the class name.
///
/// ### Usage Example
/// ```dart
/// @Document('users')
/// class User {
///   @Id()
///   String? id;
/// }
/// ```
///
/// ### See Also
/// - [DBField]
/// - [Indexed]
/// - [CompoundIndex]
/// - `DBRef`
/// {@endtemplate}
@Target({TargetKind.classType})
final class Document extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_mongo_document_annotation_class}
  /// Reflective [Class] handle for [Document].
  ///
  /// [Class] is Jetleaf's runtime type descriptor, carrying the package name
  /// [PackageNames.DATA] so the container and reflection utilities can locate
  /// the declaration.
  /// {@endtemplate}
  static final Class<Document> CLASS = Class<Document>(null, PackageNames.DATA);

  /// {@template jetleaf_mongo_document_annotation_collection}
  /// The explicit collection name, or `null` to let the mapping layer derive
  /// one from the class name.
  /// {@endtemplate}
  final String? collection;

  /// {@macro jetleaf_mongo_document_annotation}
  const Document([this.collection]);

  /// {@template jetleaf_mongo_document_annotation_get_collection}
  /// Returns the explicit collection name, or `null` when it was not set.
  /// {@endtemplate}
  String? getCollection() => collection;

  @override
  Type get annotationType => Document;

  @override
  List<Object?> equalizedProperties() => [collection];
}

/// {@template jetleaf_mongo_field_annotation}
/// Overrides the **document field name** used to store an entity property.
///
/// By default a property is stored under its own name (or under the mapping
/// layer's naming strategy). [DBField] lets the stored key differ from the Dart
/// property, which is useful when documents are shared with other clients or
/// when the collection predates the current class shape.
///
/// ### Usage Example
/// ```dart
/// @Document('users')
/// class User {
///   @DBField('email_address')
///   String? email;
/// }
/// ```
///
/// ### See Also
/// - [Document]
/// - `Column`
/// {@endtemplate}
@Target({TargetKind.field})
final class DBField extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_mongo_field_annotation_class}
  /// Reflective [Class] handle for [DBField].
  ///
  /// It identifies the annotation to the Jetleaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<DBField> CLASS = Class<DBField>(null, PackageNames.DATA);

  /// {@template jetleaf_mongo_field_annotation_name}
  /// The stored field name, or `null` to keep the property name.
  /// {@endtemplate}
  final String? name;

  /// {@macro jetleaf_mongo_field_annotation}
  const DBField([this.name]);

  /// {@template jetleaf_mongo_field_annotation_get_name}
  /// Returns the stored field name, or `null` when it was not set.
  /// {@endtemplate}
  String? getName() => name;

  @override
  Type get annotationType => DBField;

  @override
  List<Object?> equalizedProperties() => [name];
}

/// {@template jetleaf_mongo_indexed_annotation}
/// Declares a **single-field index** on a document property.
///
/// The index is created on the property's stored field name with ascending
/// order. The optional settings mirror MongoDB's `createIndex` options:
/// - [name]: explicit index name; when omitted MongoDB derives one;
/// - [unique]: reject duplicate key values;
/// - [sparse]: skip documents that do not contain the field;
/// - [expireAfterSeconds]: turn the index into a TTL index that removes
///   documents once the field's date value is older than the given number of
///   seconds.
///
/// ### Usage Example
/// ```dart
/// @Document('sessions')
/// class Session {
///   @Indexed(unique: true)
///   String? token;
///
///   @Indexed(expireAfterSeconds: 3600)
///   DateTime? expiresAt;
/// }
/// ```
///
/// ### See Also
/// - [CompoundIndex]
/// - [TextIndexed]
/// - [GeoSpatialIndexed]
/// {@endtemplate}
@Target({TargetKind.field})
final class Indexed extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_mongo_indexed_annotation_class}
  /// Reflective [Class] handle for [Indexed].
  ///
  /// It identifies the annotation to the Jetleaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<Indexed> CLASS = Class<Indexed>(null, PackageNames.DATA);

  /// {@template jetleaf_mongo_indexed_annotation_name}
  /// The explicit index name, or `null` to let MongoDB derive one.
  /// {@endtemplate}
  final String? name;

  /// {@template jetleaf_mongo_indexed_annotation_unique}
  /// Whether the index enforces unique key values.
  /// {@endtemplate}
  final bool unique;

  /// {@template jetleaf_mongo_indexed_annotation_sparse}
  /// Whether documents missing the field are omitted from the index.
  /// {@endtemplate}
  final bool sparse;

  /// {@template jetleaf_mongo_indexed_annotation_expire_after_seconds}
  /// TTL in seconds for documents whose indexed field is a date, or `null`
  /// for a non-TTL index.
  /// {@endtemplate}
  final int? expireAfterSeconds;

  /// {@macro jetleaf_mongo_indexed_annotation}
  const Indexed({
    this.name,
    this.unique = false,
    this.sparse = false,
    this.expireAfterSeconds,
  });

  @override
  Type get annotationType => Indexed;

  @override
  List<Object?> equalizedProperties() => [name, unique, sparse, expireAfterSeconds];
}

/// {@template jetleaf_mongo_compound_index_annotation}
/// Declares a **compound index** spanning several fields on a document class.
///
/// [def] describes the keys and their directions in a shell-like form, for
/// example `"{'lastName': 1, 'firstName': -1}"` or the shorter
/// `"lastName:1,firstName:-1"`. Both forms are accepted; see
/// `MongoIndexSpecification` for the exact grammar.
///
/// ### Usage Example
/// ```dart
/// @Document('users')
/// @CompoundIndex(name: 'idx_name', def: "{'lastName': 1, 'firstName': 1}", unique: true)
/// class User {
///   String? firstName;
///   String? lastName;
/// }
/// ```
///
/// ### See Also
/// - [Indexed]
/// - [TextIndexed]
/// {@endtemplate}
@Target({TargetKind.classType})
final class CompoundIndex extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_mongo_compound_index_annotation_class}
  /// Reflective [Class] handle for [CompoundIndex].
  ///
  /// It identifies the annotation to the Jetleaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<CompoundIndex> CLASS = Class<CompoundIndex>(null, PackageNames.DATA);

  /// {@template jetleaf_mongo_compound_index_annotation_name}
  /// The explicit index name, or `null` to let MongoDB derive one.
  /// {@endtemplate}
  final String? name;

  /// {@template jetleaf_mongo_compound_index_annotation_def}
  /// The key definition, such as `"{'lastName': 1, 'firstName': -1}"`.
  /// {@endtemplate}
  final String def;

  /// {@template jetleaf_mongo_compound_index_annotation_unique}
  /// Whether the index enforces unique key combinations.
  /// {@endtemplate}
  final bool unique;

  /// {@template jetleaf_mongo_compound_index_annotation_sparse}
  /// Whether documents missing every indexed field are omitted from the index.
  /// {@endtemplate}
  final bool sparse;

  /// {@template jetleaf_mongo_compound_index_annotation_expire_after_seconds}
  /// TTL in seconds for a compound index whose leading field is a date, or
  /// `null` for a non-TTL index.
  /// {@endtemplate}
  final int? expireAfterSeconds;

  /// {@macro jetleaf_mongo_compound_index_annotation}
  const CompoundIndex({
    this.name,
    required this.def,
    this.unique = false,
    this.sparse = false,
    this.expireAfterSeconds,
  }) : assert(def.length > 0, 'def must not be empty');

  @override
  Type get annotationType => CompoundIndex;

  @override
  List<Object?> equalizedProperties() => [name, def, unique, sparse, expireAfterSeconds];
}

/// {@template jetleaf_mongo_text_indexed_annotation}
/// Includes a property in the collection's **text index** with a given
/// [weight].
///
/// A text index is collection-wide: every property annotated with
/// [TextIndexed] contributes one key with the value `"text"`, and its [weight]
/// controls how strongly matches on that field score. Fields with higher
/// weights rank higher in `$text` search results.
///
/// ### Usage Example
/// ```dart
/// @Document('articles')
/// class Article {
///   @TextIndexed(weight: 5)
///   String? title;
///
///   @TextIndexed()
///   String? body;
/// }
/// ```
///
/// ### See Also
/// - [Indexed]
/// - [CompoundIndex]
/// {@endtemplate}
@Target({TargetKind.field})
final class TextIndexed extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_mongo_text_indexed_annotation_class}
  /// Reflective [Class] handle for [TextIndexed].
  ///
  /// It identifies the annotation to the Jetleaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<TextIndexed> CLASS = Class<TextIndexed>(null, PackageNames.DATA);

  /// {@template jetleaf_mongo_text_indexed_annotation_weight}
  /// The relative weight of the field in the text index; defaults to `1`.
  /// {@endtemplate}
  final int weight;

  /// {@macro jetleaf_mongo_text_indexed_annotation}
  const TextIndexed([this.weight = 1]) : assert(weight > 0, 'weight must be positive');

  /// {@template jetleaf_mongo_text_indexed_annotation_get_weight}
  /// Returns the field weight used by the text index.
  /// {@endtemplate}
  int getWeight() => weight;

  @override
  Type get annotationType => TextIndexed;

  @override
  List<Object?> equalizedProperties() => [weight];
}

/// {@template jetleaf_mongo_geo_spatial_indexed_annotation}
/// Declares a **2dsphere geospatial index** on a document property.
///
/// The stored field must hold GeoJSON geometry (for example a `Point`) or a
/// legacy coordinate pair. MongoDB uses the index for `$geoWithin`,
/// `$geoIntersects` and `$near` queries.
///
/// ### Usage Example
/// ```dart
/// @Document('places')
/// class Place {
///   @GeoSpatialIndexed()
///   Map<String, Object?>? location;
/// }
/// ```
///
/// ### See Also
/// - [Indexed]
/// - [CompoundIndex]
/// {@endtemplate}
@Target({TargetKind.field})
final class GeoSpatialIndexed extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_mongo_geo_spatial_indexed_annotation_class}
  /// Reflective [Class] handle for [GeoSpatialIndexed].
  ///
  /// It identifies the annotation to the Jetleaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<GeoSpatialIndexed> CLASS = Class<GeoSpatialIndexed>(null, PackageNames.DATA);

  /// {@template jetleaf_mongo_geo_spatial_indexed_annotation_name}
  /// The explicit index name, or `null` to let MongoDB derive one.
  /// {@endtemplate}
  final String? name;

  /// {@template jetleaf_mongo_geo_spatial_indexed_annotation_sparse}
  /// Whether documents missing the indexed field are omitted from the index.
  /// {@endtemplate}
  final bool sparse;

  /// {@template jetleaf_mongo_geo_spatial_indexed_annotation_min}
  /// The lower bound of the coordinate range for a legacy `2d` index, or `null`
  /// for MongoDB's default.
  /// {@endtemplate}
  final double? min;

  /// {@template jetleaf_mongo_geo_spatial_indexed_annotation_max}
  /// The upper bound of the coordinate range for a legacy `2d` index, or
  /// `null` for MongoDB's default.
  /// {@endtemplate}
  final double? max;

  /// {@template jetleaf_mongo_geo_spatial_indexed_annotation_bits}
  /// The number of bits of precision for stored coordinates, or `null` for
  /// MongoDB's default.
  /// {@endtemplate}
  final int? bits;

  /// {@macro jetleaf_mongo_geo_spatial_indexed_annotation}
  const GeoSpatialIndexed({
    this.name,
    this.sparse = false,
    this.min,
    this.max,
    this.bits,
  });

  @override
  Type get annotationType => GeoSpatialIndexed;

  @override
  List<Object?> equalizedProperties() => [name, sparse, min, max, bits];
}