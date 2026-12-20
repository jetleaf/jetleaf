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

import 'schema_diff.dart';
import '../snapshot/schema_snapshot.dart';

/// {@template jetleaf_schema_differ}
/// Compares two [SchemaSnapshot]s and reports their structural differences.
/// {@endtemplate}
abstract interface class SchemaDiffer {
  /// Reflective [Class] handle for [SchemaDiffer].
  static final Class<SchemaDiffer> CLASS = Class<SchemaDiffer>(null, PackageNames.DATA);

  /// Returns the differences turning [previous] into [current].
  ///
  /// [previous] may be empty, in which case every element of [current] is
  /// reported as an addition.
  SchemaDiff diff(SchemaSnapshot previous, SchemaSnapshot current);
}
