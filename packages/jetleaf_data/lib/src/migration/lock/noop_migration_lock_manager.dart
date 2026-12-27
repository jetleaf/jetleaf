import 'package:jetleaf_core/lang.dart';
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

import './migration_lock_manager.dart';

/// {@template jetleaf_data_migration_lock_noop_migration_lock_manager}
/// [MigrationLockManager] that never blocks, for single-instance or
/// document-store deployments.
///
/// [acquireLock] always succeeds and [releaseLock] only clears a local flag, so
/// there is no coordination between instances: two processes can both run
/// migrations at once. It is the default when no lock manager pod is
/// registered, and the fallback for non-SQL dialects, which have no lock table.
/// Replace it with a pod backed by a document lock collection or a distributed
/// lock service when several instances share a store.
///
/// ### Contract and invariants
/// - [acquireLock] returns `true` on every call.
/// - [isLocked] reflects only the last acquire or release on this object.
/// - No state is shared between instances.
///
/// ### Example
/// ```dart
/// final lock = NoOpMigrationLockManager();
/// await lock.acquireLock(); // always true
/// print(lock.isLocked());   // true
/// await lock.releaseLock();
/// print(lock.isLocked());   // false
/// ```
///
/// ### See Also
/// - [MigrationLockManager]
/// {@endtemplate}
final class NoOpMigrationLockManager implements MigrationLockManager {
  /// {@template jetleaf_data_migration_lock_noop_migration_lock_manager_class}
  /// Reflective [Class] handle for [NoOpMigrationLockManager].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it pairs the runtime
  /// type with the package name [PackageNames.DATA], so the pod registry can
  /// compare and look up types with `Class<T>()` instead of `dart:mirrors`.
  /// {@endtemplate}
  static final Class<NoOpMigrationLockManager> CLASS = Class<NoOpMigrationLockManager>(null, PackageNames.DATA);
  /// {@template jetleaf_data_migration_lock_noop_migration_lock_manager_locked}
  /// Whether this instance last acquired the lock without releasing it.
  ///
  /// It lives only in memory and is maintained by [acquireLock] and
  /// [releaseLock]; it is never shared with other instances, so two no-op
  /// managers can both report `true` at the same time. It starts as `false`
  /// and is never persisted.
  /// {@endtemplate}
  bool _locked = false;

  /// {@template jetleaf_data_migration_lock_noop_migration_lock_manager_constructor}
  /// Creates a lock manager that is initially unlocked.
  ///
  /// There is nothing to configure: every instance can acquire the lock, and
  /// the only state is the local [_locked] flag. The constructor is not
  /// `const` because that flag is mutable.
  ///
  /// ### Example
  /// ```dart
  /// final lock = NoOpMigrationLockManager();
  /// print(lock.isLocked()); // false
  /// ```
  /// {@endtemplate}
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