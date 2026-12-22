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

import '../../../dialect/base/database_dialect.dart';
import '../../../driver/pool/connection_factory.dart';
import '../../../driver/client/database_client.dart';
import '../../../mapping/entity_metadata_registry.dart';
import './schema_synchronizer.dart';

/// {@template jetleaf_schema_synchronizer_factory}
/// Builds the [SchemaSynchronizer] a repository context uses to align
/// `@Entity` metadata with the physical database schema.
///
/// This is the seam between the context, which knows the database resources,
/// and the synchronizer, which knows how to apply them. On startup (and again
/// after a structural change or hot reload), `DefaultRepositoryContext`
/// resolves the [DatabaseClient] or connection pool, the [DatabaseDialect] and
/// the [EntityMetadataRegistry], then asks a factory for a synchronizer bound
/// to them. Keeping construction behind this interface means an application
/// can replace the synchronizer by registering its own factory as a pod,
/// without changing the context.
///
/// When no factory pod is registered the context uses
/// `DefaultSchemaSynchronizerFactory`.
///
/// ### Contract and invariants
/// - [create] returns a synchronizer already bound to the supplied
///   [DatabaseDialect] and synchronization mode.
/// - The same synchronizer instance is retained by the context so it can run
///   [SchemaSynchronizer.dropAll] on shutdown in `create-drop` mode.
/// - Implementations do not take ownership of [create]'s client or connection
///   factory; the caller keeps responsibility for their lifecycle.
///
/// ### Notes
/// - A factory is resolved by type through [CLASS], not by pod name, so any
///   registered implementation is picked up.
/// - The synchronizer, not the factory, decides whether a dialect can execute
///   DDL; only SQL (relational) dialects can.
///
/// ### See Also
/// - [SchemaSynchronizer]
/// - `DefaultSchemaSynchronizerFactory`
/// - `AutoSchemaSynchronizer`
/// - [DdlAutoMode]
/// {@endtemplate}
abstract interface class SchemaSynchronizerFactory {
  /// {@template jetleaf_schema_synchronizer_factory_class}
  /// Reflective [Class] handle for [SchemaSynchronizerFactory].
  ///
  /// A [Class] is Jetleaf's descriptor of a Dart type: it pairs the runtime
  /// [Type] with the package that declares it. The repository context passes
  /// it to the application context's `containsType` and `get` lookups to find
  /// a registered factory by type rather than by a string pod name, falling
  /// back to `DefaultSchemaSynchronizerFactory` when the lookup fails.
  ///
  /// ### See Also
  /// - [SchemaSynchronizerFactory]
  /// - `DefaultSchemaSynchronizerFactory`
  /// {@endtemplate}
  static final Class<SchemaSynchronizerFactory> CLASS =
      Class<SchemaSynchronizerFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_schema_synchronizer_factory_create}
  /// Creates the [SchemaSynchronizer] that applies schema changes for one
  /// repository context.
  ///
  /// The context calls this once while starting, passing the resources it
  /// already resolved from the application context. The returned synchronizer
  /// is bound to those resources for its lifetime and is kept by the context
  /// so that `create-drop` mode can drop the tables again on shutdown.
  ///
  /// ### Parameters
  /// - [client]: a direct database client. The returned synchronizer needs
  ///   either this or [connectionFactory]; when both are supplied the client
  ///   is used directly.
  /// - [connectionFactory]: a pool to lease a connection from when [client] is
  ///   null. The lease is returned to the pool after each sync pass.
  /// - [dialect]: the target dialect, used to render DDL and introspection
  ///   queries. Only SQL (relational) dialects execute DDL.
  /// - [metadataRegistry]: the source of entity metadata for each entity
  ///   type. Implementations fall back to the shared default registry when
  ///   this is `null`.
  /// - [mode]: what the synchronizer is allowed to do. Defaults to
  ///   [DdlAutoMode.update].
  ///
  /// ### Returns
  /// A synchronizer configured with the supplied resources.
  ///
  /// ### Throws
  /// Implementations may reject a call where both [client] and
  /// [connectionFactory] are null, because there is nothing to run DDL
  /// against. `DefaultSchemaSynchronizerFactory` builds an
  /// `AutoSchemaSynchronizer`, which asserts that one of them is present.
  ///
  /// ### See Also
  /// - [SchemaSynchronizer.synchronize]
  /// - `AutoSchemaSynchronizer`
  /// {@endtemplate}
  SchemaSynchronizer create({
    DatabaseClient? client,
    ConnectionFactory? connectionFactory,
    required DatabaseDialect dialect,
    EntityMetadataRegistry? metadataRegistry,
    DdlAutoMode mode = DdlAutoMode.update,
  });
}
