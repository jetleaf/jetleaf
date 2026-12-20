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

/// {@template jetleaf_row_mapper}
/// Strategy interface for mapping a single database row or document
/// (`Map<String, Object?>`) into a domain object of type [T].
///
/// ### See Also
/// - [EntityRowMapper]
/// - `QueryResult`
/// {@endtemplate}
@Generic(RowMapper)
abstract interface class RowMapper<T> {
  /// {@template jetleaf_row_mapper_class}
  /// Reflective [Class] handle for [RowMapper].
  ///
  /// It describes the generic mapper interface to the Jetleaf runtime for
  /// type identity and lookup. It is bound to the [PackageNames.DATA] package
  /// name and is not used to instantiate mappers, which are supplied by the
  /// caller.
  ///
  /// ### See Also
  /// - [RowMapper]
  /// - [EntityRowMapper]
  /// {@endtemplate}
  static final Class<RowMapper> CLASS = Class<RowMapper>(null, PackageNames.DATA);

  /// {@template jetleaf_row_mapper_map_row}
  /// Maps one database row or document into a domain instance of type [T].
  ///
  /// `row` is a single record keyed by column or document-field name. The
  /// mapper decides how keys are matched to properties and how raw values are
  /// converted; implementations are expected to tolerate missing optional
  /// columns and to return a fully initialized [T].
  ///
  /// ### Parameters
  /// - [row]: one record, keyed by column or field name.
  ///
  /// ### Returns
  /// A domain object of type [T] built from [row].
  ///
  /// ### Contract and invariants
  /// - Implementations must not mutate [row].
  /// - A mapper is reused across rows, so it must not keep per-row state.
  ///
  /// ### See Also
  /// - [EntityRowMapper]
  /// {@endtemplate}
  T mapRow(Map<String, Object?> row);
}