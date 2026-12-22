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

import './data_access_exception.dart';

/// {@template jetleaf_entity_not_found_exception}
/// An entity that was expected to exist is absent from the store.
///
/// It carries the entity type and the looked-up identifier so callers can build
/// a precise `404` response instead of guessing from a message.
///
/// ### Notes
/// No code in `jetleaf_data` currently throws it; application code or a future
/// repository API can.
///
/// ### Handling
/// Map it to `404 Not Found` at the API edge if your application uses it.
/// {@endtemplate}
class EntityNotFoundException extends DataAccessException {
  /// {@template jetleaf_entity_not_found_exception_entity_type}
  /// The runtime type of the missing entity.
  ///
  /// Null when the thrower did not know it. API layers read it to name the
  /// resource in a `404` response without parsing [message].
  ///
  /// ### See Also
  /// - [id]
  /// - [getEntityType]
  /// {@endtemplate}
  final Type? entityType;

  /// {@template jetleaf_entity_not_found_exception_id}
  /// The identifier that was looked up.
  ///
  /// Typed as [Object] because the exception does not know the repository's id
  /// type. Null when unknown. Handlers echo it into the `404` payload so the
  /// caller learns which key was missing.
  ///
  /// ### See Also
  /// - [entityType]
  /// - [getId]
  /// {@endtemplate}
  final Object? id;

  /// {@template jetleaf_entity_not_found_exception_constructor}
  /// Creates an entity-not-found exception.
  ///
  /// ### Parameters
  /// - [message]: a human-readable description.
  /// - [entityType]: the missing entity's type, if known.
  /// - [id]: the identifier that was looked up, if known.
  /// - [cause]: the underlying error, if any.
  /// {@endtemplate}
  EntityNotFoundException(
    String message, {
    this.entityType,
    this.id,
    Object? cause,
  }) : super(message, cause);

  /// {@template jetleaf_entity_not_found_exception_get_entity_type}
  /// Returns the runtime [Type] of the missing entity, if known.
  ///
  /// This is the accessor form of [entityType], for callers that read it
  /// through a method.
  ///
  /// ### Returns
  /// The missing entity's type, or `null` when the thrower did not know it.
  /// {@endtemplate}
  Type? getEntityType() => entityType;

  /// {@template jetleaf_entity_not_found_exception_get_id}
  /// Returns the identifier that was looked up, if known.
  ///
  /// This is the accessor form of [id], for callers that read it through a
  /// method.
  ///
  /// ### Returns
  /// The looked-up identifier, or `null` when the thrower did not know it.
  /// {@endtemplate}
  Object? getId() => id;
}

/// {@template jetleaf_incorrect_result_size_exception}
/// A query returned a different number of rows than expected.
///
/// Typically this means more than one row for a single-result method. The
/// repository proxy throws it when a method returning one entity matches
/// several rows, so the caller's assumption about uniqueness is wrong.
///
/// ### Handling
/// Fetch a collection instead, narrow the predicate, or use a limit. Do not
/// silently take the first row.
/// {@endtemplate}
class IncorrectResultSizeDataAccessException extends DataAccessException {
  /// {@template jetleaf_incorrect_result_size_exception_expected_size}
  /// The expected number of rows.
  ///
  /// For a single-result method this is normally `1`; for a ranged result it is
  /// the maximum the caller declared acceptable. Callers compare it with
  /// [actualSize] to explain the mismatch.
  ///
  /// ### See Also
  /// - [actualSize]
  /// - [getExpectedSize]
  /// {@endtemplate}
  final int expectedSize;

  /// {@template jetleaf_incorrect_result_size_exception_actual_size}
  /// The actual number of rows returned, if known.
  ///
  /// Null when the executor detected the mismatch without counting the rows,
  /// for example when it stopped after the first extra row.
  ///
  /// ### See Also
  /// - [expectedSize]
  /// - [getActualSize]
  /// {@endtemplate}
  final int? actualSize;

  /// {@template jetleaf_incorrect_result_size_exception_constructor}
  /// Creates an incorrect-result-size exception.
  ///
  /// ### Parameters
  /// - [message]: a description, usually naming the method and counts.
  /// - [expectedSize]: the maximum expected rows.
  /// - [actualSize]: the rows actually returned.
  /// {@endtemplate}
  IncorrectResultSizeDataAccessException(
    super.message,
    this.expectedSize, [
    this.actualSize,
  ]);

  /// {@template jetleaf_incorrect_result_size_exception_get_expected_size}
  /// Returns the expected number of rows.
  ///
  /// This is the accessor form of [expectedSize].
  ///
  /// ### Returns
  /// The maximum number of rows the caller expected.
  /// {@endtemplate}
  int getExpectedSize() => expectedSize;

  /// {@template jetleaf_incorrect_result_size_exception_get_actual_size}
  /// Returns the actual number of rows returned, if known.
  ///
  /// This is the accessor form of [actualSize].
  ///
  /// ### Returns
  /// The row count, or `null` when it was not counted.
  /// {@endtemplate}
  int? getActualSize() => actualSize;
}

/// {@template jetleaf_empty_result_exception}
/// A query that must return exactly one value returned nothing.
///
/// This is the cardinality counterpart of
/// [IncorrectResultSizeDataAccessException]: zero rows for a required single
/// result is an error, while zero rows for a nullable single result yields
/// `null`. The shared executor throws it so generated and hand-written
/// repositories behave identically.
///
/// ### Handling
/// Either treat the absence as a `404`, or change the method to return a
/// nullable type if absence is expected.
/// {@endtemplate}
class EmptyResultDataAccessException extends DataAccessException {
  /// {@template jetleaf_empty_result_exception_expected_size}
  /// The expected number of rows, normally `1`.
  ///
  /// It records how many rows the query had to return to be valid, so a
  /// handler can tell a required single result from a minimum-count query.
  ///
  /// ### See Also
  /// - [getExpectedSize]
  /// {@endtemplate}
  final int expectedSize;

  /// {@template jetleaf_empty_result_exception_constructor}
  /// Creates an empty-result exception.
  ///
  /// ### Parameters
  /// - [message]: a description naming the query.
  /// - [expectedSize]: the minimum expected rows, default `1`.
  /// {@endtemplate}
  EmptyResultDataAccessException(super.message, [this.expectedSize = 1]);

  /// {@template jetleaf_empty_result_exception_get_expected_size}
  /// Returns the expected number of rows.
  ///
  /// This is the accessor form of [expectedSize].
  ///
  /// ### Returns
  /// The minimum number of rows the query had to return.
  /// {@endtemplate}
  int getExpectedSize() => expectedSize;
}