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

import 'dart:async';

import 'package:jetleaf_core/lang.dart';

import '../dialect/base/database_dialect.dart';
import '../driver/client/database_client.dart';
import '../mapping/column_metadata.dart';
import '../mapping/entity_metadata.dart';

/// {@template jetleaf_identifier_generation_context}
/// Inputs supplied to an [IdentifierGenerator] before an insert.
///
/// The repository supplies the implementation; generators only depend on this
/// contract. It is the seam that keeps generators decoupled from the repository
/// runtime: a generator receives everything it needs to compute a key - the
/// entity's mapping, the id column, the entity itself, a client and a dialect -
/// without knowing which repository or storage engine produced them.
///
/// The concrete implementation used by the built-in repository is
/// DefaultIdentifierGenerationContext. A custom context is only needed when a
/// generator is driven outside that runtime, for example in a unit test.
///
/// ### Contract and invariants
/// - Every getter returns the value captured for one insert; implementations are
///   expected to be immutable.
/// - Getters never return `null`: the context is only created when all five
///   inputs are available.
/// - Generators must treat the context as read-only input and must not assume it
///   outlives the insert.
///
/// ### See Also
/// - [IdentifierGenerator]
/// - DefaultIdentifierGenerationContext
/// - [EntityMetadata]
/// - [ColumnMetadata]
/// {@endtemplate}
abstract interface class IdentifierGenerationContext {
  /// {@template jetleaf_identifier_generation_context_class}
  /// Reflective [Class] handle for [IdentifierGenerationContext].
  ///
  /// [Class] is Jetleaf's mirror-free descriptor of a Dart type, carrying the
  /// type and the package name ([PackageNames.DATA]). It lets registries and
  /// generic utilities refer to the context contract as a type rather than as an
  /// instance. The handle is stateless and shared.
  /// {@endtemplate}
  static final Class<IdentifierGenerationContext> CLASS =
      Class<IdentifierGenerationContext>(null, PackageNames.DATA);

  /// {@template jetleaf_identifier_generation_context_get_metadata}
  /// Returns the mapped description of the entity being inserted.
  ///
  /// Generators use it to reach the entity's table coordinates, column
  /// mappings, id/version columns and reflective attribute accessors without
  /// depending on a concrete repository.
  ///
  /// ### Returns
  /// The [EntityMetadata] for the entity's type; never `null`.
  ///
  /// ### See Also
  /// - [ColumnMetadata]
  /// - [getColumn]
  /// {@endtemplate}
  EntityMetadata<dynamic> getMetadata();

  /// {@template jetleaf_identifier_generation_context_get_column}
  /// Returns the id column the generated value will populate.
  ///
  /// The descriptor exposes the column's property name, Dart field type,
  /// generation strategy and custom generator class, which a generator may use
  /// to shape the value it produces.
  ///
  /// ### Returns
  /// The [ColumnMetadata] for the primary key column; never `null`.
  ///
  /// ### See Also
  /// - [getMetadata]
  /// {@endtemplate}
  ColumnMetadata getColumn();

  /// {@template jetleaf_identifier_generation_context_get_entity}
  /// Returns the entity instance being inserted.
  ///
  /// It is a plain [Object] because the context is not generic over the entity
  /// type. A generator that needs a field reads it reflectively through
  /// [getMetadata]'s attribute accessors rather than by casting to a concrete
  /// entity class.
  ///
  /// ### Returns
  /// The entity whose id is being generated; never `null`.
  ///
  /// ### Notes
  /// The repository writes the generated id back onto this instance after
  /// [IdentifierGenerator.generate] returns a non-null value.
  /// {@endtemplate}
  Object getEntity();

  /// {@template jetleaf_identifier_generation_context_get_client}
  /// Returns the active [DatabaseClient] at insert time.
  ///
  /// A generator that must consult the database, for example to read a
  /// sequence or a counter row, can run statements through it. Most generators
  /// do not need it and compute the value in memory.
  ///
  /// ### Returns
  /// The repository's active client; never `null`.
  /// {@endtemplate}
  DatabaseClient getClient();

  /// {@template jetleaf_identifier_generation_context_get_dialect}
  /// Returns the [DatabaseDialect] rendering the insert.
  ///
  /// It exposes engine-specific behaviour such as identifier quoting, type
  /// mapping and sequence syntax, so a generator can stay portable across
  /// relational and document stores.
  ///
  /// ### Returns
  /// The dialect in use for the insert; never `null`.
  /// {@endtemplate}
  DatabaseDialect getDialect();
}

/// {@template jetleaf_identifier_generator}
/// Strategy that produces an identifier value before an insert.
///
/// Declare it with a custom annotation meta-annotated with `@IdGeneratorType`:
///
/// ```dart
/// final class OrderIdGenerator implements IdentifierGenerator {
///   @override
///   String generate(IdentifierGenerationContext context) =>
///       'ORD-${DateTime.now().microsecondsSinceEpoch}';
/// }
/// ```
///
/// The generator is instantiated once per repository and cached. It may return
/// a value or a `Future` of one; a `null` result leaves the id unset.
///
/// ### Contract and invariants
/// - Implementations must be stateless across entities, because one instance is
///   reused for every insert handled by the repository. Keep per-entity state
///   local to [generate].
/// - [generate] is only called when the id column is framework-generated (not
///   database-generated) and the entity's id is still `null`.
/// - The returned value is converted to the id column's Dart field type before
///   it is written onto the entity, so a generator may return a value in a
///   convenient representation.
/// - Returning `null` is allowed and leaves the id unset.
///
/// ### See Also
/// - [IdentifierGenerationContext]
/// - DefaultIdentifierGenerationContext
/// {@endtemplate}
abstract interface class IdentifierGenerator {
  /// {@template jetleaf_identifier_generator_class}
  /// Reflective [Class] handle for [IdentifierGenerator].
  ///
  /// [Class] is Jetleaf's mirror-free descriptor of a Dart type, carrying the
  /// type and the package name ([PackageNames.DATA]). The repository uses such
  /// handles to instantiate and cache generator implementations, and generic
  /// utilities use them to inspect annotations. The handle is stateless and
  /// shared.
  /// {@endtemplate}
  static final Class<IdentifierGenerator> CLASS =
      Class<IdentifierGenerator>(null, PackageNames.DATA);

  /// {@template jetleaf_identifier_generator_generate}
  /// Produces the identifier for [context].
  ///
  /// The repository calls this during insert, after it has decided that the id
  /// must be generated in Dart rather than by the database, and writes a
  /// non-null result back onto the entity.
  ///
  /// ### Parameters
  /// - [context]: the entity metadata, id column, entity instance, client and
  ///   dialect for the insert.
  ///
  /// ### Returns
  /// The id value, or a [Future] of one. The type is `Object?` because the id
  /// column's Dart type varies (String, int, UUID and so on); the repository
  /// converts the value to the column's field type before writing it. Returning
  /// `null` leaves the id unset.
  ///
  /// ### Throws
  /// Any exception thrown by an implementation aborts the insert and propagates
  /// to the caller.
  ///
  /// ### Notes
  /// Implementations are cached per repository, so they must not retain mutable
  /// state between calls.
  ///
  /// ### See Also
  /// - [IdentifierGenerationContext]
  /// {@endtemplate}
  FutureOr<Object?> generate(IdentifierGenerationContext context);
}