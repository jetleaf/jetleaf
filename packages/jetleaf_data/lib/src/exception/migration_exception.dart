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

/// {@template jetleaf_migration_exception}
/// A schema migration failed validation, checksum verification or execution.
///
/// It is the common failure type of the migration subsystem: parsing, history,
/// locking, generation and per-migration execution all report through it, often
/// wrapping the original error as the cause.
///
/// ### Handling
/// Read the message and cause, fix the migration (or the schema), and rerun.
/// A failed row may need `repair` before migrations can proceed.
/// {@endtemplate}
class MigrationException extends DataAccessException {
  /// {@template jetleaf_migration_exception_constructor}
  /// Creates a migration exception.
  ///
  /// ### Parameters
  /// - [message]: what went wrong.
  /// - [cause]: the underlying error, if any.
  /// {@endtemplate}
  MigrationException(super.message, [super.cause]);
}
