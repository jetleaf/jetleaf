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

import 'package:jetleaf_data/annotation.dart';

import '../document/abstract_document_dialect.dart';

/// {@template jetleaf_mongo_index_specification}
/// Value object describing one MongoDB index and rendering its diagnostic
/// `createIndex` statement.
///
/// It turns the MongoDB annotations into the two documents MongoDB expects:
/// the **key specification** (`{ field: 1 }`, `{ field: 'text' }`,
/// `{ location: '2dsphere' }`, ...) and the **options** (`name`, `unique`,
/// `sparse`, `expireAfterSeconds`, `weights`). [render] then produces the
/// shell-like `db.<collection>.createIndex(...)` string used for logs,
/// migration scripts and diagnostics.
///
/// The named factories build a specification directly from an annotation:
/// - [MongoIndexSpecification.indexed] from [Indexed];
/// - [MongoIndexSpecification.compound] from [CompoundIndex];
/// - [MongoIndexSpecification.text] from a set of [TextIndexed] fields;
/// - [MongoIndexSpecification.geoSpatial] from [GeoSpatialIndexed].
///
/// ### Usage Example
/// ```dart
/// final spec = MongoIndexSpecification.indexed(
///   'users',
///   'email',
///   const Indexed(unique: true),
/// );
/// print(spec.render());
/// // db.users.createIndex({ "email": 1 }, { "unique": true })
/// ```
///
/// ### Contract and invariants
/// - [keys] is never empty and is copied on input and output.
/// - [render] is diagnostic only: it is not a driver call and the statement is
///   not meant to be parsed back.
/// - Numeric compound directions are stored as [int] where possible, so `1`
///   and `1.0` render consistently.
///
/// ### See Also
/// - [Indexed]
/// - [CompoundIndex]
/// - [TextIndexed]
/// - [GeoSpatialIndexed]
/// - `MongoDialect.buildCreateIndexQuery`
/// {@endtemplate}
final class MongoIndexSpecification with EqualsAndHashCode {
  /// {@template jetleaf_mongo_index_specification_class}
  /// Reflective [Class] handle for [MongoIndexSpecification].
  ///
  /// It identifies the value object to the Jetleaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<MongoIndexSpecification> CLASS = Class<MongoIndexSpecification>(null, PackageNames.DATA);

  /// {@template jetleaf_mongo_index_specification_collection}
  /// The collection the index belongs to.
  ///
  /// It is stored verbatim and used as the prefix of the [render] output. It is
  /// exposed by [getCollection].
  /// {@endtemplate}
  final String collection;

  /// {@template jetleaf_mongo_index_specification_keys}
  /// The key specification: field name to direction or index type.
  ///
  /// Values are `1`/`-1` for ordered indexes, or strings such as `'text'`,
  /// `'2dsphere'`, `'2d'`, `'hashed'`.
  /// {@endtemplate}
  final Map<String, Object?> keys;

  /// {@template jetleaf_mongo_index_specification_name}
  /// The explicit index name, or `null` to let MongoDB derive one.
  ///
  /// It is copied into the options document by [toOptions] only when non-null,
  /// and returned unchanged by [getName].
  /// {@endtemplate}
  final String? name;

  /// {@template jetleaf_mongo_index_specification_unique}
  /// Whether the index enforces unique key combinations.
  ///
  /// Defaults to `false`. [toOptions] emits `unique: true` only when set, and
  /// [isUnique] exposes the value.
  /// {@endtemplate}
  final bool unique;

  /// {@template jetleaf_mongo_index_specification_sparse}
  /// Whether documents missing every indexed field are omitted.
  ///
  /// Defaults to `false`. [toOptions] emits `sparse: true` only when set, and
  /// [isSparse] exposes the value.
  /// {@endtemplate}
  final bool sparse;

  /// {@template jetleaf_mongo_index_specification_expire_after_seconds}
  /// TTL in seconds, or `null` for a non-TTL index.
  ///
  /// When set, MongoDB deletes documents once their indexed date value is older
  /// than this many seconds. [toOptions] emits the option only when non-null,
  /// and [getExpireAfterSeconds] exposes it.
  /// {@endtemplate}
  final int? expireAfterSeconds;

  /// {@template jetleaf_mongo_index_specification_weights}
  /// Per-field weights for a text index, or `null` when the index is not a
  /// text index.
  ///
  /// Weights rank matches higher for the fields they name. The map is copied
  /// into an unmodifiable map at construction; [getWeights] returns a mutable
  /// copy and [toOptions] emits it as the `weights` option.
  /// {@endtemplate}
  final Map<String, int>? weights;

  /// {@template jetleaf_mongo_index_specification_extra_options}
  /// Additional index options merged into [toOptions] after the named ones.
  ///
  /// Used for options that have no dedicated field, such as the geospatial
  /// `min`, `max` and `bits` settings. The map is copied to an unmodifiable map
  /// at construction and [toOptions] copies it again into the returned
  /// document.
  /// {@endtemplate}
  final Map<String, Object?> extraOptions;

  /// {@template jetleaf_mongo_index_specification_constructor}
  /// Creates an index specification.
  ///
  /// ### Parameters
  /// - [collection]: the target collection.
  /// - [keys]: the key specification; must not be empty.
  /// - [name]: optional explicit index name.
  /// - [unique]: whether the index is unique.
  /// - [sparse]: whether the index is sparse.
  /// - [expireAfterSeconds]: optional TTL.
  /// - [weights]: optional text-index weights.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [keys] is empty.
  /// {@endtemplate}
  MongoIndexSpecification({
    required this.collection,
    required Map<String, Object?> keys,
    this.name,
    this.unique = false,
    this.sparse = false,
    this.expireAfterSeconds,
    Map<String, int>? weights,
    Map<String, Object?> extraOptions = const {},
  })  : keys = Map<String, Object?>.unmodifiable(keys),
        weights = weights == null ? null : Map<String, int>.unmodifiable(weights),
        extraOptions = Map<String, Object?>.unmodifiable(extraOptions) {
    if (keys.isEmpty) {
      throw IllegalArgumentException('keys: must not be empty (got keys)');
    }
  }

  /// {@template jetleaf_mongo_index_specification_indexed}
  /// Builds a single-field ascending index from [indexed].
  ///
  /// [field] is the stored document field name, so callers resolve the entity
  /// property before calling this factory.
  /// {@endtemplate}
  factory MongoIndexSpecification.indexed(
    String collection,
    String field, [
    Indexed indexed = const Indexed(),
  ]) {
    return MongoIndexSpecification(
      collection: collection,
      keys: {field: 1},
      name: indexed.name,
      unique: indexed.unique,
      sparse: indexed.sparse,
      expireAfterSeconds: indexed.expireAfterSeconds,
    );
  }

  /// {@template jetleaf_mongo_index_specification_compound}
  /// Builds a compound index from [compound].
  ///
  /// The [CompoundIndex.def] string is parsed by [parseCompoundDef], and the
  /// annotation's name and uniqueness are carried into the specification.
  ///
  /// ### Parameters
  /// - [collection]: the target collection.
  /// - [compound]: the annotation holding the key definition and options.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [CompoundIndex.def] has no entries, an
  /// entry without a colon, an empty field name or no keys at all, and
  /// [IllegalArgumentException] when a direction token is empty.
  ///
  /// ### See Also
  /// - [parseCompoundDef]
  /// {@endtemplate}
  factory MongoIndexSpecification.compound(String collection, CompoundIndex compound) {
    return MongoIndexSpecification(
      collection: collection,
      keys: parseCompoundDef(compound.def),
      name: compound.name,
      unique: compound.unique,
      sparse: compound.sparse,
      expireAfterSeconds: compound.expireAfterSeconds,
    );
  }

  /// {@template jetleaf_mongo_index_specification_text}
  /// Builds a text index over every field in [fields].
  ///
  /// Each entry contributes a `'text'` key, and its [TextIndexed.weight]
  /// becomes the text-index weight.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [fields] is empty.
  /// {@endtemplate}
  factory MongoIndexSpecification.text(
    String collection,
    Map<String, TextIndexed> fields, {
    String? name,
  }) {
    if (fields.isEmpty) {
      throw IllegalArgumentException('fields: must not be empty (got fields)');
    }

    return MongoIndexSpecification(
      collection: collection,
      keys: {for (final field in fields.keys) field: 'text'},
      name: name,
      weights: {for (final entry in fields.entries) entry.key: entry.value.getWeight()},
    );
  }

  /// {@template jetleaf_mongo_index_specification_geo_spatial}
  /// Builds a `2dsphere` index on [field] from [geoSpatial].
  ///
  /// ### Parameters
  /// - [collection]: the target collection.
  /// - [field]: the stored field holding the GeoJSON value.
  /// - [geoSpatial]: the annotation supplying the index settings. Its `name`,
  ///   `sparse`, `min`, `max` and `bits` options are carried into the
  ///   specification.
  ///
  /// ### Returns
  /// A specification with `{ field: '2dsphere' }` as its keys and the
  /// annotation's options.
  ///
  /// ### See Also
  /// - [MongoIndexSpecification.indexed]
  /// {@endtemplate}
  factory MongoIndexSpecification.geoSpatial(
    String collection,
    String field, [
    GeoSpatialIndexed geoSpatial = const GeoSpatialIndexed(),
  ]) {
    return MongoIndexSpecification(
      collection: collection,
      keys: {field: '2dsphere'},
      name: geoSpatial.name,
      sparse: geoSpatial.sparse,
      extraOptions: {
        if (geoSpatial.min != null) 'min': geoSpatial.min,
        if (geoSpatial.max != null) 'max': geoSpatial.max,
        if (geoSpatial.bits != null) 'bits': geoSpatial.bits,
      },
    );
  }

  /// {@template jetleaf_mongo_index_specification_get_collection}
  /// Returns the target collection.
  ///
  /// ### Returns
  /// The value stored in [collection]; never `null`.
  ///
  /// ### See Also
  /// - [render]
  /// {@endtemplate}
  String getCollection() => collection;

  /// {@template jetleaf_mongo_index_specification_get_keys}
  /// Returns a mutable copy of the key specification.
  ///
  /// The stored [keys] map is unmodifiable; this copy lets callers adjust the
  /// key document (for example to feed it to a driver) without affecting the
  /// specification.
  ///
  /// ### Returns
  /// A new map with the same entries as [keys].
  /// {@endtemplate}
  Map<String, Object?> getKeys() => Map<String, Object?>.from(keys);

  /// {@template jetleaf_mongo_index_specification_get_name}
  /// Returns the explicit index name, or `null`.
  ///
  /// ### Returns
  /// The value stored in [name]; `null` when MongoDB should derive the name.
  /// {@endtemplate}
  String? getName() => name;

  /// {@template jetleaf_mongo_index_specification_is_unique}
  /// Returns whether the index is unique.
  ///
  /// ### Returns
  /// The value stored in [unique]; `false` by default.
  /// {@endtemplate}
  bool isUnique() => unique;

  /// {@template jetleaf_mongo_index_specification_is_sparse}
  /// Returns whether the index is sparse.
  ///
  /// ### Returns
  /// The value stored in [sparse]; `false` by default.
  /// {@endtemplate}
  bool isSparse() => sparse;

  /// {@template jetleaf_mongo_index_specification_get_expire_after_seconds}
  /// Returns the TTL in seconds, or `null`.
  ///
  /// ### Returns
  /// The value stored in [expireAfterSeconds]; `null` when the index is not a
  /// TTL index.
  /// {@endtemplate}
  int? getExpireAfterSeconds() => expireAfterSeconds;

  /// {@template jetleaf_mongo_index_specification_get_weights}
  /// Returns a mutable copy of the text-index weights, or `null`.
  ///
  /// The stored [weights] map is unmodifiable; this copy can be modified
  /// freely. It is `null` when the index is not a text index.
  ///
  /// ### Returns
  /// A new map of field names to weights, or `null`.
  /// {@endtemplate}
  Map<String, int>? getWeights() => weights == null ? null : Map<String, int>.from(weights!);

  /// {@template jetleaf_mongo_index_specification_to_options}
  /// Returns the `createIndex` options document.
  ///
  /// Only meaningful options are included: [name] when set, [unique] and
  /// [sparse] when `true`, [expireAfterSeconds] when non-null, and [weights]
  /// for a text index. An index with defaults yields `{}`.
  /// {@endtemplate}
  Map<String, Object?> toOptions() {
    return <String, Object?>{
      if (name != null) 'name': name,
      if (unique) 'unique': true,
      if (sparse) 'sparse': true,
      if (expireAfterSeconds != null) 'expireAfterSeconds': expireAfterSeconds,
      if (weights != null) 'weights': Map<String, int>.from(weights!),
      ...extraOptions,
    };
  }

  /// {@template jetleaf_mongo_index_specification_render}
  /// Renders the diagnostic `db.<collection>.createIndex(...)` statement.
  ///
  /// The key and option documents are formatted with
  /// [AbstractDocumentDialect.formatDebugDocument], so the output resembles a
  /// MongoDB shell command but is intended for logs and diagnostics only.
  /// {@endtemplate}
  String render() {
    final options = toOptions();
    final keysText = AbstractDocumentDialect.formatDebugDocument(keys);
    if (options.isEmpty) {
      return 'db.$collection.createIndex($keysText)';
    }
    return 'db.$collection.createIndex($keysText, ${AbstractDocumentDialect.formatDebugDocument(options)})';
  }

  /// Alias for [render].
  ///
  /// {@macro jetleaf_mongo_index_specification_render}
  String getDiagnostic() => render();

  /// {@template jetleaf_mongo_index_specification_parse_compound_def}
  /// Parses a [CompoundIndex.def] string into a key specification.
  ///
  /// ### Accepted grammar
  /// An optional surrounding `{ ... }`, then comma-separated entries of
  /// `field: direction`. Field names may be quoted with single or double
  /// quotes. Directions may be:
  /// - integers, such as `1` or `-1`;
  /// - quoted or bare words, such as `"text"`, `text`, `2dsphere`,
  ///   `hashed`.
  ///
  /// Both `"{'lastName': 1, 'firstName': -1}"` and
  /// `"lastName:1,firstName:-1"` are accepted.
  ///
  /// ### Returns
  /// A mutable map from field name to direction ([int] for numeric
  /// directions, [String] otherwise).
  ///
  /// ### Throws
  /// [IllegalArgumentException] for an empty definition, an entry without a
  /// colon, an empty field name or a definition that yields no keys, and
  /// [IllegalArgumentException] when an entry's direction is empty.
  /// {@endtemplate}
  static Map<String, Object?> parseCompoundDef(String def) {
    var text = def.trim();
    if (text.startsWith('{')) {
      text = text.substring(1);
    }
    if (text.endsWith('}')) {
      text = text.substring(0, text.length - 1);
    }

    final keys = <String, Object?>{};
    for (final entry in _splitTopLevel(text)) {
      final trimmed = entry.trim();
      if (trimmed.isEmpty) {
        continue;
      }

      final colon = trimmed.lastIndexOf(':');
      if (colon <= 0 || colon == trimmed.length - 1) {
        throw IllegalArgumentException('Invalid compound index entry: "$trimmed"');
      }

      final field = _unquote(trimmed.substring(0, colon).trim());
      final direction = _parseDirection(trimmed.substring(colon + 1).trim());
      if (field.isEmpty) {
        throw IllegalArgumentException('Empty field name in compound index: "$trimmed"');
      }
      keys[field] = direction;
    }

    if (keys.isEmpty) {
      throw IllegalArgumentException('Compound index definition has no keys: "$def"');
    }
    return keys;
  }

  /// {@template jetleaf_mongo_index_specification_split_top_level}
  /// Splits [text] on commas that are outside quotes and braces.
  ///
  /// It keeps compound definitions with quoted field names or nested braces
  /// intact while still separating ordinary entries.
  /// {@endtemplate}
  static List<String> _splitTopLevel(String text) {
    final parts = <String>[];
    final buffer = StringBuffer();
    var quote = '';
    var depth = 0;

    for (var i = 0; i < text.length; i++) {
      final char = text[i];
      if (quote.isNotEmpty) {
        buffer.write(char);
        if (char == quote && (i == 0 || text[i - 1] != '\\')) {
          quote = '';
        }
        continue;
      }

      if (char == "'" || char == '"') {
        quote = char;
        buffer.write(char);
        continue;
      }
      if (char == '{' || char == '[' || char == '(') {
        depth++;
        buffer.write(char);
        continue;
      }
      if (char == '}' || char == ']' || char == ')') {
        depth--;
        buffer.write(char);
        continue;
      }
      if (char == ',' && depth == 0) {
        parts.add(buffer.toString());
        buffer.clear();
        continue;
      }
      buffer.write(char);
    }
    parts.add(buffer.toString());
    return parts;
  }

  /// {@template jetleaf_mongo_index_specification_unquote}
  /// Removes one matching pair of surrounding single or double quotes.
  ///
  /// Quotes are stripped only when both ends are the same quote character and
  /// the value is at least two characters long; otherwise [value] is returned
  /// unchanged. Escapes inside the value are not interpreted.
  ///
  /// ### Parameters
  /// - [value]: a raw token from a compound definition.
  ///
  /// ### Returns
  /// The token without its outer quotes.
  /// {@endtemplate}
  static String _unquote(String value) {
    if (value.length >= 2) {
      final first = value[0];
      final last = value[value.length - 1];
      if ((first == "'" || first == '"') && first == last) {
        return value.substring(1, value.length - 1);
      }
    }
    return value;
  }

  /// {@template jetleaf_mongo_index_specification_parse_direction}
  /// Converts a direction token into an [int] or a normalized [String].
  ///
  /// Numeric tokens become [int] when integral, otherwise [double]. Quoted or
  /// bare words are unquoted and lower-cased, so `"Text"` and `text` agree.
  /// {@endtemplate}
  static Object _parseDirection(String value) {
    final token = _unquote(value).trim();
    if (token.isEmpty) {
      throw IllegalArgumentException('Empty index direction');
    }

    final asInt = int.tryParse(token);
    if (asInt != null) {
      return asInt;
    }
    final asDouble = double.tryParse(token);
    if (asDouble != null) {
      return asDouble;
    }
    return token.toLowerCase();
  }

  @override
  List<Object?> equalizedProperties() => [
    collection,
    keys,
    name,
    unique,
    sparse,
    expireAfterSeconds,
    weights,
    extraOptions,
  ];
}