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

/// 🗄 **JetLeaf Data Library**
///
/// Provides enterprise-grade repository, query derivation, entity mapping,
/// transaction management, connection pooling, and schema migration
/// abstractions for JetLeaf applications.
///
/// ### Strict Dialect & Engine Isolation
/// The core `package:jetleaf_data/jetleaf_data.dart` library exports only
/// engine-agnostic abstractions ([DatabaseDialect], [SqlDialect],
/// [DocumentDialect], [DialectRegistry], [DatabaseClient], etc.). Concrete
/// database dialects are isolated in their own dedicated sub-libraries so
/// applications working with MongoDB never see PostgreSQL symbols and vice versa:
/// - `package:jetleaf_data/postgres.dart` — PostgreSQL dialect & type mapper
/// - `package:jetleaf_data/mysql.dart` — MySQL / MariaDB dialect & type mapper
/// - `package:jetleaf_data/sqlite.dart` — SQLite dialect & type mapper
/// - `package:jetleaf_data/mongo.dart` — MongoDB dialect & BSON type mapper
/// - `package:jetleaf_data/sql.dart` — SQL-specific dialect contracts
/// - `package:jetleaf_data/document.dart` — Document-specific dialect contracts
///
/// © 2025 Hapnium & JetLeaf Contributors
library;

// =========================================================================
// Annotations
// =========================================================================
export './annotation.dart';

// =========================================================================
// Exceptions
// =========================================================================
export './src/exception/data_access_exception.dart';
export './src/exception/constraint_exception.dart';
export './src/exception/concurrency_exception.dart';
export './src/exception/result_exception.dart';
export './src/exception/resource_exception.dart';
export './src/exception/transaction_exception.dart';
export './src/exception/mapping_exception.dart';
export './src/exception/migration_exception.dart';

// =========================================================================
// Core repository infrastructure & events
// =========================================================================
export './src/core/configuration/configuration.dart';
export './src/core/context/default_repository_context.dart';
export './src/core/context/repository_context.dart';
export './src/core/context/repository_context_dependencies.dart';
export './src/core/context/repository_context_participant.dart';
export './src/core/definition/repository_type_resolver.dart';
export './src/core/definition/repository_method_definition.dart';
export './src/core/interceptor/repository_method_interceptor.dart';
export './src/core/zone/zone_repository_invocation_holder.dart';

export './src/cache/caching_database_client.dart';
export './src/cache/repository_cache.dart';
export './src/cache/repository_cache_manager.dart';
export './src/callback/default_entity_callbacks.dart';
export './src/callback/domain/domain_events_publisher.dart';
export './src/callback/entity_callbacks.dart';
export './src/event/repository_event.dart';

// =========================================================================
// Paging & sorting
// =========================================================================
export './paging.dart';
export './geo.dart';

// =========================================================================
// Repository contracts & runtime
// =========================================================================
export './repository.dart' hide Repository;

// =========================================================================
// Query derivation engine
// =========================================================================
export './query.dart';

// =========================================================================
// Entity mapping & type conversion
// =========================================================================
export './mapping.dart';
export './src/id_generation/identifier_generator.dart';
export './persistence.dart';
export './src/value_generation/value_generator.dart';

// =========================================================================
// Engine-agnostic dialect contracts (concrete engines live in sub-libraries:
// postgres.dart, mysql.dart, sqlite.dart, mongo.dart)
// =========================================================================
export './src/dialect/base/database_dialect.dart';
export './src/dialect/base/type_mapper.dart';
export './src/dialect/registry/default_dialect_registry.dart';
export './src/dialect/registry/dialect_registry.dart';
export './src/dialect/base/document_dialect.dart';
export './src/dialect/base/document_type_mapper.dart';
export './src/dialect/base/sql_dialect.dart';
export './src/dialect/base/sql_type_mapper.dart';

// =========================================================================
// Driver & connection pooling
// =========================================================================
export './driver.dart';

// =========================================================================
// Transaction management
// =========================================================================
export './transaction.dart';

// =========================================================================
// Schema migration
// =========================================================================
export './migration.dart';

// =========================================================================
// Auto-configuration & customizers
// =========================================================================
export './src/core/configuration/data_configurer.dart';
export './src/core/configuration/transaction_manager_binder.dart';
export './src/data_auto_configuration.dart';
export './tenancy.dart';