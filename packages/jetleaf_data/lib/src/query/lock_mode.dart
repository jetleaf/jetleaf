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

/// {@template jetleaf_lock_mode_type}
/// The kind of lock a repository query acquires on the rows it reads.
///
/// It is carried by the `@Lock`
/// annotation. A dialect or executor translates it into the engine's own
/// locking clause (`FOR UPDATE`, `FOR SHARE`, an optimistic version check, ...).
///
/// Not every engine supports every mode. A dialect that cannot express one
/// must reject it loudly rather than run the query unlocked.
///
/// ### Families
/// - [read] is a shared lock: other transactions may still read the rows.
/// - [write], [pessimisticRead], [pessimisticWrite] and
///   [pessimisticForceIncrement] are pessimistic: they block conflicting
///   writers (and sometimes readers) until the transaction ends.
/// - [optimistic] relies on a version column instead of a database lock and is
///   checked on flush.
///
/// ### See Also
/// - `Lock` annotation
/// {@endtemplate}
enum LockModeType {
  /// {@template jetleaf_query_lock_mode_read}
  /// Shared read lock (`FOR SHARE` on engines that support it).
  ///
  /// It prevents writers from modifying the row while the transaction holds
  /// it, but allows other readers.
  ///
  /// It classifies as pessimistic ([isPessimistic]) but not exclusive
  /// ([isExclusive]), so the dialect emits a shared-lock clause rather than
  /// `FOR UPDATE`.
  /// {@endtemplate}
  read,

  /// {@template jetleaf_query_lock_mode_write}
  /// Exclusive write lock (`FOR UPDATE`).
  ///
  /// It is the common pessimistic mode: other transactions cannot read or
  /// write the locked rows.
  ///
  /// It is both pessimistic ([isPessimistic]) and exclusive ([isExclusive]),
  /// so an executor emits an exclusive locking clause for it.
  /// {@endtemplate}
  write,

  /// {@template jetleaf_query_lock_mode_optimistic}
  /// Optimistic lock, checked against the entity's version column.
  ///
  /// No database lock is taken. A concurrent modification is detected when
  /// the version no longer matches, usually raising an
  /// `OptimisticLockException` on flush.
  ///
  /// It is the only mode for which [isOptimistic] is true and the only mode
  /// that is neither pessimistic nor exclusive. The entity needs a
  /// `@DataVersion` column for the check to work.
  /// {@endtemplate}
  optimistic,

  /// {@template jetleaf_query_lock_mode_pessimistic_read}
  /// Pessimistic shared lock (`FOR SHARE` / `LOCK IN SHARE MODE`).
  ///
  /// Like [read], but named after the pessimistic family; engines that
  /// distinguish the two map them to their shared-lock syntax.
  ///
  /// It is pessimistic ([isPessimistic]) and not exclusive ([isExclusive]).
  /// {@endtemplate}
  pessimisticRead,

  /// {@template jetleaf_query_lock_mode_pessimistic_write}
  /// Pessimistic exclusive lock (`FOR UPDATE`).
  ///
  /// The rows are locked for writing until the transaction completes.
  ///
  /// It is pessimistic ([isPessimistic]) and exclusive ([isExclusive]); it
  /// differs from [pessimisticForceIncrement] in that it does not bump the
  /// version column by itself.
  /// {@endtemplate}
  pessimisticWrite,

  /// {@template jetleaf_query_lock_mode_pessimistic_force_increment}
  /// Pessimistic exclusive lock that always increments the version column.
  ///
  /// Unlike [pessimisticWrite], it forces a version bump even when the
  /// statement itself changes nothing, so concurrent optimistic readers
  /// notice the lock.
  ///
  /// It is pessimistic ([isPessimistic]) and exclusive ([isExclusive]).
  /// {@endtemplate}
  pessimisticForceIncrement;

  /// {@template jetleaf_query_lock_mode_is_pessimistic}
  /// Returns `true` for the pessimistic modes ([read], [write],
  /// [pessimisticRead], [pessimisticWrite], [pessimisticForceIncrement]).
  ///
  /// The result tells an executor whether it must emit a database locking
  /// clause; [optimistic] is the only mode that does not.
  ///
  /// ### Returns
  /// `true` for every mode except [optimistic].
  /// {@endtemplate}
  bool isPessimistic() =>
      this == read ||
      this == write ||
      this == pessimisticRead ||
      this == pessimisticWrite ||
      this == pessimisticForceIncrement;

  /// {@template jetleaf_query_lock_mode_is_optimistic}
  /// Returns `true` for [optimistic].
  ///
  /// An optimistic lock needs a `@DataVersion` column on the entity and is
  /// checked in memory, not by the database.
  ///
  /// ### Returns
  /// `true` only for [optimistic]; it is the complement of
  /// [isPessimistic].
  /// {@endtemplate}
  bool isOptimistic() => this == optimistic;

  /// {@template jetleaf_query_lock_mode_is_exclusive}
  /// Returns `true` for the modes that request an exclusive (write) lock:
  /// [write], [pessimisticWrite] and [pessimisticForceIncrement].
  ///
  /// Shared modes ([read], [pessimisticRead]) and [optimistic] return
  /// `false`.
  ///
  /// ### Returns
  /// `true` for [write], [pessimisticWrite] and [pessimisticForceIncrement].
  /// {@endtemplate}
  bool isExclusive() =>
      this == write || this == pessimisticWrite || this == pessimisticForceIncrement;
}
