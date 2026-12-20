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

/// {@template jetleaf_migration_lock_manager}
/// Serializes migration execution across application instances.
///
/// The default SQL implementation uses a table-backed lock; document stores
/// fall back to a no-op implementation, which can be replaced by a pod backed
/// by a Mongo lock collection or a distributed lock service.
/// {@endtemplate}
abstract interface class MigrationLockManager {
  /// Reflective [Class] handle for [MigrationLockManager].
  static final Class<MigrationLockManager> CLASS = Class<MigrationLockManager>(null, PackageNames.DATA);

  /// Attempts to acquire the migration lock, returning `false` if another
  /// instance holds it.
  Future<bool> acquireLock();

  /// Releases the migration lock.
  Future<void> releaseLock();

  /// Returns `true` while this instance holds the lock.
  bool isLocked();
}
