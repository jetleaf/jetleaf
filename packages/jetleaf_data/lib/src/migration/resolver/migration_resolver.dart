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
import '../core/migration_models.dart';
import '../configuration/migration_properties.dart';

/// {@template jetleaf_migration_resolver}
/// Orders, filters, and reconciles available migrations against the recorded
/// schema history.
///
/// The default implementation applies target/cherry-pick filtering,
/// out-of-order rules, baseline suppression, and repeatable checksum
/// semantics. Replace the pod to customize resolution.
/// {@endtemplate}
abstract interface class MigrationResolver {
  /// Reflective [Class] handle for [MigrationResolver].
  static final Class<MigrationResolver> CLASS = Class<MigrationResolver>(null, PackageNames.DATA);

  /// Resolves [available] against [applied] using [properties].
  ///
  /// Returns the migrations in execution order. Applied migrations are kept
  /// in the result so callers can validate them; use `MigrationInfo.state`
  /// to distinguish pending from applied entries.
  List<Migration> resolve(
    List<Migration> available, {
    required List<AppliedMigration> applied,
    required MigrationProperties properties,
  });
}
