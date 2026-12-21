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

/// {@template jetleaf_entity_state}
/// Lifecycle state of an entity within a persistence context.
///
/// | State | Meaning |
/// | --- | --- |
/// | [pending] | Registered for insert, not yet written. |
/// | [managed] | Loaded or saved and tracked by the context. |
/// | [detached] | Known but no longer tracked. |
/// | [removed] | Scheduled for deletion. |
/// {@endtemplate}
enum EntityState {
  /// {@template jetleaf_entity_state_pending}
  /// Registered for insert but not yet written to the database.
  ///
  /// A new entity enters this state when the repository registers a save and
  /// its identifier is not yet known. After the insert succeeds the context
  /// calls `markInserted`, which promotes it to [managed] and captures its
  /// snapshot. Pending entities are returned by `getPendingInserts` and are
  /// flushed before dirty checks.
  ///
  /// ### See Also
  /// - [managed]
  /// - [isPersistent]
  /// {@endtemplate}
  pending,

  /// {@template jetleaf_entity_state_managed}
  /// Loaded or saved and tracked by the context.
  ///
  /// This is the normal working state: the entity has an entry, an identity
  /// map key when its identifier is known, and a snapshot used for dirty
  /// checking. Managed entities are the only ones whose changes a flush
  /// considers.
  ///
  /// ### See Also
  /// - [detached]
  /// - [isPersistent]
  /// {@endtemplate}
  managed,

  /// {@template jetleaf_entity_state_detached}
  /// Known to the context but no longer tracked.
  ///
  /// Detaching removes the entry and identity map key while leaving the object
  /// itself usable. `getState` reports this value for any entity the context
  /// has never seen, so callers can treat "unknown" and "detached" the same
  /// way.
  ///
  /// ### See Also
  /// - [managed]
  /// {@endtemplate}
  detached,

  /// {@template jetleaf_entity_state_removed}
  /// Scheduled for deletion.
  ///
  /// A managed entity moves here when the repository registers a delete. It is
  /// returned by `getRemovedEntities` and deleted during the flush; a later
  /// save of the same instance promotes it back to [managed].
  ///
  /// ### See Also
  /// - [managed]
  /// - [isPersistent]
  /// {@endtemplate}
  removed;

  /// {@template jetleaf_entity_state_is_persistent}
  /// Returns `true` for [managed] and [removed].
  ///
  /// "Persistent" here means the entity has a row (or will have one deleted),
  /// as opposed to [pending], which still needs an insert, and [detached],
  /// which the context no longer tracks. The check is used to decide whether an
  /// entity can be updated or deleted directly.
  ///
  /// ### Returns
  /// `true` when this is [managed] or [removed]; `false` for [pending] and
  /// [detached].
  ///
  /// ### See Also
  /// - [EntityState]
  /// {@endtemplate}
  bool isPersistent() => this == managed || this == removed;
}
