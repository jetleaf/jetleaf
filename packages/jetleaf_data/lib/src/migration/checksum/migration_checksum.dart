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

import '../core/migration.dart';

/// {@template jetleaf_migration_checksum}
/// Computes the checksum recorded in the schema history.
///
/// The checksum fingerprints an applied migration so a later run can detect
/// that it changed. The engine computes it before recording a migration, and
/// the validator compares recorded values with freshly computed ones.
///
/// The default implementation is registered as a pod, so the algorithm is
/// replaceable: it is FNV-1a 64-bit, and you can register your own (for example
/// CRC32 to stay byte-compatible with another tool's history table).
///
/// ### Contract and invariants
/// - The result is stable for an unchanged migration.
/// - It changes when the migration's checksum payload changes.
/// - Every migration in one history table must use the same algorithm, or old
///   rows will look modified.
///
/// ### See Also
/// - [FnV1aMigrationChecksum], the default.
/// - `Migration.checksumPayload`, the hashed input.
/// {@endtemplate}
abstract interface class MigrationChecksum {
  /// Reflective [Class] handle for [MigrationChecksum].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<MigrationChecksum> CLASS = Class<MigrationChecksum>(null, PackageNames.DATA);

  /// Computes the checksum of [migration].
  ///
  /// ### Parameters
  /// - [migration]: the migration to fingerprint.
  ///
  /// ### Returns
  /// A stable string form of the hash. The default FNV-1a implementation
  /// returns 16 lowercase hex characters.
  ///
  /// ### Notes
  /// The payload comes from `Migration.checksumPayload()`: a plain
  /// [Migration] contributes its id and runtime type, so SQL inside `up()` is
  /// not covered; [SqlMigration] contributes its id and its SQL statements
  /// instead of the runtime type.
  String compute(Migration migration);
}
