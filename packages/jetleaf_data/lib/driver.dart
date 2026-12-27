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

/// {@template jetleaf_data_driver_library}
/// 🔌 **Jetleaf Data Driver & Connection Pooling Library**
///
/// Low-level database connectivity contracts and pooling primitives:
/// - **Clients**: [DatabaseClient] with its [SqlCapableClient],
///   [DocumentCapableClient], [TransactionCapableClient] and
///   [CloseableClient] capabilities, plus [PooledConnection] and
///   [QueryResult] for dialect-agnostic SQL and document execution.
/// - **Pooling**: [ConnectionFactory], [ConnectionFactoryRegistry],
///   [ConnectionPool], [ConfigurableConnectionPool],
///   [DefaultConnectionPool], [PoolConfiguration],
///   [ConnectionPoolFactory] and [DefaultConnectionPoolFactory].
/// - **Mapping**: [RowMapper] and [EntityRowMapper] for reflective hydration
///   of rows and documents.
/// - **Routing**: [ReadWriteRoutingDatabaseClient], [StatementClassifier]
///   and [RoutingDecision] for read/write split decisions.
/// - **Execution**: [BatchExecutor], [RowCursor], [StatementOptions],
///   [StoredProcedureCall] and [DatabaseTemplate] for batched, cursor-based,
///   option-carrying and stored-procedure execution.
/// - **Templates and translation**: [DatabaseTemplate],
///   [DatabaseExceptionTranslator] and [DriverExceptionTranslator].
/// - **Transactions**: [Isolation], the isolation level accepted by
///   [TransactionCapableClient.setIsolationLevel], re-exported so a driver
///   can be written with a single import.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data/driver.dart';
///
/// final pool = DefaultConnectionPool(
///   clientFactory: () async => myDatabaseClient,
///   configuration: const PoolConfiguration(maxConnections: 16),
/// );
/// final conn = await pool.getConnection();
/// ```
/// {@endtemplate}
library;

export './src/driver/routing/read_write_routing_database_client.dart';
export './src/driver/routing/statement_classifier.dart';
export './src/driver/pool/abstract_connection_pool.dart';
export './src/driver/pool/connection_factory.dart';
export './src/driver/pool/connection_factory_registry.dart';
export './src/driver/pool/connection_pool.dart';
export './src/driver/pool/connection_pool_factory.dart';
export './src/driver/client/database_client.dart';
export './src/driver/template/database_exception_translator.dart';
export './src/driver/template/database_template.dart';
export './src/driver/pool/default_connection_pool.dart';
export './src/driver/mapping/entity_row_mapper.dart';
export './src/driver/client/pooled_connection.dart';
export './src/driver/client/query_result.dart';
export './src/driver/mapping/row_mapper.dart';
export './src/driver/execution/batch_executor.dart';
export './src/driver/execution/driver_exception_translator.dart' hide TranslatorRegistry;
export './src/driver/execution/row_cursor.dart' hide MaterializedRowCursor;
export './src/driver/execution/statement_options.dart';
export './src/driver/execution/tailable_query_client.dart';
export './src/driver/execution/stored_procedure_call.dart';
export './src/annotation/transactional.dart' show Isolation;