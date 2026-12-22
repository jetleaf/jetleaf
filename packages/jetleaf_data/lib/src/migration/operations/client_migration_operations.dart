import 'package:jetleaf_core/lang.dart';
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

import '../../driver/client/database_client.dart';
import '../../driver/client/query_result.dart';
import '../core/migration.dart';
import '../helpers/placeholder_replacer.dart';

/// {@template jetleaf_data_migration_operations_client_migration_operations}
/// [MigrationOperations] backed by a [DatabaseClient] and an optional
/// [PlaceholderReplacer].
///
/// This adapter lets a migration written against [MigrationOperations] run on
/// whichever driver the engine configured. SQL statements are expanded by the
/// replacer, when one is present, and then handed to [DatabaseClient.execute]
/// or [DatabaseClient.query]. Document operations are forwarded to the client's
/// document API without expansion, because the client owns their document
/// semantics.
///
/// The engine builds it through `ClientMigrationOperationsFactory` right before
/// executing a run, passing the client it already holds and the run's
/// replacer.
///
/// ### Contract and invariants
/// - [execute] and [query] expand placeholders first; document operations are
///   forwarded verbatim.
/// - Without a replacer, SQL is sent exactly as written.
/// - Every call uses the client's current connection and transaction; this
///   class never begins, commits or closes one.
/// - The instance is immutable: it holds references to its arguments, not
///   copies of them.
///
/// ### Notes
/// - [execute] discards the affected-row count the client returns, because
///   [MigrationOperations.execute] returns `void`.
/// - [query] returns the client's [QueryResult] unchanged.
/// - Bind values in `parameters` are passed through untouched. Placeholders in
///   the SQL text are expanded here; `?`-style bind parameters remain the
///   client's job.
///
/// ### See Also
/// - [MigrationOperations] for the contract.
/// - [DatabaseClient] for the driver operations it delegates to.
/// - [PlaceholderReplacer] for the `${...}` expansion applied to SQL.
/// {@endtemplate}
final class ClientMigrationOperations implements MigrationOperations {
  /// {@template jetleaf_data_migration_operations_client_migration_operations_class_handle}
  /// Reflective [Class] handle for [ClientMigrationOperations].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it carries the
  /// represented type and its owning package without `dart:mirrors`. The handle
  /// is registered in the materialized runtime registry, so `Class<T>()`
  /// equality and lookups work without mirrors.
  ///
  /// It is a `static final`, initialized once when the library loads, and is
  /// tagged with [PackageNames.DATA] because the class ships in `jetleaf_data`.
  ///
  /// ### See Also
  /// - [Class]
  /// - [MigrationOperations.CLASS]
  /// {@endtemplate}
  static final Class<ClientMigrationOperations> CLASS = Class<ClientMigrationOperations>(null, PackageNames.DATA);
  /// {@template jetleaf_data_migration_operations_client_migration_operations_client}
  /// The driver client every operation is delegated to.
  ///
  /// It is stored by reference and never replaced. It owns the connection and
  /// transaction, so this class neither opens nor closes it: SQL goes through
  /// its statement API and document operations through its document API.
  ///
  /// Every method reads it, and it is never `null` because the constructor
  /// requires it.
  /// {@endtemplate}
  final DatabaseClient _client;
  /// {@template jetleaf_data_migration_operations_client_migration_operations_placeholders}
  /// Optional placeholder expander applied to SQL before execution.
  ///
  /// It is an optional positional constructor argument and defaults to `null`.
  /// When `null`, [_resolve] returns each statement unchanged. Only [_resolve]
  /// reads it; document operations never consult it.
  /// {@endtemplate}
  final PlaceholderReplacer? _placeholders;

  /// {@template jetleaf_data_migration_operations_client_migration_operations_constructor}
  /// Creates operations over a client with optional placeholder expansion.
  ///
  /// It only stores its arguments: no connection is opened and no statement is
  /// executed. The constructor is `const`, so an instance can be created in a
  /// constant context when both arguments are constant.
  ///
  /// ### Parameters
  /// - [_client]: the driver client to delegate to. Required; it stays owned by
  ///   the caller.
  /// - [_placeholders]: the run's replacer. Optional; omit it when expansion is
  ///   disabled or unnecessary.
  ///
  /// ### Example
  /// ```dart
  /// final operations = ClientMigrationOperations(
  ///   client,
  ///   PlaceholderReplacer(placeholders: {'schema': 'public'}),
  /// );
  /// // With the replacer above, `CREATE TABLE ${schema}.users (...)` sent
  /// // through operations.execute expands to `CREATE TABLE public.users (...)`.
  /// ```
  ///
  /// ### See Also
  /// - [_resolve]
  /// {@endtemplate}
  const ClientMigrationOperations(this._client, [this._placeholders]);

  /// {@template jetleaf_data_migration_operations_client_migration_operations_resolve}
  /// Expands placeholders in [sql] when a replacer is configured.
  ///
  /// It is the single place expansion happens: [execute] and [query] route
  /// their statement through it, while document operations do not. When
  /// [_placeholders] is `null` the statement is returned unchanged, so the
  /// no-replacer case preserves the original text exactly.
  ///
  /// ### Parameters
  /// - [sql]: the statement about to be sent to the client.
  ///
  /// ### Returns
  /// The expanded statement, or [sql] unchanged when [_placeholders] is `null`.
  ///
  /// ### Throws
  /// Whatever [PlaceholderReplacer.replace] raises, notably a
  /// `MigrationException` for a placeholder with no explicit value, no
  /// environment property and no inline default.
  /// {@endtemplate}
  String _resolve(String sql) => _placeholders?.replace(sql) ?? sql;

  @override
  Future<void> execute(String sql, {List<Object?> parameters = const []}) async {
    await _client.execute(_resolve(sql), parameters: parameters);
  }

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) =>
      _client.query(_resolve(sql), parameters: parameters);

  @override
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document) =>
      _client.insertDocument(collection, document);

  @override
  Future<int> updateDocuments(String collection, Map<String, Object?> filter, Map<String, Object?> update) =>
      _client.updateDocuments(collection, filter, update);

  @override
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter) =>
      _client.deleteDocuments(collection, filter);

  @override
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) => _client.findDocuments(collection, filter, sort: sort, limit: limit, skip: skip);
}