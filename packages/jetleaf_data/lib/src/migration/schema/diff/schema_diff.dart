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
/// Kind of structural change detected between two schema snapshots.
/// {@endtemplate}
enum SchemaChangeKind {
  /// A table present only in the new snapshot.
  createTable,

  /// A table present only in the previous snapshot.
  dropTable,

  /// A column present only in the new snapshot.
  addColumn,

  /// A column present only in the previous snapshot.
  dropColumn,

  /// A column whose type, nullability, or uniqueness changed.
  alterColumn,

  /// An index present only in the new snapshot.
  addIndex,

  /// An index present only in the previous snapshot.
  dropIndex;

  /// Returns `true` for changes that can lose data.
  bool isDestructive() =>
      this == dropTable || this == dropColumn || this == alterColumn || this == dropIndex;
}

/// {@template jetleaf_schema_change}
/// One structural difference between two [SchemaSnapshot]s.
/// {@endtemplate}
final class SchemaChange with EqualsAndHashCode {
  /// Reflective [Class] handle for [SchemaChange].
  static final Class<SchemaChange> CLASS = Class<SchemaChange>(null, PackageNames.DATA);

  final SchemaChangeKind _kind;
  final String _table;
  final SchemaColumn? _previousColumn;
  final SchemaColumn? _currentColumn;
  final SchemaIndex? _previousIndex;
  final SchemaIndex? _currentIndex;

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

  /// Returns the kind of change.
  SchemaChangeKind getKind() => _kind;

  /// Returns the physical table name.
  String getTable() => _table;

  /// Returns the column as it existed before the change, if any.
  SchemaColumn? getPreviousColumn() => _previousColumn;

  /// Returns the column as it exists after the change, if any.
  SchemaColumn? getCurrentColumn() => _currentColumn;

  /// Returns the index as it existed before the change, if any.
  SchemaIndex? getPreviousIndex() => _previousIndex;

  /// Returns the index as it exists after the change, if any.
  SchemaIndex? getCurrentIndex() => _currentIndex;

  /// Returns a short human-readable label.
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
/// Ordered collection of [SchemaChange]s produced by a `SchemaDiffer`.
/// {@endtemplate}
final class SchemaDiff with EqualsAndHashCode {
  /// Reflective [Class] handle for [SchemaDiff].
  static final Class<SchemaDiff> CLASS = Class<SchemaDiff>(null, PackageNames.DATA);

  final List<SchemaChange> _changes;

  /// {@macro jetleaf_schema_diff}
  SchemaDiff({List<SchemaChange> changes = const []}) : _changes = List.unmodifiable(changes);

  /// Returns every change in execution order.
  List<SchemaChange> getChanges() => _changes;

  /// Returns `true` if nothing changed.
  bool isEmpty() => _changes.isEmpty;

  /// Returns `true` if at least one change can lose data.
  bool hasDestructiveChanges() => _changes.any((change) => change.getKind().isDestructive());

  /// Returns changes of [kind].
  List<SchemaChange> ofKind(SchemaChangeKind kind) =>
      _changes.where((change) => change.getKind() == kind).toList(growable: false);

  @override
  List<Object?> equalizedProperties() => [_changes];
}
