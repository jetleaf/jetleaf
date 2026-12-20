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

import '../snapshot/schema_snapshot.dart';

/// {@template jetleaf_schema_change_kind}
/// Classification of one structural difference between two schema snapshots.
///
/// A schema differ assigns one kind to every [SchemaChange] it emits. The kind
/// tells a migration script writer which statement to render and tells the
/// caller whether the change can lose data. Values are grouped by the object
/// they affect:
/// - tables: [createTable], [dropTable];
/// - columns: [addColumn], [dropColumn], [alterColumn];
/// - indexes: [addIndex], [dropIndex].
///
/// A modification is never a kind of its own: a changed column is
/// [alterColumn], while a changed index is split into [dropIndex] followed by
/// [addIndex].
///
/// ### See Also
/// - [SchemaChange]
/// - [SchemaDiff]
/// - [SchemaChangeKind.isDestructive]
/// {@endtemplate}
enum SchemaChangeKind {
  /// {@template jetleaf_schema_change_kind_create_table}
  /// A table present only in the new snapshot.
  ///
  /// The differ emits it before any column or index change on that table,
  /// because the table must exist first. A writer usually expands it into the
  /// table's `CREATE TABLE` plus its indexes when entity metadata is available.
  ///
  /// It is additive: [isDestructive] returns `false`.
  /// {@endtemplate}
  createTable,

  /// {@template jetleaf_schema_change_kind_drop_table}
  /// A table present only in the previous snapshot.
  ///
  /// The differ emits it after every other change, so dependent objects are
  /// removed first. The change carries only the table name; the table's columns
  /// and indexes are not reported separately.
  ///
  /// It is destructive: [isDestructive] returns `true`.
  /// {@endtemplate}
  dropTable,

  /// {@template jetleaf_schema_change_kind_add_column}
  /// A column present only in the new snapshot.
  ///
  /// Carries the new [SchemaColumn] as the change's current column
  /// ([SchemaChange.getCurrentColumn]); the previous column is `null`. The
  /// differ emits it after the table exists.
  ///
  /// It is additive: [isDestructive] returns `false`.
  /// {@endtemplate}
  addColumn,

  /// {@template jetleaf_schema_change_kind_drop_column}
  /// A column present only in the previous snapshot.
  ///
  /// Carries the old [SchemaColumn] as the change's previous column
  /// ([SchemaChange.getPreviousColumn]); the current column is `null`. The
  /// differ emits it after index changes, so an index on the column is dropped
  /// first.
  ///
  /// It is destructive: [isDestructive] returns `true`.
  /// {@endtemplate}
  dropColumn,

  /// {@template jetleaf_schema_change_kind_alter_column}
  /// A column whose definition changed between the snapshots.
  ///
  /// Carries both the previous and the current [SchemaColumn], so a writer can
  /// compare type, nullability, uniqueness and default value side by side.
  /// Equality of [SchemaColumn] includes the default value, so a default-only
  /// change is also an alteration. The change is emitted only when the two
  /// columns are not equal.
  ///
  /// It is destructive: [isDestructive] returns `true`, because narrowing a
  /// type or adding a `NOT NULL` constraint can discard or reject existing
  /// values.
  /// {@endtemplate}
  alterColumn,

  /// {@template jetleaf_schema_change_kind_add_index}
  /// An index present only in the new snapshot.
  ///
  /// Carries the new [SchemaIndex] as the change's current index
  /// ([SchemaChange.getCurrentIndex]); the previous index is `null`. The differ
  /// emits it before index removals and column removals.
  ///
  /// It is additive: [isDestructive] returns `false`.
  /// {@endtemplate}
  addIndex,

  /// {@template jetleaf_schema_change_kind_drop_index}
  /// An index present only in the previous snapshot.
  ///
  /// Carries the old [SchemaIndex] as the change's previous index
  /// ([SchemaChange.getPreviousIndex]); the current index is `null`. A changed
  /// index is reported as a pair of changes, one [dropIndex] and one
  /// [addIndex], never as a single modification.
  ///
  /// It is destructive: [isDestructive] returns `true`.
  /// {@endtemplate}
  dropIndex;

  /// {@template jetleaf_schema_change_kind_is_destructive}
  /// Returns `true` for changes that can lose data.
  ///
  /// Used to gate a confirmation prompt, a dry run or a `--force` check before
  /// a migration is applied. [SchemaDiff.hasDestructiveChanges] aggregates it
  /// over a whole diff.
  ///
  /// ### Returns
  /// `true` for [dropTable], [dropColumn], [alterColumn] and [dropIndex];
  /// `false` for the additive kinds [createTable], [addColumn] and [addIndex].
  ///
  /// ### Behavior
  /// [alterColumn] is treated as destructive because narrowing a type or
  /// adding a `NOT NULL` constraint can discard or reject existing values.
  /// Callers that only want to warn about removals must still inspect the
  /// change rather than relying on the kind alone.
  /// {@endtemplate}
  bool isDestructive() =>
      this == dropTable || this == dropColumn || this == alterColumn || this == dropIndex;
}

/// {@template jetleaf_schema_change}
/// One structural difference between two [SchemaSnapshot]s.
///
/// A change is the unit a schema differ emits and a migration script writer
/// consumes. It records the [SchemaChangeKind], the table it belongs to, and the
/// snapshot objects involved: the previous and current column for column
/// changes, or the previous and current index for index changes. Table-level
/// changes carry only the table name.
///
/// The snapshot fields are optional because a single change can describe an
/// addition (only the current side), a removal (only the previous side) or an
/// alteration (both sides). Which fields are populated is decided by the kind.
///
/// ### Contract and invariants
/// - [getPreviousColumn] is set for removals and alterations;
///   [getCurrentColumn] is set for additions and alterations.
/// - [getPreviousIndex] is set for removed indexes; [getCurrentIndex] is set
///   for added indexes.
/// - An altered index is represented as two changes, a
///   [SchemaChangeKind.dropIndex] and a [SchemaChangeKind.addIndex], never as a
///   single change.
/// - Equality compares the kind, the table and all four snapshot fields, so
///   two changes with the same kind and table but different columns differ.
///
/// ### See Also
/// - [SchemaChangeKind]
/// - [SchemaDiff]
/// {@endtemplate}
final class SchemaChange with EqualsAndHashCode {
  /// {@template jetleaf_schema_change_class}
  /// Reflective [Class] handle for [SchemaChange].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor, pairing the Dart type
  /// with its owning package. It is used for type-token lookups and equality
  /// without `dart:mirrors`, and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<SchemaChange> CLASS = Class<SchemaChange>(null, PackageNames.DATA);

  /// {@template jetleaf_schema_change_kind_field}
  /// The operation represented by this change.
  ///
  /// Read back through [getKind]. It decides which snapshot fields are
  /// meaningful and how a writer renders the change.
  /// {@endtemplate}
  final SchemaChangeKind _kind;

  /// {@template jetleaf_schema_change_table_field}
  /// The physical table name, already resolved from the snapshot.
  ///
  /// It keeps the casing recorded in the snapshot's [SchemaTable.getName], and
  /// is read back through [getTable]. Writers lowercase it when matching entity
  /// metadata.
  /// {@endtemplate}
  final String _table;

  /// {@template jetleaf_schema_change_previous_column_field}
  /// The column as it existed before the change.
  ///
  /// Set for [SchemaChangeKind.dropColumn] and
  /// [SchemaChangeKind.alterColumn]; `null` for table and index changes and
  /// for additions. Read back through [getPreviousColumn].
  /// {@endtemplate}
  final SchemaColumn? _previousColumn;

  /// {@template jetleaf_schema_change_current_column_field}
  /// The column as it exists after the change.
  ///
  /// Set for [SchemaChangeKind.addColumn] and
  /// [SchemaChangeKind.alterColumn]; `null` for table and index changes and
  /// for removals. Read back through [getCurrentColumn].
  /// {@endtemplate}
  final SchemaColumn? _currentColumn;

  /// {@template jetleaf_schema_change_previous_index_field}
  /// The index as it existed before the change.
  ///
  /// Set for [SchemaChangeKind.dropIndex]; `null` for table and column changes
  /// and for added indexes. Read back through [getPreviousIndex].
  /// {@endtemplate}
  final SchemaIndex? _previousIndex;

  /// {@template jetleaf_schema_change_current_index_field}
  /// The index as it exists after the change.
  ///
  /// Set for [SchemaChangeKind.addIndex]; `null` for table and column changes
  /// and for removed indexes. Read back through [getCurrentIndex].
  /// {@endtemplate}
  final SchemaIndex? _currentIndex;

  /// {@template jetleaf_schema_change_constructor}
  /// Creates a change.
  ///
  /// The constructor performs no validation: it does not check that the
  /// snapshot fields match [kind]. The differ is expected to populate only the
  /// fields relevant to the kind, but a caller can build any combination.
  ///
  /// ### Parameters
  /// - [kind]: the operation this change represents.
  /// - [table]: the physical table name the change applies to.
  /// - [previousColumn]: the column as it existed before, for removals and
  ///   alterations.
  /// - [currentColumn]: the column as it exists after, for additions and
  ///   alterations.
  /// - [previousIndex]: the index as it existed before, for removed indexes.
  /// - [currentIndex]: the index as it exists after, for added indexes.
  ///
  /// The snapshot parameters default to `null`; only the ones relevant to
  /// [kind] are normally populated.
  /// {@endtemplate}
  ///
  /// {@macro jetleaf_schema_change}
  const SchemaChange({
    required SchemaChangeKind kind,
    required String table,
    SchemaColumn? previousColumn,
    SchemaColumn? currentColumn,
    SchemaIndex? previousIndex,
    SchemaIndex? currentIndex,
  })  : _kind = kind,
        _table = table,
        _previousColumn = previousColumn,
        _currentColumn = currentColumn,
        _previousIndex = previousIndex,
        _currentIndex = currentIndex;

  /// {@template jetleaf_schema_change_get_kind}
  /// Returns the kind of change.
  ///
  /// This is the primary dispatch value: a writer switches on it to choose the
  /// statement builder, and [SchemaDiff.ofKind] filters on it.
  ///
  /// ### Returns
  /// The operation recorded at construction.
  /// {@endtemplate}
  SchemaChangeKind getKind() => _kind;

  /// {@template jetleaf_schema_change_get_table}
  /// Returns the physical table name.
  ///
  /// ### Returns
  /// The table name as stored in the snapshot, preserving its casing.
  /// Matching against entity metadata is case-insensitive, so callers normally
  /// lowercase it first (as `DefaultMigrationScriptWriter` does).
  /// {@endtemplate}
  String getTable() => _table;

  /// {@template jetleaf_schema_change_get_previous_column}
  /// Returns the column as it existed before the change, if any.
  ///
  /// ### Returns
  /// The previous [SchemaColumn] for [SchemaChangeKind.dropColumn] and
  /// [SchemaChangeKind.alterColumn]; `null` otherwise.
  /// {@endtemplate}
  SchemaColumn? getPreviousColumn() => _previousColumn;

  /// {@template jetleaf_schema_change_get_current_column}
  /// Returns the column as it exists after the change, if any.
  ///
  /// ### Returns
  /// The current [SchemaColumn] for [SchemaChangeKind.addColumn] and
  /// [SchemaChangeKind.alterColumn]; `null` otherwise.
  /// {@endtemplate}
  SchemaColumn? getCurrentColumn() => _currentColumn;

  /// {@template jetleaf_schema_change_get_previous_index}
  /// Returns the index as it existed before the change, if any.
  ///
  /// ### Returns
  /// The previous [SchemaIndex] for [SchemaChangeKind.dropIndex]; `null`
  /// otherwise.
  /// {@endtemplate}
  SchemaIndex? getPreviousIndex() => _previousIndex;

  /// {@template jetleaf_schema_change_get_current_index}
  /// Returns the index as it exists after the change, if any.
  ///
  /// ### Returns
  /// The current [SchemaIndex] for [SchemaChangeKind.addIndex]; `null`
  /// otherwise.
  /// {@endtemplate}
  SchemaIndex? getCurrentIndex() => _currentIndex;

  /// {@template jetleaf_schema_change_get_label}
  /// Returns a short human-readable label for logs and diagnostics.
  ///
  /// The label is meant for people reading migration output, not for machines.
  ///
  /// ### Returns
  /// `"<kind> <table>.<column>"` when a column is involved (the current column
  /// takes precedence over the previous one), `"<kind> <table>.<index>"` when
  /// no column is set but an index is (the current index takes precedence over
  /// the previous one), and `"<kind> <table>"` otherwise.
  ///
  /// ### Notes
  /// The label is not a SQL statement and is not meant to be parsed; the
  /// table and member names keep their original casing.
  /// {@endtemplate}
  String getLabel() {
    final column = _currentColumn ?? _previousColumn;
    final index = _currentIndex ?? _previousIndex;
    if (column != null) return '${_kind.name} $_table.${column.getName()}';
    if (index != null) return '${_kind.name} $_table.${index.getName()}';
    return '${_kind.name} $_table';
  }

  @override
  List<Object?> equalizedProperties() => [
        _kind,
        _table,
        _previousColumn,
        _currentColumn,
        _previousIndex,
        _currentIndex,
      ];
}

/// {@template jetleaf_schema_diff}
/// Ordered collection of [SchemaChange]s produced by a schema differ.
///
/// A diff is the hand-off between analysis and rendering: the differ builds
/// it, and a migration script writer walks it in order to emit DDL. The order is
/// the execution order chosen by the differ: objects are created before they
/// are altered, and removals come last.
///
/// [SchemaDiff] is a plain immutable value; it neither validates the order nor
/// coalesces changes. Two changes on the same table stay separate entries.
///
/// ### Contract and invariants
/// - The change list is unmodifiable and keeps the order it was given.
/// - [isEmpty] and [hasDestructiveChanges] are cheap views over the list.
/// - [ofKind] preserves the original order.
/// - Equality compares the change list element by element.
///
/// ### See Also
/// - [SchemaChange]
/// - [SchemaChangeKind]
/// {@endtemplate}
final class SchemaDiff with EqualsAndHashCode {
  /// {@template jetleaf_schema_diff_class}
  /// Reflective [Class] handle for [SchemaDiff].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor, pairing the Dart type
  /// with its owning package. It is used for type-token lookups and equality
  /// without `dart:mirrors`, and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<SchemaDiff> CLASS = Class<SchemaDiff>(null, PackageNames.DATA);

  /// {@template jetleaf_schema_diff_changes_field}
  /// The ordered changes, stored as an unmodifiable list.
  ///
  /// The order is the differ's execution order and is preserved exactly. Read
  /// it through [getChanges] rather than reordering it before rendering.
  /// {@endtemplate}
  final List<SchemaChange> _changes;

  /// {@template jetleaf_schema_diff_constructor}
  /// Creates a diff from [changes].
  ///
  /// The constructor copies the argument, so the resulting diff is isolated
  /// from later changes to the caller's list.
  ///
  /// ### Parameters
  /// - [changes]: the ordered changes; defaults to an empty list.
  /// {@endtemplate}
  ///
  /// {@macro jetleaf_schema_diff}
  SchemaDiff({List<SchemaChange> changes = const []}) : _changes = List.unmodifiable(changes);

  /// {@template jetleaf_schema_diff_get_changes}
  /// Returns every change in execution order.
  ///
  /// ### Returns
  /// The unmodifiable list captured at construction. Order matters to a
  /// migration writer, so do not sort or deduplicate it before rendering.
  /// {@endtemplate}
  List<SchemaChange> getChanges() => _changes;

  /// {@template jetleaf_schema_diff_is_empty}
  /// Returns `true` if nothing changed.
  ///
  /// ### Returns
  /// `true` when the change list is empty, meaning the two snapshots were
  /// structurally equal (or the diff was built without changes).
  /// {@endtemplate}
  bool isEmpty() => _changes.isEmpty;

  /// {@template jetleaf_schema_diff_has_destructive_changes}
  /// Returns `true` if at least one change can lose data.
  ///
  /// Walks the list and asks each kind's [SchemaChangeKind.isDestructive]; use
  /// it to gate a confirmation prompt or a dry run.
  ///
  /// ### Returns
  /// `true` when any change is destructive, `false` for an empty or purely
  /// additive diff.
  /// {@endtemplate}
  bool hasDestructiveChanges() => _changes.any((change) => change.getKind().isDestructive());

  /// {@template jetleaf_schema_diff_of_kind}
  /// Returns changes of [kind].
  ///
  /// Useful to split a diff into groups, for example to run all table creation
  /// before column alteration.
  ///
  /// ### Parameters
  /// - [kind]: the kind to filter on.
  ///
  /// ### Returns
  /// A new, non-growable list preserving the original order; empty when no
  /// change matches.
  /// {@endtemplate}
  List<SchemaChange> ofKind(SchemaChangeKind kind) =>
      _changes.where((change) => change.getKind() == kind).toList(growable: false);

  @override
  List<Object?> equalizedProperties() => [_changes];
}
