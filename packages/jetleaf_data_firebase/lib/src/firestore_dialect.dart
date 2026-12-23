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
import 'package:jetleaf_data/document.dart';
import 'package:jetleaf_data/jetleaf_data.dart' show QueryDerivationException;
import 'package:jetleaf_data/mapping.dart';
import 'package:jetleaf_data/paging.dart';
import 'package:jetleaf_data/query.dart';

/// {@template jetleaf_firestore_type_mapper}
/// Firestore's [DocumentTypeMapper].
///
/// Firestore stores JSON-like values: strings, numbers, booleans, timestamps,
/// geo points, arrays and nested maps. The mapping from Dart attribute values
/// to those representations is inherited from [DocumentTypeMapper], which
/// drives conversions through a [TypeConverterRegistry]. This subclass only
/// gives the Firestore dialect a concrete, engine-named mapper to return.
///
/// ### Contract and invariants
/// - `null` passes through both directions unchanged.
/// - Conversions are delegated to the registry; the mapper adds no rules.
/// - Two mappers are equal when their runtime type and registry match.
///
/// ### See Also
/// - [DocumentTypeMapper]
/// - [FirestoreDialect]
/// {@endtemplate}
final class FirestoreTypeMapper extends DocumentTypeMapper {
  /// {@template jetleaf_firestore_type_mapper_class}
  /// Reflective [Class] handle for [FirestoreTypeMapper].
  ///
  /// It identifies the mapper type in the runtime registry without mirrors
  /// and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<FirestoreTypeMapper> CLASS = Class<FirestoreTypeMapper>(null, PackageNames.DATA);

  /// {@template jetleaf_firestore_type_mapper_constructor}
  /// Creates a Firestore type mapper.
  ///
  /// ### Parameters
  /// - [converters]: the converter registry to use, or `null` for
  ///   [TypeConverterRegistry.instance].
  /// {@endtemplate}
  FirestoreTypeMapper([super.converters]);
}

/// {@template jetleaf_firestore_dialect}
/// A [DocumentDialect] that renders Firestore-shaped query documents.
///
/// It is deliberately lightweight. Firestore queries are structured values -
/// a collection path, a field filter, an ordering and a limit - rather than a
/// statement language, so the executable output of [renderQuery] is the filter
/// document in [RenderedQuery.getDocument]; the string in
/// [RenderedQuery.getSql] is a human-readable diagnostic only.
///
/// ### Supported filter operators
/// | Operator | Firestore filter |
/// | --- | --- |
/// | `equals` | `field: value` |
/// | `notEquals` | `field: {'$ne': value}` |
/// | `greaterThan`, `after` | `$gt` |
/// | `greaterThanEqual` | `$gte` |
/// | `lessThan`, `before` | `$lt` |
/// | `lessThanEqual` | `$lte` |
/// | `between` | `$gte` lower, `$lte` upper |
/// | `in_`, `notIn` | `$in`, `$nin` |
/// | `isTrue`, `isFalse`, `isNull` | the literal |
/// | `isNotNull` | `$ne: null` |
///
/// ### Unsupported operators
/// Firestore has no server-side `LIKE`, regular-expression, emptiness,
/// existence or geo predicate, and it has no case-insensitive equality. The
/// dialect throws [QueryDerivationException] with the reason for those
/// operators instead of emitting a filter that would silently match the wrong
/// documents. Disjunctions are emitted as `{'$or': [...]}`, which a transport
/// maps to Firestore's OR query; the in-memory transport used by the example
/// and tests also evaluates `$regex`, but the dialect never emits it because
/// Firestore has no server-side equivalent.
///
/// ### See Also
/// - [DocumentDialect]
/// - [FirestoreTypeMapper]
/// - [FirestoreDialectContributor]
/// {@endtemplate}
final class FirestoreDialect extends DocumentDialect {
  /// {@template jetleaf_firestore_dialect_class}
  /// Reflective [Class] handle for [FirestoreDialect].
  ///
  /// It identifies the dialect type in the runtime registry without mirrors
  /// and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<FirestoreDialect> CLASS = Class<FirestoreDialect>(null, PackageNames.DATA);

  /// {@template jetleaf_firestore_dialect_constructor}
  /// Creates a Firestore dialect.
  ///
  /// ### Parameters
  /// - [metadataRegistry]: the registry used to resolve related entities while
  ///   translating property paths, or `null` to use the shared runtime
  ///   registry. Forwarded to [DocumentDialect].
  /// {@endtemplate}
  const FirestoreDialect([super.metadataRegistry]);

  @override
  String getName() => 'firestore';

  @override
  FirestoreTypeMapper getTypeMapper() => FirestoreTypeMapper();

  @override
  String escapeIdentifier(String identifier) => identifier;

  @override
  Map<String, Object?> buildFilterDocument(QueryCriteria criteria) {
    final filter = _renderCriterion(
      criteria.getPredicate(),
      _ValueCursor(criteria.getValues()),
      criteria.getMetadata(),
    );

    final metadata = criteria.getMetadata();
    final discriminatorColumn = metadata.getDiscriminatorColumn();
    final discriminatorValue = metadata.getDiscriminatorValue();
    if (metadata.getRootEntityType() != null && discriminatorColumn != null && discriminatorValue != null) {
      return _mergeAnd([
        filter,
        {discriminatorColumn: discriminatorValue},
      ]);
    }
    return filter;
  }

  @override
  Map<String, Object?> buildSortDocument(Sort sort, EntityMetadata<dynamic> metadata) {
    final spec = <String, Object?>{};
    for (final order in sort.toList()) {
      spec[_fieldKey(order.property, metadata)] = order.direction.isDescending() ? -1 : 1;
    }
    return spec;
  }

  @override
  Map<String, Object?> buildInsertDocument(
    EntityMetadata<dynamic> metadata,
    Map<String, Object?> values,
  ) => Map<String, Object?>.from(values);

  @override
  Map<String, Object?> buildUpdateDocument(
    EntityMetadata<dynamic> metadata,
    Map<String, Object?> values,
  ) => {'\$set': Map<String, Object?>.from(values)};

  @override
  Map<String, Object?> buildIdFilter(
    EntityMetadata<dynamic> metadata,
    Object? idValue,
    Object? versionValue,
  ) {
    final id = metadata.getIdColumn();
    final filter = <String, Object?>{if (id != null) id.getName(): idValue};
    final version = metadata.getVersionColumn();
    if (versionValue != null && version != null) {
      filter[version.getName()] = versionValue;
    }
    return filter;
  }

  @override
  RenderedQuery renderQuery(QueryCriteria criteria) {
    final collection = criteria.getMetadata().getTableName();
    final filter = buildFilterDocument(criteria);
    final sort = buildSortDocument(criteria.getSort(), criteria.getMetadata());

    final buffer = StringBuffer('firestore.collection("$collection")');
    if (filter.isNotEmpty) {
      buffer.write('.where(${_formatDocument(filter)})');
    }
    if (sort.isNotEmpty) {
      buffer.write('.orderBy(${_formatDocument(sort)})');
    }
    if (criteria.getLimit() != null) {
      buffer.write('.limit(${criteria.getLimit()})');
    }
    if (criteria.getOffset() != null) {
      buffer.write('.offset(${criteria.getOffset()})');
    }

    switch (criteria.getType()) {
      case QueryType.select:
      case QueryType.exists:
        break;
      case QueryType.count:
        buffer.write('.count()');
      case QueryType.delete:
        buffer.write('.deleteMany()');
      case QueryType.update:
        buffer.write('.updateMany({ \$set: {...} })');
    }

    return RenderedQuery(sql: buffer.toString(), document: filter);
  }

  @override
  String buildInsertQuery(EntityMetadata<dynamic> metadata) {
    final columns = metadata
        .getInsertColumns()
        .map((column) => '"${column.getName()}": :${column.getProperty()}')
        .join(', ');
    return 'firestore.collection("${metadata.getTableName()}").add({ $columns })';
  }

  @override
  String buildUpdateQuery(EntityMetadata<dynamic> metadata) {
    final id = metadata.getIdColumn();
    final set = metadata
        .getUpdateColumns()
        .map((column) => '"${column.getName()}": :${column.getProperty()}')
        .join(', ');
    final documentId = id == null ? ':id' : ':${id.getProperty()}';
    return 'firestore.collection("${metadata.getTableName()}").doc($documentId).update({ $set })';
  }

  @override
  String buildDeleteQuery(EntityMetadata<dynamic> metadata) {
    final id = metadata.getIdColumn();
    final documentId = id == null ? ':id' : ':${id.getProperty()}';
    return 'firestore.collection("${metadata.getTableName()}").doc($documentId).delete()';
  }

  @override
  String buildCreateTableQuery(EntityMetadata<dynamic> metadata) {
    throw UnsupportedOperationException(
      'Firestore creates collections implicitly on first write; there is no create-table statement for "${metadata.getTableName()}"',
    );
  }

  @override
  String buildCreateIndexQuery(EntityMetadata<dynamic> metadata, EntityIndex index) {
    throw UnsupportedOperationException(
      'Firestore indexes are managed through the Firebase console or the Admin SDK, not through the document transport; '
      'cannot create index "${index.getName()}" on "${metadata.getTableName()}"',
    );
  }

  @override
  String buildDropTableQuery(EntityMetadata<dynamic> metadata) {
    throw UnsupportedOperationException(
      'Firestore has no drop-collection statement through the document transport; delete the documents of "${metadata.getTableName()}" instead',
    );
  }

  /// {@template jetleaf_firestore_dialect_render_criterion}
  /// Recursively renders a [Criterion] tree into one Firestore filter document.
  ///
  /// ### Parameters
  /// - [criterion]: the node to render, or `null` for an unconditional query.
  /// - [values]: the cursor over the criteria's positional values.
  /// - [metadata]: the root entity metadata used to resolve property paths.
  ///
  /// ### Returns
  /// - `{}` for a `null` node or a composite with no renderable child;
  /// - the single child's map when a composite has exactly one non-empty
  ///   child;
  /// - a merged map for an `AND` composite;
  /// - `{ '$or': [child, ...] }` for an `OR` composite.
  ///
  /// ### Throws
  /// [QueryDerivationException] when a property path cannot be resolved or an
  /// operator has no Firestore equivalent; [IllegalStateException] when the
  /// value list runs out.
  /// {@endtemplate}
  Map<String, Object?> _renderCriterion(
    Criterion? criterion,
    _ValueCursor values,
    EntityMetadata<dynamic> metadata,
  ) {
    switch (criterion) {
      case null:
        return {};
      case PartCriterion():
        return _renderPart(criterion.getPart(), values, metadata);
      case CompositeCriterion():
        final rendered = criterion
            .getChildren()
            .map((child) => _renderCriterion(child, values, metadata))
            .where((filter) => filter.isNotEmpty)
            .toList();
        if (rendered.isEmpty) return {};
        if (rendered.length == 1) return rendered.first;
        if (criterion.isOr()) return {'\$or': rendered};
        return _mergeAnd(rendered);
    }
  }

  /// {@template jetleaf_firestore_dialect_render_part}
  /// Renders one leaf [Part] into a Firestore field condition.
  ///
  /// It resolves the property path with [_fieldKey], consumes the operator's
  /// values from the cursor and maps the operator to the filter shape listed on
  /// [FirestoreDialect]. Operators without a Firestore equivalent throw
  /// [QueryDerivationException].
  ///
  /// ### Parameters
  /// - [part]: the leaf predicate.
  /// - [values]: the value cursor.
  /// - [metadata]: the root entity metadata.
  ///
  /// ### Returns
  /// A map `{ field: condition }`.
  ///
  /// ### Throws
  /// [QueryDerivationException] for an unsupported operator or a
  /// case-insensitive comparison; [IllegalStateException] when values run out.
  /// {@endtemplate}
  Map<String, Object?> _renderPart(Part part, _ValueCursor values, EntityMetadata<dynamic> metadata) {
    final field = _fieldKey(part.getProperty(), metadata);
    final operator = part.getOperator();
    final ignoreCase = part.isIgnoreCase();

    if (ignoreCase) {
      throw QueryDerivationException(
        'Firestore has no case-insensitive comparison for "$field"; normalize the stored value or filter in Dart',
      );
    }

    switch (operator) {
      case PartOperator.equals:
        return {field: values.take()};
      case PartOperator.notEquals:
        return {
          field: {'\$ne': values.take()},
        };
      case PartOperator.greaterThan:
      case PartOperator.after:
        return {
          field: {'\$gt': values.take()},
        };
      case PartOperator.greaterThanEqual:
        return {
          field: {'\$gte': values.take()},
        };
      case PartOperator.lessThan:
      case PartOperator.before:
        return {
          field: {'\$lt': values.take()},
        };
      case PartOperator.lessThanEqual:
        return {
          field: {'\$lte': values.take()},
        };
      case PartOperator.between:
        final lower = values.take();
        final upper = values.take();
        return {
          field: {'\$gte': lower, '\$lte': upper},
        };
      case PartOperator.in_:
        return {
          field: {'\$in': _asList(values.take())},
        };
      case PartOperator.notIn:
        return {
          field: {'\$nin': _asList(values.take())},
        };
      case PartOperator.isTrue:
        return {field: true};
      case PartOperator.isFalse:
        return {field: false};
      case PartOperator.isNull:
        return {field: null};
      case PartOperator.isNotNull:
        return {
          field: {'\$ne': null},
        };
      default:
        throw QueryDerivationException(
          'Firestore cannot render operator "${operator.name}" for "$field"; '
          'it has no server-side LIKE, regular-expression, emptiness, existence or geo predicate. '
          'Filter in Dart or store a normalized field instead',
        );
    }
  }

  /// {@template jetleaf_firestore_dialect_as_list}
  /// Materializes an `in`/`notIn` argument into a fixed-length list.
  ///
  /// The binder may hand over any iterable; a non-iterable value is wrapped as
  /// a one-element list, matching how document dialects treat a scalar passed
  /// to `In`.
  ///
  /// ### Parameters
  /// - [value]: the operator argument.
  ///
  /// ### Returns
  /// A growable-free `List<Object?>` suitable for `$in`/`$nin`.
  /// {@endtemplate}
  List<Object?> _asList(Object? value) {
    if (value is Iterable) return value.toList(growable: false);
    return [value];
  }

  /// {@template jetleaf_firestore_dialect_merge_and}
  /// Merges several `AND` filter maps into one flat map.
  ///
  /// Sibling field conditions already combine as an implicit `AND` in
  /// Firestore, so a flat map is clearer than `{'$and': [...]}`. When two
  /// filters constrain the same field, operator maps are merged; otherwise the
  /// later value wins, which is the best a flat document can represent.
  ///
  /// ### Parameters
  /// - [filters]: the maps to merge, in render order.
  ///
  /// ### Returns
  /// A new map that does not alias the inputs.
  /// {@endtemplate}
  Map<String, Object?> _mergeAnd(List<Map<String, Object?>> filters) {
    final merged = <String, Object?>{};
    for (final filter in filters) {
      for (final entry in filter.entries) {
        final existing = merged[entry.key];
        if (existing == null) {
          merged[entry.key] = _copyValue(entry.value);
          continue;
        }
        merged[entry.key] = _mergeValues(existing, entry.value);
      }
    }
    return merged;
  }

  /// {@template jetleaf_firestore_dialect_merge_values}
  /// Combines two conditions already stored under the same filter field.
  ///
  /// Two operator maps are unioned recursively, so `{ $gte: 1 }` and
  /// `{ $lte: 5 }` become `{ $gte: 1, $lte: 5 }` - the range form Firestore
  /// accepts. Any other combination keeps the right value, copied.
  ///
  /// ### Parameters
  /// - [left]: the value already in the merged document.
  /// - [right]: the value from the filter being merged.
  ///
  /// ### Returns
  /// A merged map, or a copy of [right].
  /// {@endtemplate}
  Object? _mergeValues(Object? left, Object? right) {
    if (left is Map<String, Object?> && right is Map<String, Object?>) {
      final out = Map<String, Object?>.from(left);
      for (final entry in right.entries) {
        out[entry.key] = out.containsKey(entry.key)
            ? _mergeValues(out[entry.key], entry.value)
            : _copyValue(entry.value);
      }
      return out;
    }
    return _copyValue(right);
  }

  /// {@template jetleaf_firestore_dialect_copy_value}
  /// Returns a shallow copy of a filter value.
  ///
  /// Maps and lists are copied so later merging cannot mutate caller-owned
  /// values; anything else is returned as is.
  ///
  /// ### Parameters
  /// - [value]: the value to copy.
  ///
  /// ### Returns
  /// A new map or list for those types, otherwise [value].
  /// {@endtemplate}
  Object? _copyValue(Object? value) {
    if (value is Map<String, Object?>) return Map<String, Object?>.from(value);
    if (value is List) return List<Object?>.from(value);
    return value;
  }

  /// {@template jetleaf_firestore_dialect_field_key}
  /// Resolves a dotted Dart property path to a dotted document field path.
  ///
  /// Relationship segments contribute their join column and continue on the
  /// target entity's metadata. A document-reference segment contributes its
  /// stored column and may only be followed by the target identifier. The
  /// final segment must resolve to a column.
  ///
  /// ### Parameters
  /// - [propertyPath]: the path from [Part.getProperty].
  /// - [metadata]: the metadata of the starting entity.
  ///
  /// ### Returns
  /// The document field path, segments joined with `.` - the form Firestore
  /// uses for nested map fields.
  ///
  /// ### Throws
  /// [QueryDerivationException] when a segment cannot be resolved.
  /// {@endtemplate}
  String _fieldKey(String propertyPath, EntityMetadata<dynamic> metadata) {
    final segments = propertyPath.split('.');
    var current = metadata;
    final keys = <String>[];

    for (var i = 0; i < segments.length; i++) {
      final segment = segments[i];
      final isLast = i == segments.length - 1;

      final relationship = current.getRelationshipByProperty(segment);
      if (relationship != null) {
        keys.add(relationship.getJoinColumn() ?? _defaultJoinColumn(relationship, segment));
        current = getMetadataRegistry().getForType(relationship.getTargetEntity());
        continue;
      }

      final referenceTarget = current.getDocumentReferenceTarget(segment);
      if (referenceTarget != null) {
        final column = current.getColumnByProperty(segment);
        if (column == null) {
          throw QueryDerivationException(
            'Document reference "$segment" has no stored column on ${current.getSimpleName()} for path "$propertyPath"',
          );
        }
        keys.add(column.getName());
        if (isLast) return keys.join('.');

        // Only the target identifier is stored, so the sole navigable
        // continuation is the identifier itself (`owner.id`).
        final remaining = segments.sublist(i + 1).join('.');
        var targetId = 'id';
        try {
          targetId = getMetadataRegistry().getForType(referenceTarget).getIdColumn()?.getProperty() ?? 'id';
        } on Object {
          // Unregistered target: accept the conventional `id` spelling.
        }
        if (remaining == targetId || remaining == 'id') return keys.join('.');
        throw QueryDerivationException(
          'Cannot navigate into document reference "$segment" of path "$propertyPath": '
          'only the target identifier is stored (use "$segment.$targetId")',
        );
      }

      final column = current.getColumnByProperty(segment);
      if (column == null) {
        throw QueryDerivationException(
          'No column "$segment" on ${current.getSimpleName()} for path "$propertyPath"',
        );
      }
      keys.add(column.getName());
    }

    return keys.join('.');
  }

  /// {@template jetleaf_firestore_dialect_default_join_column}
  /// Synthesizes the join column of a relationship that declares none.
  ///
  /// The name is `<snake_case(property)>_<target id column>`, for example
  /// `profile_id`, mirroring the naming the mapping layer uses so an implicit
  /// join and an explicit one agree.
  ///
  /// ### Parameters
  /// - [relationship]: the association being navigated.
  /// - [property]: the Dart property name on the owner.
  ///
  /// ### Returns
  /// The synthesized column name.
  /// {@endtemplate}
  String _defaultJoinColumn(RelationshipMetadata relationship, String property) {
    final target = getMetadataRegistry().getForType(relationship.getTargetEntity());
    final targetId = (target.getIdColumn()?.getName() ?? 'id').replaceFirst(RegExp(r'^_+'), '');
    return '${SnakeCaseNamingStrategy.toSnakeCase(property)}_$targetId';
  }

  /// {@template jetleaf_firestore_dialect_format_document}
  /// Formats a filter or sort document as a readable diagnostic string.
  ///
  /// Maps and lists are walked recursively, strings are quoted and dates are
  /// rendered as ISO-8601. The output resembles the Firestore console's filter
  /// notation but is not valid JSON and is never parsed back.
  ///
  /// ### Parameters
  /// - [document]: the value to render.
  ///
  /// ### Returns
  /// A single-line rendering; `null` for a `null` value.
  /// {@endtemplate}
  String _formatDocument(Object? document) {
    switch (document) {
      case null:
        return 'null';
      case Map<String, Object?> map:
        return '{ ${map.entries.map((entry) => '"${entry.key}": ${_formatDocument(entry.value)}').join(', ')} }';
      case List<Object?> list:
        return '[ ${list.map(_formatDocument).join(', ')} ]';
      case DateTime date:
        return 'timestamp("${date.toUtc().toIso8601String()}")';
      case String text:
        return '"$text"';
      default:
        return '$document';
    }
  }
}

/// {@template jetleaf_firestore_dialect_value_cursor}
/// A cursor over the positional values of a [QueryCriteria] while a filter is
/// rendered.
///
/// Rendering consumes values depth-first in [Part] order; different operators
/// consume a different number of them (`between` two, literal and null tests
/// none, the rest one). The cursor keeps that position in one place instead of
/// threading an index through every render method. It is single-use and not
/// thread-safe.
/// {@endtemplate}
final class _ValueCursor {
  /// {@template jetleaf_firestore_dialect_value_cursor_source}
  /// The ordered values supplied by [QueryCriteria.getValues].
  ///
  /// Kept by reference because the criteria already exposes an unmodifiable
  /// view.
  /// {@endtemplate}
  final List<Object?> source;

  /// {@template jetleaf_firestore_dialect_value_cursor_index}
  /// The index of the next value to hand out, advanced by [take].
  /// {@endtemplate}
  int _index = 0;

  /// {@template jetleaf_firestore_dialect_value_cursor_constructor}
  /// Creates a cursor over [source].
  ///
  /// ### Parameters
  /// - [source]: the ordered values; stored by reference.
  /// {@endtemplate}
  _ValueCursor(this.source);

  /// {@template jetleaf_firestore_dialect_value_cursor_take}
  /// Returns the next value and advances the cursor.
  ///
  /// ### Returns
  /// The value at the current index; it may itself be `null`, which is
  /// distinct from "no value left".
  ///
  /// ### Throws
  /// [IllegalStateException] when the cursor is past the last value, which
  /// means the predicate and its value list disagree.
  /// {@endtemplate}
  Object? take() {
    if (_index >= source.length) {
      throw IllegalStateException('Filter consumes more values than supplied');
    }
    return source[_index++];
  }
}
