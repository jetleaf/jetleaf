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

import '../annotation/value_generation.dart';
import '../dialect/base/database_dialect.dart';
import '../driver/client/database_client.dart';
import '../mapping/column_metadata.dart';
import '../mapping/entity_metadata.dart';
import './value_generator.dart';
import 'package:meta/meta.dart';

/// {@template jetleaf_default_value_generation_context}
/// Concrete [ValueGenerationContext] handed to a [ValueGenerator] by the
/// repository runtime.
///
/// A value generator runs immediately before an insert or an update to compute
/// a column value the caller did not set: a tenant stamp, an audit marker, a
/// normalized code. To compute it, the generator needs more than the raw field
/// value: it needs the mapped entity, the column being written, the live
/// database client and dialect, and which event is in progress. This class is
/// the immutable bundle of exactly those inputs.
///
/// `AbstractCrudRepository` builds one per applicable column, calls
/// [ValueGenerator.generate], and writes a non-null result back through
/// `EntityMetadata.writeAttribute`. Generators should depend on the
/// [ValueGenerationContext] interface rather than on this class, so tests can
/// supply their own implementation.
///
/// ### Contract and invariants
/// - Every field is `final`; an instance never changes after construction.
/// - All six constructor arguments are required and non-null.
/// - Equality and hash code are derived from all six fields, so two contexts
///   are equal only when they describe the same metadata, column, entity,
///   client, dialect and event.
///
/// ### Notes
/// This type is an implementation detail of the repository runtime. It is
/// public because the runtime and the generators live in different libraries.
///
/// ### See Also
/// - [ValueGenerationContext]
/// - [ValueGenerator]
/// - [GenerationEvent]
/// {@endtemplate}
@internal
final class DefaultValueGenerationContext with EqualsAndHashCode implements ValueGenerationContext {
  /// {@template jetleaf_default_value_generation_context_class}
  /// Reflective [Class] handle for [DefaultValueGenerationContext].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. This handle is tagged
  /// with [PackageNames.DATA] so registries can locate the declaration. It is
  /// used when the type must be addressed as a value - for registry lookups or
  /// generic APIs - rather than instantiated, and it carries no per-instance
  /// state.
  /// {@endtemplate}
  static final Class<DefaultValueGenerationContext> CLASS = Class<DefaultValueGenerationContext>(null, PackageNames.DATA);

  /// {@template jetleaf_default_value_generation_context_field_metadata}
  /// Mapping metadata of the entity being persisted.
  ///
  /// It describes the entity as a whole - table, columns and property
  /// mapping - so a generator can consult a sibling column or read another
  /// attribute while generating this one. [getColumn] narrows the same mapping
  /// to the single target column. Exposed through [getMetadata] and included
  /// in equality.
  /// {@endtemplate}
  final EntityMetadata<dynamic> _metadata;

  /// {@template jetleaf_default_value_generation_context_field_column}
  /// Mapping descriptor of the column whose value is being generated.
  ///
  /// It carries both the Dart property name and the storage column name, the
  /// declared field type, and the generation annotation that scheduled this
  /// run. A generator uses it to know exactly which field its result will be
  /// written to. Exposed through [getColumn] and included in equality.
  /// {@endtemplate}
  final ColumnMetadata _column;

  /// {@template jetleaf_default_value_generation_context_field_entity}
  /// The entity instance being persisted.
  ///
  /// It is typed [Object] because the context is not generic over the entity
  /// type: a generator that knows the type casts it, and one that does not can
  /// still pass it to metadata helpers such as `readAttribute`. It is the same
  /// instance the repository is about to insert or update. Exposed through
  /// [getEntity] and included in equality.
  /// {@endtemplate}
  final Object _entity;

  /// {@template jetleaf_default_value_generation_context_field_client}
  /// Database client active for the current operation.
  ///
  /// A generator can use it to run a query while the write is in progress -
  /// for example to read a sequence, a tenant setting or a lookup row. It is
  /// the client resolved for the repository at call time, not a cached
  /// connection. Exposed through [getClient] and included in equality.
  /// {@endtemplate}
  final DatabaseClient _client;

  /// {@template jetleaf_default_value_generation_context_field_dialect}
  /// Database dialect active for the current operation.
  ///
  /// The dialect describes the target database's capabilities and renders its
  /// statements. A generator consults it when the generated value or the query
  /// behind it depends on the platform, instead of hard-coding a database
  /// check. Exposed through [getDialect] and included in equality.
  /// {@endtemplate}
  final DatabaseDialect _dialect;

  /// {@template jetleaf_default_value_generation_context_field_event}
  /// The persistence event that triggered generation.
  ///
  /// It is [GenerationEvent.insert] during an insert and
  /// [GenerationEvent.update] during an update, so a generator can tell
  /// whether the field is being initialized or refreshed. Exposed through
  /// [getEvent] and included in equality.
  /// {@endtemplate}
  final GenerationEvent _event;

  /// {@template jetleaf_default_value_generation_context_constructor}
  /// Creates a context from the six inputs a generator may need.
  ///
  /// Every argument is required and stored as given; no validation or copying
  /// happens. The repository runtime is the usual caller.
  ///
  /// ### Parameters
  /// - [metadata]: mapping metadata of the entity being persisted.
  /// - [column]: the column whose value is being generated.
  /// - [entity]: the entity instance being persisted.
  /// - [client]: the active database client.
  /// - [dialect]: the active database dialect.
  /// - [event]: whether this run is for an insert or an update.
  ///
  /// ### Example
  /// ```dart
  /// final context = DefaultValueGenerationContext(
  ///   metadata: entityMetadata,
  ///   column: tenantColumn,
  ///   entity: invoice,
  ///   client: activeClient,
  ///   dialect: dialect,
  ///   event: GenerationEvent.insert,
  /// );
  /// ```
  /// {@endtemplate}
  const DefaultValueGenerationContext({
    required EntityMetadata<dynamic> metadata,
    required ColumnMetadata column,
    required Object entity,
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required GenerationEvent event,
  })  : _metadata = metadata,
        _column = column,
        _entity = entity,
        _client = client,
        _dialect = dialect,
        _event = event;

  @override
  EntityMetadata<dynamic> getMetadata() => _metadata;

  @override
  ColumnMetadata getColumn() => _column;

  @override
  Object getEntity() => _entity;

  @override
  DatabaseClient getClient() => _client;

  @override
  DatabaseDialect getDialect() => _dialect;

  @override
  GenerationEvent getEvent() => _event;

  @override
  List<Object?> equalizedProperties() => [_metadata, _column, _entity, _client, _dialect, _event];
}