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

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sql.dart';

import '../support/demo.dart';
import '../support/dialects.dart';

/// {@template example_type_mapping_demo}
/// Shows how each dialect maps the same Dart field types to column types.
///
/// A [SqlTypeMapper] is the type-mapping half of a [SqlDialect]: it receives a
/// [ColumnMetadata] and returns a DDL type fragment. The declared Dart type,
/// the string length, the numeric precision/scale and the version flag all
/// influence the result, and each engine fills the same dispatch with its own
/// type names.
///
/// ### See Also
/// - [SqlTypeMapper]
/// - [ColumnMetadata]
/// {@endtemplate}
void runTypeMappingDemo() {
  final samples = <({String label, ColumnMetadata column})>[
    (label: 'String (length 320)', column: _column(String, length: 320)),
    (label: 'String (no length)', column: _column(String)),
    (label: 'int', column: _column(int)),
    (label: 'double', column: _column(double)),
    (
      label: 'double (precision 12,2)',
      column: _column(double, precision: 12, scale: 2),
    ),
    (label: 'bool', column: _column(bool)),
    (label: 'DateTime', column: _column(DateTime)),
    (label: 'List<String>', column: _column(List<String>)),
    (label: 'Map<String, int>', column: _column(Map<String, int>)),
    (label: 'Object (unmapped)', column: _column(Object)),
    (label: 'int (version column)', column: _column(int, isVersion: true)),
  ];

  final width = samples
      .map((sample) => sample.label.length)
      .reduce((longest, length) => length > longest ? length : longest);

  for (final entry in exampleDialects) {
    final mapper = entry.dialect.getTypeMapper();

    print('');
    printLabel('${entry.label} (${entry.dialect.getName()})');
    final lines = <String>[];
    for (final sample in samples) {
      lines.add(
        '${sample.label.padRight(width)}  '
        '${mapper.getColumnType(sample.column)}',
      );
    }
    printBlock(lines.join('\n'));
  }

  printNote(
    'SQLite uses type affinity: bool becomes INTEGER, DateTime and '
    'collections become TEXT, and the converter registry restores the Dart '
    'type when a row is read back.',
  );
  printNote(
    'SQLite renders a version column as BIGINT because SqliteTypeMapper does '
    'not override the base version-column type.',
  );
}

ColumnMetadata _column(
  Type type, {
  int? length,
  int? precision,
  int? scale,
  bool isVersion = false,
}) => ColumnMetadata(
  name: 'sample',
  property: 'sample',
  fieldType: type,
  length: length,
  precision: precision,
  scale: scale,
  isVersion: isVersion,
);
