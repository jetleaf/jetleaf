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
import 'package:mongo_dart/mongo_dart.dart';

import './mongo_connection_config.dart';
import './mongo_database_client.dart';
import './mongo_exception_translator.dart';

/// {@template jetleaf_mongo_driver_connection_factory}
/// [ConnectionFactory] that opens MongoDB connections from a
/// [MongoConnectionConfig].
///
/// Each [getConnection] call creates a fresh `mongo_dart` `Db` from
/// [MongoConnectionConfig.resolveUri], opens it and wraps it in a
/// [MongoDatabaseClient]. The returned [PooledConnection] closes that physical
/// database when its lease is closed, so a bare factory never leaks sockets.
/// When the factory is used as the source of a `ConnectionPool`, the pool calls
/// the client factory instead and owns reuse; the factory's
/// [getMaxConnections] reports the configured pool size either way.
///
/// Errors raised while opening or closing are translated to the Jetleaf Data
/// exception hierarchy; they are never leaked as raw `mongo_dart` errors.
///
/// ### Contract and invariants
/// - Every lease returned by [getConnection] must be closed by the caller.
/// - After [close], [getConnection] fails with
///   [CannotGetDatabaseConnectionException].
/// - The factory does not track leases it handed out; closing it does not
///   close them.
///
/// ### Usage Example
/// ```dart
/// final factory = MongoConnectionFactory(
///   MongoConnectionConfig(uri: 'mongodb://localhost:27017', databaseName: 'shop'),
/// );
/// final connection = await factory.getConnection();
/// try {
///   await connection.insertDocument('users', {'name': 'Ada'});
/// } finally {
///   await connection.close();
/// }
/// ```
///
/// ### See Also
/// - [MongoConnectionConfig]
/// - [MongoDatabaseClient]
/// - [ConnectionFactory]
/// {@endtemplate}
final class MongoConnectionFactory implements ConnectionFactory {
  /// {@template jetleaf_mongo_driver_connection_factory_class}
  /// Reflective [Class] handle for [MongoConnectionFactory].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor, carrying
  /// [PackageNames.DATA] so the container and reflection utilities can find
  /// the type by name.
  /// {@endtemplate}
  static final Class<MongoConnectionFactory> CLASS = Class<MongoConnectionFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_mongo_driver_connection_factory_config}
  /// Settings used for every connection this factory opens.
  ///
  /// The same value supplies the URI, the pool-size ceiling and the checkout
  /// timeout. It is immutable, so changing the settings means creating a new
  /// factory.
  /// {@endtemplate}
  final MongoConnectionConfig _config;

  /// {@template jetleaf_mongo_driver_connection_factory_translator}
  /// Translates driver errors raised while opening or closing connections.
  ///
  /// Defaults to a [MongoExceptionTranslator]; applications may inject their
  /// own [DatabaseExceptionTranslator].
  /// {@endtemplate}
  final DatabaseExceptionTranslator _translator;

  /// {@template jetleaf_mongo_driver_connection_factory_closed}
  /// Whether [close] has run.
  ///
  /// Once `true`, [getConnection] fails immediately instead of opening a new
  /// socket.
  /// {@endtemplate}
  bool _closed = false;

  /// {@template jetleaf_mongo_driver_connection_factory_constructor}
  /// Creates a factory for [config].
  ///
  /// ### Parameters
  /// - [config]: connection settings, never `null`.
  /// - [translator]: optional error translator; a `MongoExceptionTranslator`
  ///   is used when omitted.
  /// {@endtemplate}
  MongoConnectionFactory(
    MongoConnectionConfig config, {
    DatabaseExceptionTranslator? translator,
  })  : _config = config,
        _translator = translator ?? const MongoExceptionTranslator();

  @override
  Future<PooledConnection> getConnection() async {
    if (_closed) {
      throw CannotGetDatabaseConnectionException('MongoConnectionFactory has been closed and cannot open new connections');
    }

    try {
      final database = await Db.create(_config.resolveUri());
      await database.open();
      final client = MongoDatabaseClient(database, translator: _translator);

      return PooledConnection(
        client,
        onClose: (connection, _) => _closeLease(connection),
      );
    } on RuntimeException {
      rethrow;
    } on Object catch (error, stackTrace) {
      Error.throwWithStackTrace(
        _translator.translate(error, sql: 'open MongoDB connection'),
        stackTrace,
      );
    }
  }

  /// {@template jetleaf_mongo_driver_connection_factory_close_lease}
  /// Closes the physical database behind a returned lease.
  ///
  /// [PooledConnection.close] deliberately does not close its delegate; it
  /// invokes this callback instead. Closing the delegate here is what makes a
  /// bare factory safe: the socket is released when the caller finishes.
  ///
  /// ### Parameters
  /// - [connection]: the lease being returned.
  ///
  /// ### Throws
  /// A translated [DataAccessException] when the driver fails to close.
  /// {@endtemplate}
  Future<void> _closeLease(PooledConnection connection) async {
    try {
      await connection.getDelegate().close();
    } on RuntimeException {
      rethrow;
    } on Object catch (error, stackTrace) {
      Error.throwWithStackTrace(
        _translator.translate(error, sql: 'close MongoDB connection'),
        stackTrace,
      );
    }
  }

  @override
  Future<void> close() async {
    _closed = true;
  }

  @override
  int? getMaxConnections() => _config.getPoolSize();
}
