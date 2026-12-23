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

import 'package:jetleaf_data/jetleaf_data.dart';

import '../document/abstract_document_dialect.dart';
import './mongo_index_specification.dart';
import './mongo_type_mapper.dart';

/// {@template jetleaf_mongo_dialect}
/// MongoDB implementation of [DocumentDialect] translating `QueryCriteria`
/// into BSON filter, sort, and update documents.
///
/// It extends [AbstractDocumentDialect], so it inherits the diagnostic
/// document renderer and the default `db.<collection>.drop()` statement, and
/// implements the document builders the query pipeline needs:
/// - [buildFilterDocument] turns a criterion tree into a BSON filter;
/// - [buildSortDocument] turns a [Sort] into a `{ field: 1 | -1 }` spec;
/// - [buildInsertDocument] and [buildUpdateDocument] shape write payloads;
/// - [buildIdFilter] selects one document by id and optional version;
/// - [renderQuery] packs the filter and a shell-like statement into a
///   [RenderedQuery].
///
/// Property paths are resolved to dotted document keys against
/// [EntityMetadata]: a relationship segment contributes its join column and
/// the walk continues on the target entity's metadata.
///
/// ### Contract and invariants
/// - The dialect is immutable and `const`-constructible; every builder returns
///   a new, mutable map.
/// - The executable output is the document map. The statement string in
///   [RenderedQuery.getSql] is diagnostic only: it is meant for logs and
///   error messages, not for execution.
/// - Filter values are consumed from [QueryCriteria.getValues] in depth-first
///   [Part] order, so the value list must line up with the criterion tree.
///
/// ### Notes
/// [renderQuery] renders an update as `{ $set: {...} }` with a literal
/// placeholder; call [buildUpdateDocument] to get the real update document.
///
/// ### Usage Example
/// ```dart
/// const dialect = MongoDialect();
/// final rendered = dialect.renderQuery(criteria);
/// final filter = rendered.getDocument();
/// ```
///
/// ### See Also
/// - [AbstractDocumentDialect]
/// - [DocumentDialect]
/// - [MongoTypeMapper]
/// - [QueryCriteria]
/// - [RenderedQuery]
/// {@endtemplate}
final class MongoDialect extends AbstractDocumentDialect {
  /// {@template mongo_dialect_class}
  /// Reflective [Class] handle for [MongoDialect].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it identifies the
  /// type in the materialized runtime registry so `Class<MongoDialect>()`
  /// comparisons and lookups work without mirrors. The handle is registered
  /// under [PackageNames.DATA].
  ///
  /// It is `static final`, built once per isolate and shared.
  ///
  /// ### Example
  /// ```dart
  /// final handle = MongoDialect.CLASS;
  /// ```
  /// {@endtemplate}
  static final Class<MongoDialect> CLASS = Class<MongoDialect>(null, PackageNames.DATA);

  /// {@template mongo_dialect_constructor}
  /// Creates a MongoDB dialect.
  ///
  /// ### Parameters
  /// - [metadataRegistry]: the registry used to resolve related entities
  ///   while translating property paths, or `null` to use the shared runtime
  ///   registry (`DefaultEntityMetadataRegistry.instance`). It is forwarded
  ///   to [AbstractDocumentDialect].
  ///
  /// ### Notes
  /// The constructor is `const` and the dialect keeps no per-instance mutable
  /// state, so one value can be shared and passed around freely. Equality is
  /// inherited from the base dialect and compares the engine name and the
  /// relational flag only, so the registry does not distinguish two instances.
  ///
  /// ### Example
  /// ```dart
  /// const dialect = MongoDialect();
  /// ```
  /// {@endtemplate}
  const MongoDialect([super.metadataRegistry]);

  @override
  String getName() => 'mongodb';

  @override
  MongoTypeMapper getTypeMapper() => MongoTypeMapper();

  @override
  String escapeIdentifier(String identifier) => identifier.replaceAll('"', '\\"');

  @override
  Map<String, Object?> buildFilterDocument(QueryCriteria criteria) {
    final filter = _renderCriterionInner(
      criteria.getPredicate(),
      _FilterContext(criteria.getValues()),
      criteria.getMetadata(),
    );

    final metadata = criteria.getMetadata();
    final column = metadata.getDiscriminatorColumn();
    final value = metadata.getDiscriminatorValue();
    if (metadata.getRootEntityType() != null && column != null && value != null) {
      return _mergeAnd([filter, {column: value}]);
    }

    return filter;
  }

  /// {@template mongo_dialect_render_criterion_inner}
  /// Recursively translates a [Criterion] tree into one BSON filter document.
  ///
  /// ### Parameters
  /// - [criterion]: the node to render, or `null` for an unconditional query.
  /// - [ctx]: the cursor over the criteria's positional values; leaf parts
  ///   consume from it in visit order.
  /// - [metadata]: the root entity metadata used to resolve property paths to
  ///   document keys.
  ///
  /// ### Returns
  /// - `{}` for a `null` node or a composite with no renderable child;
  /// - the rendered map of a [PartCriterion];
  /// - the single child's map when a composite has exactly one non-empty child;
  /// - a merged map for an `AND` composite ([_mergeAnd]);
  /// - `{ '$or': [child, ...] }` for an `OR` composite.
  ///
  /// ### Behavior
  /// Children are rendered in order and empty filters are dropped, so an
  /// empty branch never contributes an always-true clause to the result.
  ///
  /// ### Throws
  /// [QueryDerivationException] when a property path cannot be resolved (see
  /// [_columnKey]); `IllegalStateException` when the value list runs out
  /// before the tree is fully rendered (see [_FilterContext.take]).
  ///
  /// ### See Also
  /// - [_renderPart]
  /// - [_mergeAnd]
  /// - [_FilterContext]
  /// {@endtemplate}
  Map<String, Object?> _renderCriterionInner(Criterion? criterion, _FilterContext ctx, EntityMetadata<dynamic> metadata) {
    switch (criterion) {
      case null:
        return {};
      case PartCriterion():
        return _renderPart(criterion.getPart(), ctx, metadata);
      case CompositeCriterion():
        final rendered = criterion
          .getChildren()
          .map((child) => _renderCriterionInner(child, ctx, metadata))
          .where((filter) => filter.isNotEmpty)
          .toList();
        if (rendered.isEmpty) return {};
        if (rendered.length == 1) return rendered.first;
        if (!criterion.isOr()) {
          return _mergeAnd(rendered);
        }
        return {'\$or': rendered};
    }
  }

  /// {@template mongo_dialect_merge_and}
  /// Merges several `AND` filter maps into a single map.
  ///
  /// MongoDB has no need for `$and` in the common case: independent field
  /// conditions already combine with an implicit `AND` when they are sibling
  /// keys, so merging keeps the document flat and readable. When the same key
  /// appears in more than one filter, the values are combined with
  /// [_mergeValues] (nested operator maps are unioned, otherwise the later
  /// value wins).
  ///
  /// ### Parameters
  /// - [filters]: the maps to merge, in render order.
  ///
  /// ### Returns
  /// A new map. Stored values are copied or merged, so the result does not
  /// alias the input maps.
  ///
  /// ### Notes
  /// Two different operators on the same field, such as `$gt` and `$lt`, end
  /// up under one field key: `{ field: { $gt: 1, $lt: 5 } }`. Two scalar
  /// conditions on the same field cannot both be represented, and the later
  /// one wins.
  ///
  /// ### See Also
  /// - [_renderCriterionInner]
  /// - [_mergeValues]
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

  /// {@template mongo_dialect_merge_values}
  /// Combines two values already stored under the same filter key.
  ///
  /// When both are `Map<String, Object?>` (typically operator maps such as
  /// `{ $gte: 1 }`), the left map is copied and every right entry is merged in
  /// recursively, so `{ $gt: 1 }` and `{ $lt: 5 }` become
  /// `{ $gt: 1, $lt: 5 }`. Any other combination keeps the right value,
  /// shallow-copied with [_copyValue].
  ///
  /// ### Parameters
  /// - [left]: the value already in the merged document.
  /// - [right]: the value from the filter being merged.
  ///
  /// ### Returns
  /// A merged map, or a copy of [right] when they are not both maps.
  ///
  /// ### See Also
  /// - [_mergeAnd]
  /// - [_copyValue]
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

  /// {@template mongo_dialect_copy_value}
  /// Returns a shallow, one-level copy of a filter value.
  ///
  /// Maps and lists are copied so later merging cannot mutate the maps handed
  /// in by callers; any other value is returned as is. Nested collections are
  /// not deep-copied.
  ///
  /// ### Parameters
  /// - [value]: the value to copy.
  ///
  /// ### Returns
  /// A new `Map<String, Object?>` or `List<Object?>` for those two types,
  /// otherwise [value] itself.
  ///
  /// ### See Also
  /// - [_mergeAnd]
  /// - [_mergeValues]
  /// {@endtemplate}
  Object? _copyValue(Object? value) {
    if (value is Map<String, Object?>) {
      return Map<String, Object?>.from(value);
    }
    if (value is List) {
      return List<Object?>.from(value);
    }
    return value;
  }

  /// {@template mongo_dialect_render_part}
  /// Renders one leaf [Part] into a BSON field condition.
  ///
  /// It resolves the part's property path to a document key with
  /// [_columnKey], reads the [PartOperator] and the ignore-case flag, then
  /// consumes the operator's parameters from the cursor and maps them to
  /// MongoDB syntax.
  ///
  /// ### Parameters
  /// - [part]: the leaf predicate.
  /// - [ctx]: the value cursor; `between` consumes two values, literal and
  ///   null tests consume none, every other operator one.
  /// - [metadata]: the root entity metadata.
  ///
  /// ### Returns
  /// A single-entry map `{ <field>: <condition> }`.
  ///
  /// ### Behavior
  /// | Operator | Condition |
  /// | --- | --- |
  /// | `equals` | the value; `null` stays `null`; with `ignoreCase` and a `String`, an anchored case-insensitive `$regex` |
  /// | `notEquals` | `$ne`; `null` becomes `$ne: null`; with `ignoreCase` and a `String`, `$not` around the anchored regex |
  /// | `like` | `$regex`, anchored on both sides |
  /// | `notLike` | `$not` around that regex |
  /// | `startingWith` | `$regex`, anchored at the start |
  /// | `endingWith` | `$regex`, anchored at the end |
  /// | `containing` | unanchored `$regex`, expanding the binder's `%` wrappers to `.*` |
  /// | `notContaining` | `$not` around that regex |
  /// | `greaterThan`, `after` | `$gt` |
  /// | `greaterThanEqual` | `$gte` |
  /// | `lessThan`, `before` | `$lt` |
  /// | `lessThanEqual` | `$lte` |
  /// | `between` | `$gte` lower bound, `$lte` upper bound |
  /// | `in_` | `$in` with the value as a list; a non-iterable is wrapped |
  /// | `notIn` | `$nin`, same list handling |
  /// | `isTrue` / `isFalse` | the boolean literal, no value consumed |
  /// | `isNull` | `null` |
  /// | `isNotNull` | `$ne: null` |
  ///
  /// `$options: 'i'` is added to a regex when the part ignores case.
  ///
  /// ### Notes
  /// - The switch is exhaustive over [PartOperator] with no `default`, so a
  ///   new operator is reported by the analyzer until it is handled here.
  /// - `ignoreCase` only changes string equality/inequality and the pattern
  ///   operators. For a non-`String` equality value the flag is silently
  ///   ignored.
  /// - A `null` value for `equals` renders `{ field: null }`. That is
  ///   MongoDB's equality-to-null form, which also matches documents where the
  ///   field is missing; for an explicit non-null test use `isNotNull`.
  /// - `in_` and `notIn` accept any value: an `Iterable` is materialized into a
  ///   fixed-length list, anything else becomes a one-element list.
  ///
  /// ### Throws
  /// `IllegalStateException` from the cursor when the value list is
  /// exhausted.
  ///
  /// ### See Also
  /// - [PartOperator]
  /// - [_pattern]
  /// - [_FilterContext]
  /// {@endtemplate}
  Map<String, Object?> _renderPart(Part part, _FilterContext ctx, EntityMetadata<dynamic> metadata) {
    final field = _columnKey(part.getProperty(), metadata);
    final operator = part.getOperator();
    final ignoreCase = part.isIgnoreCase();

    switch (operator) {
      case PartOperator.equals:
        final value = ctx.take();
        if (value == null) return {field: null};
        if (ignoreCase && value is String) {
          return {
            field: {
              '\$regex': '^${RegExp.escape(value)}\$',
              '\$options': 'i'
            },
          };
        }
        return {field: value};
      case PartOperator.notEquals:
        final value = ctx.take();
        if (value == null) {
          return {
            field: {'\$ne': null},
          };
        }
        if (ignoreCase && value is String) {
          return {
            field: {
              '\$not': {
                '\$regex': '^${RegExp.escape(value)}\$',
                '\$options': 'i',
              },
            },
          };
        }
        return {
          field: {'\$ne': value},
        };
      case PartOperator.like:
        return {
          field: {
            '\$regex': _pattern(ctx.take(), anchorPrefix: true, anchorSuffix: true),
            if (ignoreCase) '\$options': 'i',
          },
        };
      case PartOperator.notLike:
        return {
          field: {
            '\$not': {
              '\$regex': _pattern(ctx.take(), anchorPrefix: true, anchorSuffix: true),
              if (ignoreCase) '\$options': 'i',
            },
          },
        };
      case PartOperator.startingWith:
        return {
          field: {
            '\$regex': _pattern(ctx.take(), anchorPrefix: true, anchorSuffix: false),
            if (ignoreCase) '\$options': 'i',
          },
        };
      case PartOperator.endingWith:
        return {
          field: {
            '\$regex': _pattern(ctx.take(), anchorPrefix: false, anchorSuffix: true),
            if (ignoreCase) '\$options': 'i',
          },
        };
      case PartOperator.containing:
        return {
          field: {
            '\$regex': _pattern(
              ctx.take(),
              anchorPrefix: false,
              anchorSuffix: false,
            ),
            if (ignoreCase) '\$options': 'i',
          },
        };
      case PartOperator.notContaining:
        return {
          field: {
            '\$not': {
              '\$regex': _pattern(
                ctx.take(),
                anchorPrefix: false,
                anchorSuffix: false,
              ),
              if (ignoreCase) '\$options': 'i',
            },
          },
        };
      case PartOperator.greaterThan:
        return {
          field: {'\$gt': ctx.take()},
        };
      case PartOperator.greaterThanEqual:
        return {
          field: {'\$gte': ctx.take()},
        };
      case PartOperator.lessThan:
        return {
          field: {'\$lt': ctx.take()},
        };
      case PartOperator.lessThanEqual:
        return {
          field: {'\$lte': ctx.take()},
        };
      case PartOperator.before:
        return {
          field: {'\$lt': ctx.take()},
        };
      case PartOperator.after:
        return {
          field: {'\$gt': ctx.take()},
        };
      case PartOperator.between:
        final lower = ctx.take();
        final upper = ctx.take();
        return {
          field: {'\$gte': lower, '\$lte': upper},
        };
      case PartOperator.in_:
        final value = ctx.take();
        final items = value is Iterable ? value.toList(growable: false) : [value];
        return {
          field: {'\$in': items},
        };
      case PartOperator.notIn:
        final value = ctx.take();
        final items = value is Iterable ? value.toList(growable: false) : [value];
        return {
          field: {'\$nin': items},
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
      case PartOperator.near:
        final value = ctx.take();
        if (value is! GeoCircle) {
          throw QueryDerivationException('Near requires a geo argument of type GeoCircle, got ${value.runtimeType}');
        }
        return {
          field: {
            '\$near': {
              '\$geometry': value.center.toGeoJson(),
              '\$maxDistance': value.radiusMeters,
            },
          },
        };
      case PartOperator.within:
        final value = ctx.take();
        final geometry = value is GeoBox
            ? value.toGeoJson()
            : value is Geometry
                ? value.toGeoJson()
                : null;
        if (geometry == null) {
          throw QueryDerivationException(
            'Within requires a Geometry or GeoBox argument, got ${value.runtimeType}',
          );
        }
        return {
          field: {
            '\$geoWithin': {'\$geometry': geometry},
          },
        };
      default:
        throw QueryDerivationException(
          'MongoDialect cannot render operator ${operator.name}; '
          'use an explicit filter or a custom DocumentDialect',
        );
    }
  }

  /// {@template mongo_dialect_pattern}
  /// Builds a MongoDB regular-expression source from a raw pattern value.
  ///
  /// ### Parameters
  /// - [raw]: the value to turn into a pattern; it is stringified with
  ///   `toString()`, and `null` becomes the empty string.
  /// - [anchorPrefix]: whether to prepend `^`.
  /// - [anchorSuffix]: whether to append `$`.
  ///
  /// ### Returns
  /// The pattern text with `^` and/or `$` applied only as requested.
  ///
  /// ### Notes
  /// - Regex metacharacters are escaped with [_escapeRegex] before wildcard
  ///   expansion, so a `%` produced by the parameter binder (for
  ///   `StartingWith`, `EndingWith` and `Containing`) becomes `.*` and `_`
  ///   becomes `.`, matching SQL `LIKE` semantics.
  /// - The result is a regex source, not a compiled [RegExp] and not a
  ///   complete `$regex` document; [_renderPart] wraps it and adds `$options`
  ///   when needed.
  ///
  /// ### See Also
  /// - [_escapeRegex]
  /// - [_renderPart]
  /// {@endtemplate}
  String _pattern(
    Object? raw, {
    required bool anchorPrefix,
    required bool anchorSuffix,
  }) {
    final source = raw?.toString() ?? '';
    final pattern = _escapeRegex(source).replaceAll('%', '.*').replaceAll('_', '.');

    final prefix = anchorPrefix ? '^' : '';
    final suffix = anchorSuffix ? '\$' : '';
    return '$prefix$pattern$suffix';
  }

  /// {@template mongo_dialect_escape_regex}
  /// Escapes the regular-expression metacharacters in [value].
  ///
  /// The set is `\ . ^ $ * + ? ( ) [ ] { } |`: each occurrence is prefixed with
  /// a backslash so the text matches literally inside a MongoDB regex. Other
  /// characters, including `%` and `_`, are left untouched because [_pattern]
  /// uses them as wildcards afterwards.
  ///
  /// ### Parameters
  /// - [value]: the raw text.
  ///
  /// ### Returns
  /// The escaped text, built in a single pass.
  ///
  /// ### See Also
  /// - [_pattern]
  /// {@endtemplate}
  String _escapeRegex(String value) {
    final buffer = StringBuffer();
    for (var i = 0; i < value.length; i++) {
      final char = value[i];
      if ('\\.^\$*+?()[]{}|'.contains(char)) {
        buffer.write('\\$char');
        continue;
      }
      buffer.write(char);
    }
    return buffer.toString();
  }

  /// {@template mongo_dialect_column_key}
  /// Resolves a dotted Dart property path to a dotted document key.
  ///
  /// Each segment is looked up on the metadata of its level. A non-final
  /// segment must be a relationship: its join column (explicit, or synthesized
  /// by [_defaultJoinColumn]) is resolved recursively and the walk continues
  /// on the target entity's metadata. The final segment must be a column, and
  /// contributes its physical name (`ColumnMetadata.getName`).
  ///
  /// ### Parameters
  /// - [propertyPath]: the path from [Part.getProperty], such as
  ///   `profile.bio` or `address.city.name`.
  /// - [metadata]: the metadata of the starting entity.
  ///
  /// ### Returns
  /// The document key path, segments joined with `.` - the form MongoDB uses
  /// to address nested fields.
  ///
  /// ### Throws
  /// [QueryDerivationException] when:
  /// - a non-final segment is not a relationship
  ///   (`Segment "x" of path "y" is not a relationship`);
  /// - the final segment is not a column
  ///   (`No column "x" on <Entity> for path "y"`).
  ///
  /// ### Notes
  /// A relationship segment contributes its declared join column or the
  /// synthesized default, then navigation continues against the target
  /// entity's metadata obtained from [DefaultEntityMetadataRegistry].
  ///
  /// ### See Also
  /// - [_defaultJoinColumn]
  /// - [EntityMetadata]
  /// - [RelationshipMetadata]
  /// {@endtemplate}
  String _columnKey(String propertyPath, EntityMetadata<dynamic> metadata) {
    final segments = propertyPath.split('.');
    var current = metadata;
    final keys = <String>[];

    for (var i = 0; i < segments.length; i++) {
      final segment = segments[i];
      final isLast = i == segments.length - 1;

      if (!isLast) {
        final relationship = current.getRelationshipByProperty(segment);
        if (relationship != null) {
          keys.add(relationship.getJoinColumn() ?? _defaultJoinColumn(relationship, segment));
          current = DefaultEntityMetadataRegistry.instance.getForType(relationship.getTargetEntity());
          continue;
        }

        final referenceTarget = current.getDocumentReferenceTarget(segment);
        if (referenceTarget != null) {
          final column = current.getColumnByProperty(segment);
          if (column == null) {
            throw QueryDerivationException('Document reference "$segment" has no stored column on ${current.getSimpleName()} for path "$propertyPath"');
          }
          keys.add(column.getName());

          // Only the target identifier is stored, so the sole navigable
          // continuation is the identifier itself (`owner.id`).
          final remaining = segments.sublist(i + 1).join('.');
          String targetId = 'id';
          try {
            targetId = DefaultEntityMetadataRegistry.instance
                    .getForType(referenceTarget)
                    .getIdColumn()
                    ?.getProperty() ??
                'id';
          } on Object {
            // Unregistered target: accept the conventional `id` spelling.
          }
          if (remaining == targetId || remaining == 'id') {
            return keys.join('.');
          }
          throw QueryDerivationException(
            'Cannot navigate into document reference "$segment" of path "$propertyPath": '
            'only the target identifier is stored (use "$segment.$targetId")',
          );
        }

        throw QueryDerivationException('Segment "$segment" of path "$propertyPath" is not a relationship — cannot navigate deeper');
      }

      final column = current.getColumnByProperty(segment);
      if (column == null) {
        throw QueryDerivationException('No column "$segment" on ${current.getSimpleName()} for path "$propertyPath"');
      }

      keys.add(column.getName());
    }

    return keys.join('.');
  }

  /// {@template mongo_dialect_default_join_column}
  /// Synthesizes the join column name for a relationship that declares none.
  ///
  /// The name is `<snake_case(property)>_<target id column name>`, for example
  /// `profile_id` for a `profile` relationship whose target id column is
  /// `id`. It mirrors the conventional foreign-key naming used by the mapping
  /// layer, so an implicit join and an explicit one resolve to the same key.
  ///
  /// ### Parameters
  /// - [relationship]: the association being navigated.
  /// - [property]: the Dart property name of the association on the owner.
  ///
  /// ### Returns
  /// The synthesized column name. The id part is `'id'` when the target
  /// metadata declares no id column.
  ///
  /// ### Notes
  /// This is only a fallback: an explicit join column name, available from
  /// [RelationshipMetadata.getJoinColumn], always wins.
  ///
  /// ### See Also
  /// - [_columnKey]
  /// - [SnakeCaseNamingStrategy]
  /// {@endtemplate}
  String _defaultJoinColumn(RelationshipMetadata relationship, String property) {
    final targetMeta = DefaultEntityMetadataRegistry.instance.getForType(relationship.getTargetEntity());
    final targetId = (targetMeta.getIdColumn()?.getName() ?? 'id').replaceFirst(RegExp(r'^_+'), '');
    return '${SnakeCaseNamingStrategy.toSnakeCase(property)}_$targetId';
  }

  @override
  Map<String, Object?> buildSortDocument(Sort sort, EntityMetadata<dynamic> metadata) {
    final spec = <String, Object?>{};
    for (final order in sort.toList()) {
      spec[_columnKey(order.property, metadata)] = order.direction.isDescending() ? -1 : 1;
    }
    return spec;
  }

  /// {@template mongo_dialect_build_find_options}
  /// Translates `@QueryHint` values into MongoDB find options.
  ///
  /// Supported hints:
  /// - `hint`: an index name, or a JSON object of key patterns, passed as the
  ///   `hint` option.
  /// - `comment`: a string attached to the operation for profiler and log
  ///   correlation.
  /// - `maxTimeMS`: a positive integer server-side time limit in milliseconds.
  ///
  /// Any other hint name throws [UnsupportedOperationException], so a typo or
  /// an engine-specific hint cannot be silently ignored.
  ///
  /// ### Parameters
  /// - [criteria]: the query carrying the hints.
  ///
  /// ### Returns
  /// [StatementOptions] whose hint map holds the three supported options and
  /// whose timeout mirrors `maxTimeMS`.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] for an unknown hint name.
  /// [IllegalArgumentException] when `maxTimeMS` is not a positive integer.
  /// {@endtemplate}
  @override
  StatementOptions buildFindOptions(QueryCriteria criteria) {
    final hints = criteria.getQueryHints();
    if (hints.isEmpty) return StatementOptions.defaults;

    const supported = {'hint', 'comment', 'maxTimeMS'};
    final unsupported = hints.keys.where((name) => !supported.contains(name)).toList();
    if (unsupported.isNotEmpty) {
      throw UnsupportedOperationException(
        '${getName()} does not support document query hint(s): '
        '${unsupported.join(', ')}. Supported hints are: ${supported.join(', ')}.',
      );
    }

    final rawMaxTime = hints['maxTimeMS'];
    final maxTime = rawMaxTime == null ? null : int.tryParse(rawMaxTime.toString());
    if (rawMaxTime != null && (maxTime == null || maxTime <= 0)) {
      throw IllegalArgumentException(
        'maxTimeMS query hint must be a positive integer, got "$rawMaxTime"',
      );
    }

    return StatementOptions(
      queryTimeout: maxTime == null ? null : Duration(milliseconds: maxTime),
      hints: Map<String, Object?>.from(hints),
    );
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

    switch (criteria.getType()) {
      case QueryType.select:
      case QueryType.exists:
        final buffer = StringBuffer('db.$collection.find(${AbstractDocumentDialect.formatDebugDocument(filter)}');
        if (sort.isNotEmpty) {
          buffer.write(').sort(${AbstractDocumentDialect.formatDebugDocument(sort)}');
        }
        if (criteria.getLimit() != null) {
          buffer.write(').limit(${criteria.getLimit()}');
        }
        buffer.write(')');
        return RenderedQuery(sql: buffer.toString(), document: filter);
      case QueryType.count:
        return RenderedQuery(
          sql: 'db.$collection.countDocuments(${AbstractDocumentDialect.formatDebugDocument(filter)})',
          document: filter,
        );
      case QueryType.delete:
        return RenderedQuery(
          sql: 'db.$collection.deleteMany(${AbstractDocumentDialect.formatDebugDocument(filter)})',
          document: filter,
        );
      case QueryType.update:
        return RenderedQuery(
          sql: 'db.$collection.updateMany(${AbstractDocumentDialect.formatDebugDocument(filter)}, { \$set: {...} })',
          document: filter,
        );
    }
  }

  @override
  String buildCreateTableQuery(EntityMetadata<dynamic> metadata) => 'db.createCollection("${metadata.getTableName()}")';

  @override
  String buildCreateIndexQuery(EntityMetadata<dynamic> metadata, EntityIndex index) {
    final raw = index.getColumnList().trim();
    final declared = index.getOptions();
    final spatial = declared['spatial'] == true;

    final keys = <String, Object?>{};
    if (raw.contains(':')) {
      keys.addAll(MongoIndexSpecification.parseCompoundDef(raw));
    } else {
      for (final entry in raw.split(',')) {
        if (entry.trim().isEmpty) continue;
        final key = _indexKey(entry.trim().split(RegExp(r'\s+')), spatial: spatial);
        keys[key.key] = key.value;
      }
    }

    // Text weights apply only to text keys; MongoDB rejects weights for fields
    // that are not part of the text index.
    final textFields = [
      for (final entry in keys.entries)
        if (entry.value == 'text') entry.key,
    ];

    final options = <String, Object?>{
      'name': index.getName(),
      if (index.isUnique()) 'unique': true,
      for (final entry in declared.entries)
        if (entry.key != 'weight' && entry.key != 'weights' && entry.key != 'spatial')
          entry.key: entry.value,
      if (declared['weights'] case final Map weights)
        'weights': <String, Object?>{
          for (final entry in weights.entries) entry.key.toString(): entry.value,
        }
      else if (declared['weight'] case final weight?)
        'weights': <String, Object?>{for (final field in textFields) field: weight},
    };

    return 'db.${metadata.getTableName()}.createIndex('
        '${AbstractDocumentDialect.formatDebugDocument(keys)}, '
        '${AbstractDocumentDialect.formatDebugDocument(options)})';
  }

  /// {@template mongo_dialect_index_key}
  /// Builds one key specification entry from a column token list.
  ///
  /// The first token is the stored field name; an optional second token is the
  /// direction or index kind. Recognised kinds are `desc`/`-1`, `asc`/`1`,
  /// `text`, `2dsphere`, `2d` and `hashed`. Without a token the entry is `1`,
  /// or `2dsphere` when the owning index declares spatial options.
  ///
  /// ### Parameters
  /// - [tokens]: the whitespace-separated tokens of one comma entry.
  /// - [spatial]: whether the index was declared with `spatial: true`.
  ///
  /// ### Returns
  /// A map with the single field entry.
  /// {@endtemplate}
  MapEntry<String, Object?> _indexKey(List<String> tokens, {required bool spatial}) {
    final field = tokens.first;
    final kind = tokens.length > 1 ? tokens[1].toLowerCase() : null;
    final value = switch (kind) {
      'desc' || '-1' => -1,
      'asc' || '1' => 1,
      'text' => 'text',
      '2dsphere' => '2dsphere',
      '2d' => '2d',
      'hashed' => 'hashed',
      _ => spatial ? '2dsphere' : 1,
    };
    return MapEntry(field, value);
  }

  @override
  String buildInsertQuery(EntityMetadata<dynamic> metadata) {
    final columns = metadata
      .getInsertColumns()
      .map((ColumnMetadata column) => '"${column.getName()}": :${column.getProperty()}')
      .join(', ');
    return 'db.${metadata.getTableName()}.insertOne({ $columns })';
  }

  @override
  String buildUpdateQuery(EntityMetadata<dynamic> metadata) {
    final id = metadata.getIdColumn();
    final version = metadata.getVersionColumn();
    final set = metadata
      .getUpdateColumns()
      .map((column) => '"${column.getName()}": :${column.getProperty()}')
      .join(', ');
    final filter = [
      if (id != null) '"${id.getName()}": :${id.getProperty()}',
      if (version != null) '"${version.getName()}": :${version.getProperty()}',
    ].join(', ');

    return 'db.${metadata.getTableName()}.updateOne({ $filter }, { \$set: { $set } })';
  }

  @override
  String buildDeleteQuery(EntityMetadata<dynamic> metadata) {
    final id = metadata.getIdColumn();
    final version = metadata.getVersionColumn();
    final filter = [
      if (id != null) '"${id.getName()}": :${id.getProperty()}',
      if (version != null) '"${version.getName()}": :${version.getProperty()}',
    ].join(', ');

    return 'db.${metadata.getTableName()}.deleteOne({ $filter })';
  }
}

/// {@template mongo_dialect_filter_context}
/// A cursor over the positional values of a [QueryCriteria] while a filter is
/// rendered.
///
/// Rendering a criterion tree consumes values in depth-first [Part] order, and
/// different operators consume a different number of them (`between` two,
/// literal and null tests none, the rest one). The cursor keeps that position
/// in one small object instead of threading an index through every render
/// method.
///
/// It is single-use per render and not thread-safe: values are handed out in
/// order and never rewound.
/// {@endtemplate}
final class _FilterContext {
  /// {@template mongo_dialect_filter_context_source}
  /// The ordered values supplied by [QueryCriteria.getValues].
  ///
  /// The list is kept by reference, not copied, because the criteria already
  /// exposes an unmodifiable view. [take] reads it from the start.
  /// {@endtemplate}
  final List<Object?> source;
  /// {@template mongo_dialect_filter_context_index}
  /// The index of the next value to hand out.
  ///
  /// It starts at `0`, advances on every successful [take], and is what makes
  /// the cursor stateful. It is private so callers must go through [take] to
  /// keep the ordering guarantee.
  /// {@endtemplate}
  int _index = 0;

  /// {@template mongo_dialect_filter_context_constructor}
  /// Creates a cursor over [source].
  ///
  /// ### Parameters
  /// - [source]: the ordered values; stored by reference.
  ///
  /// ### Notes
  /// No validation happens here. An exhausted cursor is only detected when
  /// [take] is called past the end.
  /// {@endtemplate}
  _FilterContext(this.source);

  /// {@template mongo_dialect_filter_context_take}
  /// Returns the next value and advances the cursor.
  ///
  /// ### Returns
  /// `source[_index]`, with `_index` incremented afterwards. The value may be
  /// `null`; callers distinguish "no value" from "null value" by the throw,
  /// not by the result.
  ///
  /// ### Throws
  /// `IllegalStateException` when the cursor is already past the last value -
  /// `Filter consumes more values than supplied`. That means the predicate
  /// tree and the criteria's value list disagree, which is a caller bug.
  /// {@endtemplate}
  Object? take() {
    if (_index >= source.length) {
      throw IllegalStateException('Filter consumes more values than supplied');
    }
    return source[_index++];
  }
}