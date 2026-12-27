import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:jetleaf_core/lang.dart';
import '../../src/exception/mapping_exception.dart';
import '../../src/mapping/column_metadata.dart';
import '../../src/mapping/entity_metadata.dart';
import '../../src/mapping/relationship_metadata.dart';

/// {@template jetleaf_data_analyzer_entity_metadata_factory}
/// Builds validation-only [EntityMetadata] from analyzer elements.
///
/// The runtime metadata is produced by `EntityMetadataBuilder` from reflective
/// `Class<T>` values. At build time there is no runtime [Type] for analyzed
/// sources, so this factory constructs the same value object directly:
///
/// - public instance fields and getters become columns;
/// - to-one fields whose type is another project class become relationships;
/// - the target entity is recorded by name, which `PartTree` consumes through
///   its name resolver.
///
/// Only the members used by query parsing are meaningful. Table names,
/// indexes and reflective fields are placeholders because derived-query
/// validation never reads them.
/// {@endtemplate}
final class AnalyzerEntityMetadataFactory {
  final Map<String, ClassElement> _elements;
  final Map<String, EntityMetadata<dynamic>> _cache = {};

  /// Creates a factory over the project's classes, keyed by simple name.
  AnalyzerEntityMetadataFactory(this._elements);

  /// Resolves metadata for [name], or `null` when the entity is unknown.
  EntityMetadata<dynamic>? tryResolve(String name) {
    final cached = _cache[name];
    if (cached != null) return cached;

    final element = _elements[name];
    if (element == null) return null;

    final metadata = _build(element);
    _cache[name] = metadata;
    return metadata;
  }

  /// Resolves metadata for [name], throwing when the entity is unknown.
  ///
  /// Used as the `PartTree` name resolver: an unknown nested target means the
  /// path cannot be validated at build time.
  EntityMetadata<dynamic> resolve(String name) {
    final metadata = tryResolve(name);
    if (metadata == null) {
      throw QueryDerivationException(
        'Cannot resolve entity "$name" in the scanned project',
        methodName: name,
      );
    }
    return metadata;
  }

  /// Builds metadata for [element].
  EntityMetadata<dynamic> _build(ClassElement element) {
    final entityNames = _elements.keys.toSet();
    final columns = <ColumnMetadata>[];
    final relationships = <RelationshipMetadata>[];
    final seen = <String>{};

    // Collects one property, classifying it as a relationship when its type
    // is a to-one project entity.
    void addProperty(String name, DartType type) {
      if (!seen.add(name)) return;

      final targetName = _toOneEntityName(type, entityNames);
      if (targetName != null) {
        relationships.add(
          RelationshipMetadata(
            property: name,
            fieldType: Object,
            type: RelationshipType.manyToOne,
            targetEntity: Object,
            targetEntityName: targetName,
          ),
        );
      } else {
        columns.add(
          ColumnMetadata(
            name: name,
            property: name,
            fieldType: Object,
          ),
        );
      }
    }

    for (final field in element.fields) {
      if (field.isStatic || !field.isPublic) continue;
      final name = field.name;
      if (name != null) addProperty(name, field.type);
    }

    for (final method in element.methods) {
      if (method is! GetterElement || method.isStatic || !method.isPublic) {
        continue;
      }
      final name = method.name;
      if (name != null) addProperty(name, method.returnType);
    }

    final namedQueries = <String, String>{};
    for (final annotation in element.metadata.annotations) {
      final value = annotation.computeConstantValue();
      if (value == null) continue;

      void addNamedQuery(Object? annotationValue) {
        if (annotationValue is! DartObject) return;
        final name = annotationValue.getField('name')?.toStringValue();
        final query = annotationValue.getField('query')?.toStringValue();
        if (name != null && query != null) namedQueries[name] = query;
      }

      switch (value.type?.element?.name) {
        case 'NamedQuery':
          addNamedQuery(value);
        case 'NamedQueries':
          final queries = value.getField('queries')?.toListValue();
          if (queries != null) {
            for (final query in queries) {
              addNamedQuery(query);
            }
          }
      }
    }

    return EntityMetadata(
      entityClass: Class<dynamic>(),
      entityType: Object,
      simpleName: element.name ?? 'Entity',
      tableName: element.name ?? 'entity',
      columns: columns,
      relationships: relationships,
      indexes: const [],
      fields: const {},
      namedQueries: namedQueries,
    );
  }

  /// Returns the target entity name when [type] is a to-one project entity.
  ///
  /// Collections (`List`, `Set`, `Iterable`, `Map`, `Collection`) are not
  /// navigable in derived paths, so they stay ordinary columns.
  String? _toOneEntityName(DartType type, Set<String> entityNames) {
    if (type is! InterfaceType) return null;

    final name = type.element.name;
    if (name == null) return null;
    if (const {
      'List',
      'Set',
      'Iterable',
      'Map',
      'Collection',
    }.contains(name)) {
      return null;
    }

    return entityNames.contains(name) ? name : null;
  }
}