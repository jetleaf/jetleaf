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

/// {@template jetleaf_mongo_driver_mongo_library}
/// 🍃 **Jetleaf MongoDB Driver**
///
/// The MongoDB-specific surface of the driver: connection settings, the
/// `mongo_dart`-backed [MongoDatabaseClient] and the connection and pool
/// factories that build it.
///
/// ### Exported groups
/// - Connection settings - [MongoConnectionConfig].
/// - The client - [MongoDatabaseClient], a `DatabaseClient` that supports
///   document operations and rejects SQL.
/// - Connection lifecycle - [MongoConnectionFactory] and
///   [MongoConnectionPoolFactory].
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_mongo_driver/mongo.dart';
///
/// final config = MongoConnectionConfig(
///   uri: 'mongodb://localhost:27017',
///   databaseName: 'shop',
/// );
/// final factory = MongoConnectionFactory(config);
/// final connection = await factory.getConnection();
/// await connection.insertDocument('users', {'name': 'Ada'});
/// await connection.close();
/// ```
///
/// ### See Also
/// - `package:jetleaf_data_mongo_driver/jetleaf_data_mongo_driver.dart`,
///   which adds the dialect contributor and auto-configuration.
/// {@endtemplate}
library;

export './src/mongo_connection_config.dart';
export './src/mongo_connection_factory.dart';
export './src/mongo_connection_pool_factory.dart';
export './src/mongo_database_client.dart';
