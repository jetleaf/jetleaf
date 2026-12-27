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

import 'package:meta/meta.dart';

import '../../driver/client/database_client.dart';
import '../../driver/execution/statement_options.dart';
import '../../driver/mapping/entity_row_mapper.dart';
import '../../exception/mapping_exception.dart';
import '../../mapping/entity_metadata.dart';
import '../../mapping/entity_metadata_registry.dart';
import '../../mapping/type_converter_registry.dart';
import '../context/persistence_context.dart';

/// {@template jetleaf_document_reference_resolver}
/// Resolves eager document references after a read has mapped its entities.
///
/// A reference property (for example MongoDB `@DBRef`) is stored as a column
/// holding the target identifier, so the row mapper can only rebuild an
/// identifier stub synchronously. This resolver completes the stub for eager
/// references by loading the target through the same [client] the owner was
/// read from:
///
/// - the active [PersistenceContext] is consulted first, so a managed target
///   is reused;
/// - loaded targets are cached per resolution pass, keyed by entity type and
///   identifier, so two owners pointing at the same target issue one read;
/// - a target currently being resolved is returned from the in-progress map,
///   which terminates cycles (`A -> B -> A`);
/// - a missing target writes `null` when the reference column is nullable and
///   throws [EntityMappingException] when it is not.
///
/// Lazy references are left untouched: their stub stays in place and the
/// generated accessor loads them through `LazyReference`.
///
/// ### See Also
/// - [EntityMetadata.getDocumentReferences]
/// - [PersistenceContext]
/// {@endtemplate}
@internal
final class DocumentReferenceResolver {
  /// Metadata registry used to resolve a reference target.
  final EntityMetadataRegistry _registry;

  /// Converters used to rebuild target entities from stored rows.
  final TypeConverterRegistry _converters;

  /// Client used for target lookups; normally the client that read the owner.
  final DatabaseClient _client;

  /// Active first-level cache, or `null` outside a persistence context.
  final PersistenceContext? _context;

  /// Resolved targets for this pass, keyed by `type#id`.
  final Map<String, Object?> _cache = {};

  /// Targets whose load is running, keyed by `type#id`.
  final Map<String, Object> _inProgress = {};

  /// Creates a resolver for one read pass.
  ///
  /// ### Parameters
  /// - [registry]: resolves target metadata.
  /// - [converters]: converts stored values back to entity fields.
  /// - [client]: executes the target lookups.
  /// - [context]: optional persistence context consulted before the client.
  DocumentReferenceResolver({
    required EntityMetadataRegistry registry,
    required TypeConverterRegistry converters,
    required DatabaseClient client,
    PersistenceContext? context,
  })  : _registry = registry,
        _converters = converters,
        _client = client,
        _context = context;

  /// Resolves every eager document reference of [entities] in place.
  ///
  /// ### Parameters
  /// - [entities]: mapped owner entities to complete.
  ///
  /// ### Throws
  /// [EntityMappingException] when a non-nullable reference points at a
  /// missing target document.
  Future<void> resolveAll(Iterable<Object> entities) async {
    for (final entity in entities) {
      final metadata = _registry.getForType(entity.runtimeType);
      final idColumn = metadata.getIdColumn();
      final id = idColumn == null ? null : metadata.readAttribute(entity, idColumn.getProperty());
      final key = id == null ? null : '${metadata.getEntityType()}#$id';

      if (key != null) _inProgress[key] = entity;
      try {
        await _resolveOwner(entity);
      } finally {
        if (key != null) {
          _inProgress.remove(key);
          _cache[key] = entity;
        }
      }
    }
  }

  /// Resolves the eager references of one [owner].
  Future<void> _resolveOwner(Object owner) async {
    final metadata = _registry.getForType(owner.runtimeType);
    final references = metadata.getDocumentReferences();
    if (references.isEmpty) return;

    for (final entry in references.entries) {
      final property = entry.key;
      if (metadata.isLazyDocumentReference(property)) continue;

      final current = metadata.readAttribute(owner, property);
      if (current == null) continue;

      final target = _registry.getForType(entry.value);
      final idColumn = target.getIdColumn();
      if (idColumn == null) continue;

      final rawId = target.readAttribute(current, idColumn.getProperty());
      if (rawId == null) continue;

      final resolved = await _load(target, rawId);
      if (resolved == null) {
        final column = metadata.getColumnByProperty(property);
        if (column != null && !column.isNullable()) {
          throw EntityMappingException(
            'Document reference "$property" on ${metadata.getSimpleName()} '
            'points at ${target.getSimpleName()}#$rawId, which does not exist, '
            'and the reference column "${column.getName()}" is not nullable.',
          );
        }
      }
      metadata.writeAttribute(owner, property, resolved);
    }
  }

  /// Loads one target, caching the result and guarding against cycles.
  Future<Object?> _load(EntityMetadata<dynamic> target, Object id) async {
    final key = '${target.getEntityType()}#$id';
    if (_cache.containsKey(key)) return _cache[key];

    final running = _inProgress[key];
    if (running != null) return running;

    final context = _context;
    if (context != null) {
      final managed = context.find(target, id);
      if (managed != null) {
        _cache[key] = managed;
        return managed;
      }
    }

    final idColumn = target.getIdColumn()!;
    final documents = await _client.findDocumentsWithOptions(
      target.getTableName(),
      {idColumn.getName(): _converters.toColumn(id, idColumn.getFieldType())},
      limit: 1,
      options: StatementOptions.defaults,
    );
    if (documents.isEmpty) {
      _cache[key] = null;
      return null;
    }

    final mapper = EntityRowMapper<dynamic>(target, _converters, _registry);
    final loaded = mapper.mapRow(documents.single);
    _inProgress[key] = loaded;
    try {
      await _resolveOwner(loaded);
    } finally {
      _inProgress.remove(key);
    }
    _cache[key] = loaded;
    return loaded;
  }
}
