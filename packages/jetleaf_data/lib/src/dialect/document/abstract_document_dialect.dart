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

import '../../mapping/entity_metadata.dart';
import '../base/document_dialect.dart';

/// {@template jetleaf_abstract_document_dialect}
/// Shared implementation for document dialects: diagnostic document rendering
/// and the default collection drop statement.
///
/// It sits between [DocumentDialect] and a concrete engine dialect (MongoDB is
/// the one shipped here). The intermediate class exists so that two concerns
/// common to every document store live in one place instead of being repeated:
/// - [formatDebugDocument], which turns a Dart filter/sort/update document into
///   a readable, shell-like string for logs and error messages;
/// - [buildDropTableQuery], whose document-store form is
///   `db.<collection>.drop()`.
///
/// The actual translation of `QueryCriteria` into BSON documents stays in the
/// concrete dialect, because it depends on the engine's operators and on its
/// property-to-field resolution.
///
/// ### Contract and invariants
/// - The class adds no state; the optional metadata registry is owned by the
///   `DatabaseDialect` base class.
/// - Subclasses inherit the diagnostic renderer unchanged; a dialect that
///   needs a different representation overrides the members it must.
///
/// ### See Also
/// - [DocumentDialect]
/// - [EntityMetadata]
/// - [formatDebugDocument]
/// - [debugDocument]
/// {@endtemplate}
abstract class AbstractDocumentDialect extends DocumentDialect {
  /// {@template abstract_document_dialect_constructor}
  /// Creates a document dialect, optionally with an explicit metadata registry.
  ///
  /// ### Parameters
  /// - [metadataRegistry]: the registry used to resolve related entities, or
  ///   `null` to use the shared runtime registry. It is forwarded to the base
  ///   `DatabaseDialect`, whose `getMetadataRegistry` falls back to
  ///   `DefaultEntityMetadataRegistry.instance` when it is `null`.
  ///
  /// ### Notes
  /// The constructor is `const`, so a supplied registry must itself be a
  /// compile-time constant. Concrete dialects such as `MongoDialect` forward
  /// this parameter through `super.metadataRegistry`.
  ///
  /// ### Example
  /// ```dart
  /// class MyDocumentDialect extends AbstractDocumentDialect {
  ///   const MyDocumentDialect([super.metadataRegistry]);
  /// }
  ///
  /// const dialect = MyDocumentDialect();
  /// ```
  /// {@endtemplate}
  const AbstractDocumentDialect([super.metadataRegistry]);

  @override
  String buildDropTableQuery(EntityMetadata<dynamic> metadata) => 'db.${metadata.getTableName()}.drop()';

  /// {@template abstract_document_dialect_format_debug_document}
  /// Formats [document] as a human-readable diagnostic string for logging.
  ///
  /// The renderer walks maps and lists recursively and prints them in a shape
  /// close to the MongoDB shell: map keys are quoted, strings are quoted,
  /// nested collections are inlined, and dates become `ISODate(...)` with a
  /// UTC ISO-8601 payload. It is meant to be read by a person in a log line or
  /// an exception message, not to be parsed or sent to the server.
  ///
  /// ### Parameters
  /// - [document]: any value; typically the filter, sort or update map a
  ///   dialect produced. `null` renders as `null`.
  ///
  /// ### Returns
  /// A single-line string representation. The top-level call starts the
  /// recursion at depth `0`.
  ///
  /// ### Behavior
  /// | Input | Output |
  /// | --- | --- |
  /// | `null` | `null` |
  /// | `Map<String, Object?>` | `{ "key": value, ... }` |
  /// | `List<Object?>` | `[ item, ... ]` |
  /// | `DateTime` | `ISODate("2025-01-01T00:00:00.000Z")` |
  /// | `String` | `"text"` |
  /// | anything else | its `toString()` |
  ///
  /// ### Notes
  /// - The output is not valid JSON: numbers and booleans are printed bare and
  ///   keys or strings are not escaped.
  /// - A map whose key type is not `String` does not match the map case and
  ///   falls through to `toString()`.
  /// - Nested values are delegated to `_renderDocument`, which increases the
  ///   depth counter but does not currently use it for indentation.
  ///
  /// ### Example
  /// ```dart
  /// final text = AbstractDocumentDialect.formatDebugDocument({
  ///   'age': {'$gte': 18},
  ///   'active': true,
  /// });
  /// // { "age": { "$gte": 18 }, "active": true }
  /// ```
  ///
  /// ### See Also
  /// - [debugDocument]
  /// {@endtemplate}
  static String formatDebugDocument(Object? document) => _renderDocument(document, 0);

  /// {@template abstract_document_dialect_debug_document}
  /// Alias for [formatDebugDocument].
  ///
  /// It exists for call sites that read better with a shorter name. It does no
  /// work of its own and delegates directly, so the two names always produce
  /// the same output and cannot drift apart.
  ///
  /// ### Parameters
  /// - [document]: any value to render; typically a BSON filter, sort or
  ///   update map. `null` renders as `null`.
  ///
  /// ### Returns
  /// The same single-line diagnostic string as [formatDebugDocument].
  ///
  /// ### Notes
  /// Prefer [formatDebugDocument] in new code; this alias is kept for
  /// readability in log statements such as
  /// `log.debug(debugDocument(filter))`.
  ///
  /// ### See Also
  /// - [formatDebugDocument] for the rendering rules.
  /// {@endtemplate}
  static String debugDocument(Object? document) => formatDebugDocument(document);

  /// {@template abstract_document_dialect_render_document}
  /// Recursively renders one document value into the diagnostic string used by
  /// [formatDebugDocument].
  ///
  /// ### Parameters
  /// - [value]: the value to render. Maps and lists are walked; other values
  ///   are formatted directly.
  /// - [depth]: the current nesting level. It is incremented when recursing
  ///   into map entries and list items, but the implementation does not use it
  ///   for indentation today; it is threaded so a future layout can.
  ///
  /// ### Returns
  /// - `null` for a `null` value;
  /// - `{ "key": <rendered>, ... }` for a `Map<String, Object?>`;
  /// - `[ <rendered>, ... ]` for a `List<Object?>`;
  /// - `ISODate("<utc ISO-8601>")` for a [DateTime], converted with
  ///   `toUtc().toIso8601String()`;
  /// - `"<text>"` for a [String];
  /// - `value.toString()` for everything else.
  ///
  /// ### Notes
  /// - Keys and strings are wrapped in double quotes but not escaped, so a
  ///   value containing `"` produces an ambiguous string.
  /// - Matching follows Dart's type patterns: a `List<int>` matches the
  ///   `List<Object?>` case because lists are covariant, while a map with
  ///   non-`String` keys does not match and falls back to `toString()`.
  /// - It is an implementation detail of [formatDebugDocument]; maintainers
  ///   read it to understand the exact output shape.
  ///
  /// ### Example
  /// ```dart
  /// // Called indirectly:
  /// AbstractDocumentDialect.formatDebugDocument([
  ///   DateTime.utc(2025, 1, 1),
  /// ]);
  /// // [ ISODate("2025-01-01T00:00:00.000Z") ]
  /// ```
  ///
  /// ### See Also
  /// - [formatDebugDocument]
  /// {@endtemplate}
  static String _renderDocument(Object? value, int depth) {
    switch (value) {
      case null:
        return 'null';
      case Map<String, Object?> map:
        final entries = map.entries
          .map((entry) => '"${entry.key}": ${_renderDocument(entry.value, depth + 1)}')
          .join(', ');
        return '{ $entries }';
      case List<Object?> list:
        return '[ ${list.map((item) => _renderDocument(item, depth + 1)).join(', ')} ]';
      case DateTime dt:
        return 'ISODate("${dt.toUtc().toIso8601String()}")';
      case String s:
        return '"$s"';
      default:
        return '$value';
    }
  }
}
