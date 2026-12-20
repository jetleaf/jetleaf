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

import 'dart:async';

import 'package:jetleaf_core/lang.dart';

import '../annotation/value_generation.dart';
import '../dialect/base/database_dialect.dart';
import '../driver/client/database_client.dart';
import '../mapping/column_metadata.dart';
import '../mapping/entity_metadata.dart';

/// {@template jetleaf_value_generation_context}
/// Inputs supplied to a [ValueGenerator] before an insert or update.
///
/// A generator is a small strategy that fills a column value the caller did
/// not provide. To decide what to write it may need the entity, the target
/// column, the entity metadata, the active client and dialect, and whether the
/// operation is an insert or an update. This interface groups those inputs so
/// generators stay independent of how the repository is wired.
///
/// The repository supplies the implementation - `DefaultValueGenerationContext`
/// in the Jetleaf runtime - and generators only depend on this contract, which
/// keeps them easy to test with a hand-written fake.
///
/// ### Contract and invariants
/// - Every getter returns a non-null value.
/// - An instance describes one column of one entity for one event; it is not
///   reused across columns.
/// - The context is read-only: a generator may read the entity but should not
///   mutate it. The runtime writes the generated value after
///   [ValueGenerator.generate] returns.
///
/// ### See Also
/// - [ValueGenerator]
/// - [GenerationEvent]
/// - `DefaultValueGenerationContext`
/// {@endtemplate}
abstract interface class ValueGenerationContext {
  /// {@template jetleaf_value_generation_context_class}
  /// Reflective [Class] handle for [ValueGenerationContext].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. This handle is tagged
  /// with [PackageNames.DATA] so the reflection and metadata registries can
  /// locate the declaration. It is static metadata, used when the type must be
  /// addressed as a value rather than instantiated.
  /// {@endtemplate}
  static final Class<ValueGenerationContext> CLASS =
      Class<ValueGenerationContext>(null, PackageNames.DATA);

  /// {@template jetleaf_value_generation_context_get_metadata}
  /// Returns the mapping metadata of the entity being persisted.
  ///
  /// The metadata is the mapped description of the whole entity: its table,
  /// columns, property mapping and the helpers used to read and write
  /// attributes. A generator consults it when the value depends on more than
  /// the single target column - copying a composite key, checking a sibling
  /// field, or reading the current attribute value.
  ///
  /// ### Returns
  /// The non-null [EntityMetadata] of the entity. Its type argument is
  /// `dynamic` because the context is not generic over the entity type.
  /// {@endtemplate}
  EntityMetadata<dynamic> getMetadata();

  /// {@template jetleaf_value_generation_context_get_column}
  /// Returns the column whose value is being generated.
  ///
  /// It identifies both the Dart property (`getProperty`) and the storage
  /// column (`getName`), and carries the declared field type and the
  /// generation annotation that scheduled this run. A generator uses it to
  /// know exactly which field its result will be written to.
  ///
  /// ### Returns
  /// The non-null [ColumnMetadata] of the target column.
  /// {@endtemplate}
  ColumnMetadata getColumn();

  /// {@template jetleaf_value_generation_context_get_entity}
  /// Returns the entity instance being persisted.
  ///
  /// The value is typed [Object] because the context is not generic. A
  /// generator that needs a specific type casts it; one that does not can
  /// still pass it to metadata helpers such as `readAttribute`. It is the same
  /// instance the repository will insert or update.
  ///
  /// ### Returns
  /// The non-null entity object under construction.
  /// {@endtemplate}
  Object getEntity();

  /// {@template jetleaf_value_generation_context_get_client}
  /// Returns the database client active for the current operation.
  ///
  /// A generator that needs data the entity does not carry - a sequence
  /// value, a tenant setting, a lookup row - can run a query through this
  /// client. It is resolved for the repository at call time, so it reflects
  /// the connection the operation is actually using.
  ///
  /// ### Returns
  /// The non-null [DatabaseClient] for the operation.
  /// {@endtemplate}
  DatabaseClient getClient();

  /// {@template jetleaf_value_generation_context_get_dialect}
  /// Returns the database dialect active for the current operation.
  ///
  /// The dialect exposes the target database's capabilities and renders
  /// platform-specific statements. Generators use it when a value or a query
  /// must differ by database, instead of hard-coding a platform check.
  ///
  /// ### Returns
  /// The non-null [DatabaseDialect] for the operation.
  /// {@endtemplate}
  DatabaseDialect getDialect();

  /// {@template jetleaf_value_generation_context_get_event}
  /// Returns the event that triggered generation.
  ///
  /// It is [GenerationEvent.insert] for an insert and [GenerationEvent.update]
  /// for an update, so a generator can produce different values in each case -
  /// a creation stamp versus a modification stamp. The runtime only calls the
  /// generator when the column's configured event applies.
  ///
  /// ### Returns
  /// The non-null [GenerationEvent] in progress.
  /// {@endtemplate}
  GenerationEvent getEvent();
}

/// {@template jetleaf_value_generator}
/// Strategy that produces a column value before an insert or update.
///
/// A generator fills a field the caller left unset, or refreshes one on every
/// write: a tenant stamp, an audit marker, a slug, a checksum. It is declared
/// with a custom annotation meta-annotated with `@ValueGenerationType`, which
/// names the generator class and the [GenerationEvent] it runs for:
///
/// ```dart
/// final class TenantStampGenerator implements ValueGenerator {
///   @override
///   String generate(ValueGenerationContext context) => currentTenant();
/// }
/// ```
///
/// The runtime instantiates the generator once per repository and caches it,
/// then calls [generate] for each applicable column. The result may be a value
/// or a `Future` of one; a `null` result leaves the field unchanged.
///
/// ### Contract and invariants
/// - Implementations need a public no-argument constructor; they are created
///   reflectively.
/// - [generate] receives a fresh [ValueGenerationContext] per column and must
///   not retain or mutate it.
/// - A non-null result is converted to the column's field type and written
///   back to the entity.
///
/// ### See Also
/// - [ValueGenerationContext]
/// - [GenerationEvent]
/// - `@ValueGenerationType`
/// {@endtemplate}
abstract interface class ValueGenerator {
  /// {@template jetleaf_value_generator_class}
  /// Reflective [Class] handle for [ValueGenerator].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor, tagged here with
  /// [PackageNames.DATA]. It is used to address the interface as a value - for
  /// registry lookups or generic checks - rather than to create an instance,
  /// since generators are instantiated from their concrete implementation.
  /// {@endtemplate}
  static final Class<ValueGenerator> CLASS = Class<ValueGenerator>(null, PackageNames.DATA);

  /// {@template jetleaf_value_generator_generate}
  /// Produces the value for [context].
  ///
  /// The runtime awaits the result, so an implementation may be synchronous or
  /// asynchronous. When the returned value is non-null it is converted to the
  /// target column's field type and written to the entity; when it is `null`
  /// the field keeps the value the caller set.
  ///
  /// ### Parameters
  /// - [context]: the entity, column, client, dialect and event for this run.
  ///
  /// ### Returns
  /// The value to store, or a `Future` of it. Returning `null` means "no
  /// change".
  ///
  /// ### Example
  /// ```dart
  /// final class UpperCaseGenerator implements ValueGenerator {
  ///   @override
  ///   FutureOr<Object?> generate(ValueGenerationContext context) {
  ///     final value = context.getMetadata().readAttribute(
  ///       context.getEntity(),
  ///       context.getColumn().getProperty(),
  ///     );
  ///     return value is String ? value.toUpperCase() : value;
  ///   }
  /// }
  /// ```
  /// {@endtemplate}
  FutureOr<Object?> generate(ValueGenerationContext context);
}