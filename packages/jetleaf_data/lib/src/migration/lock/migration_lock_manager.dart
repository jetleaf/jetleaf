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

import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_data_migration_lock_migration_lock_manager}
/// Serializes migration execution across application instances.
///
/// A migration run mutates the shared schema history and the schema itself, so
/// two instances must never apply migrations at the same time. The migration
/// engine acquires the lock before it touches either, retries while it is held
/// elsewhere, and releases it in a `finally` block afterwards. When acquisition
/// never succeeds, the run is aborted rather than executed in parallel.
///
/// How far the exclusion reaches depends on the implementation:
/// - A no-op implementation never blocks; it is the default and suits a single
///   instance.
/// - A table-backed implementation inserts a row in a shared SQL table, so
///   every instance that points at the same database and lock name competes
///   for the same lock, across processes and hosts.
///
/// A custom implementation can be registered as a pod, for example one backed
/// by a document lock collection or a distributed lock service. The migration
/// configuration resolves it through [CLASS] and falls back to the defaults
/// above when nothing is registered.
///
/// ### Contract and invariants
/// - [acquireLock] is called before any migration is applied.
/// - [releaseLock] is called from a `finally` block, so a failed run still
///   frees the lock.
/// - [isLocked] reports what this instance knows locally; it does not probe the
///   shared store.
/// - A `false` result from [acquireLock] is not an error by itself: the caller
///   decides whether to retry or to give up.
///
/// ### Example
/// ```dart
/// Future<bool> runMigrations(MigrationLockManager lock) async {
///   if (!await lock.acquireLock()) return false;
///   try {
///     // apply pending migrations
///     return true;
///   } finally {
///     await lock.releaseLock();
///   }
/// }
/// ```
///
/// ### See Also
/// - [acquireLock]
/// - [releaseLock]
/// - [isLocked]
/// {@endtemplate}
abstract interface class MigrationLockManager {
  /// {@template jetleaf_data_migration_lock_migration_lock_manager_class}
  /// Reflective [Class] handle for [MigrationLockManager].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: instead of reaching
  /// for `dart:mirrors`, it pairs the runtime type with the package name
  /// [PackageNames.DATA]. Migration configuration looks the lock manager up by
  /// this handle, so a pod registered for the interface is found without the
  /// caller importing a concrete implementation.
  ///
  /// It is `static final`, not `const`, because the descriptor is created once
  /// on first access and shared from then on.
  /// {@endtemplate}
  static final Class<MigrationLockManager> CLASS = Class<MigrationLockManager>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_lock_migration_lock_manager_acquire_lock}
  /// Attempts to take the migration lock for this instance.
  ///
  /// The migration engine calls it before applying any migration and retries
  /// while it returns `false`, with a short delay between attempts, until the
  /// configured retry count is exhausted. At that point the run is aborted.
  ///
  /// ### Returns
  /// `true` when this instance now holds the lock (including when it already
  /// held it), and `false` when another instance holds it. A `false` result
  /// means the caller must not run the migrations.
  ///
  /// ### Behavior
  /// The future completes only after the shared lock state has been written,
  /// so awaiting it is what makes the lock effective. Implementations own the
  /// details: the no-op one always succeeds, while the table-backed one inserts
  /// a row and may reclaim a stale one.
  ///
  /// ### Contract and invariants
  /// - A `true` result must be paired with a later [releaseLock].
  /// - Calling it while this instance already holds the lock must succeed
  ///   without acquiring a second lock.
  /// {@endtemplate}
  Future<bool> acquireLock();

  /// {@template jetleaf_data_migration_lock_migration_lock_manager_release_lock}
  /// Releases the migration lock held by this instance.
  ///
  /// The engine calls it from a `finally` block after a run, so it executes
  /// whether the migrations succeeded, failed or were skipped.
  ///
  /// ### Behavior
  /// Calling it when the lock is not held is safe and does nothing.
  /// Implementations clear their local state after or while deleting the
  /// shared lock, so [isLocked] turns `false` once the future completes.
  ///
  /// ### Contract and invariants
  /// It is idempotent: releasing twice must not throw, and the second release
  /// must not free a lock that another instance has taken in the meantime.
  /// {@endtemplate}
  Future<void> releaseLock();

  /// {@template jetleaf_data_migration_lock_migration_lock_manager_is_locked}
  /// Returns `true` while this instance holds the lock.
  ///
  /// ### Returns
  /// The local flag maintained by [acquireLock] and [releaseLock]. It never
  /// queries the shared store, so it cannot report whether another instance
  /// holds the lock: `true` only means this instance acquired it and has not
  /// released it yet.
  ///
  /// ### Notes
  /// It is a cheap, synchronous check for diagnostics and assertions. Do not
  /// use it to decide whether a migration may start; call [acquireLock]
  /// instead, which is the authoritative check.
  /// {@endtemplate}
  bool isLocked();
}