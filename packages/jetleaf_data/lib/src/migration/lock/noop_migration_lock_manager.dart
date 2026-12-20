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

import 'migration_lock_manager.dart';

/// {@template jetleaf_noop_migration_lock_manager}
/// [MigrationLockManager] that never blocks, for single-instance or
/// document-store deployments.
/// {@endtemplate}
final class NoOpMigrationLockManager implements MigrationLockManager {
  /// Reflective [Class] handle for [NoOpMigrationLockManager].
  static final Class<NoOpMigrationLockManager> CLASS = Class<NoOpMigrationLockManager>(null, PackageNames.DATA);
  bool _locked = false;

  /// {@macro jetleaf_noop_migration_lock_manager}
  NoOpMigrationLockManager();

  @override
  Future<bool> acquireLock() async {
    _locked = true;
    return true;
  }

  @override
  Future<void> releaseLock() async {
    _locked = false;
  }

  @override
  bool isLocked() => _locked;
}
