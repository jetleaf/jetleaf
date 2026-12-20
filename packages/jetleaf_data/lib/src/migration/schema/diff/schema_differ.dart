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

import './schema_diff.dart';
import '../snapshot/schema_snapshot.dart';

/// {@template jetleaf_schema_differ}
/// Compares two [SchemaSnapshot]s and reports their structural differences.
///
/// A differ is the analysis step of schema migration: it receives the snapshot
/// recorded for the previous release and the snapshot built from the current
/// entity metadata, and produces an ordered [SchemaDiff] that a migration
/// script writer turns into DDL. The default implementation is
/// `DefaultSchemaDiffer`.
///
/// ### Contract and invariants
/// - The returned changes are in execution order, so a writer can emit them
///   sequentially without reordering.
/// - Names are compared case-insensitively by implementations, because
///   snapshot maps are keyed by lowercase name.
/// - The differ does not touch a database; it only compares snapshots.
/// - The same pair of snapshots must always produce the same diff.
///
/// ### See Also
/// - [SchemaDiff]
/// - [SchemaSnapshot]
/// {@endtemplate}
abstract interface class SchemaDiffer {
  /// {@template jetleaf_schema_differ_class}
  /// Reflective [Class] handle for [SchemaDiffer].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor, pairing the Dart type
  /// with its owning package. It is used for type-token lookups and equality
  /// without `dart:mirrors`, and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<SchemaDiffer> CLASS = Class<SchemaDiffer>(null, PackageNames.DATA);

  /// {@template jetleaf_schema_differ_diff}
  /// Returns the differences turning [previous] into [current].
  ///
  /// The direction matters: a table in [previous] but not in [current] is a
  /// removal, and the reverse is a creation. Implementations compare by name
  /// and do not detect renames.
  ///
  /// ### Parameters
  /// - [previous]: the schema recorded for the prior state. It may be empty,
  ///   in which case every element of [current] is reported as an addition.
  /// - [current]: the schema derived from the current entity metadata.
  ///
  /// ### Returns
  /// An ordered [SchemaDiff]. It is empty when the two snapshots are
  /// structurally equal.
  ///
  /// ### Behavior
  /// The method is pure: it reads both snapshots and returns a new diff without
  /// mutating either argument.
  /// {@endtemplate}
  SchemaDiff diff(SchemaSnapshot previous, SchemaSnapshot current);
}
