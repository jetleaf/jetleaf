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

/// {@template jetleaf_data_access_exception}
/// The root of every data access and persistence error in Jetleaf Data.
///
/// It gives callers one store-agnostic exception model across relational SQL
/// and document databases, while preserving the underlying driver failure as
/// the [cause].
///
/// ### Contract and invariants
/// - Every subtype is catchable as `DataAccessException`.
/// - The cause is preserved, never folded into the message.
/// - Messages are for developers and are not a stable API: do not parse them,
///   branch on the type instead.
/// - The class is not sealed: driver adapters and applications can add their
///   own subtypes.
///
/// ### Usage Example
/// ```dart
/// try {
///   await userRepository.save(user);
/// } on OptimisticLockException catch (e) {
///   // Handle concurrent modification conflict
/// } on DataAccessException catch (e) {
///   // Handle general persistence failure
/// }
/// ```
///
/// ### Exception hierarchy
/// - Grammar and constraints: [BadSqlGrammarException], [DuplicateKeyException].
/// - Concurrency: [OptimisticLockException].
/// - Results: [EntityNotFoundException], [IncorrectResultSizeDataAccessException],
///   [EmptyResultDataAccessException].
/// - Infrastructure: [CannotGetDatabaseConnectionException],
///   [DataAccessResourceFailureException], [QueryTimeoutException].
/// - Transactions: [TransactionException].
/// - Mapping and queries: [EntityMappingException], [QueryDerivationException].
/// - Migrations: [MigrationException].
///
/// ### Handling
/// Catch the most specific subtype first, then this type as a last resort:
/// ```dart
/// try {
///   await userRepository.save(user);
/// } on OptimisticLockException {
///   // reload and retry
/// } on DataAccessException catch (error, stackTrace) {
///   // log the cause, return a generic failure
/// }
/// ```
///
/// ### See Also
/// - [OptimisticLockException]
/// - [DuplicateKeyException]
/// - [EntityMappingException]
/// - [QueryDerivationException]
/// - [TransactionException]
/// {@endtemplate}
class DataAccessException extends RuntimeException {
  /// {@template jetleaf_data_access_exception_constructor}
  /// Creates a data access exception.
  ///
  /// ### Parameters
  /// - [message]: a human-readable description.
  /// - [cause]: the underlying driver or lower-level error, if any. It is kept
  ///   for diagnosis and is not part of the message.
  ///
  /// ### Notes
  /// Prefer passing the driver error as the cause rather than embedding its
  /// text in the message; handlers can then inspect it.
  /// {@endtemplate}
  DataAccessException(super.message, [Object? cause]) : super(cause: cause);
}
