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

/// {@template jetleaf_type_mapper}
/// Root contract for the type mappers a [DatabaseDialect] exposes through
/// `getTypeMapper`.
///
/// A type mapper is the part of a dialect that knows how a Dart value relates
/// to its stored representation. Two families implement it:
/// - [SqlTypeMapper] renders relational DDL column types from
///   [ColumnMetadata] and converts bind values for SQL drivers.
/// - [DocumentTypeMapper] converts entity attribute values to and from
///   document-store field representations.
///
/// This interface declares only the [CLASS] handle, so a dialect can return
/// either family through one strongly typed `TypeMapper` slot and callers
/// downcast when they need family-specific methods.
///
/// ### Contract and invariants
/// - A mapper belongs to exactly one storage family; do not use a SQL mapper
///   for document fields or the reverse.
/// - The handle in [CLASS] identifies the type in the runtime registry, so
///   `Class<TypeMapper>()` comparisons work without mirrors.
///
/// ### See Also
/// - [SqlTypeMapper]
/// - [DocumentTypeMapper]
/// - [ColumnMetadata]
/// {@endtemplate}
abstract interface class TypeMapper {
  /// {@template jetleaf_type_mapper_class}
  /// Reflective [Class] handle for [TypeMapper].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor: a value that names a
  /// Dart type and the package it belongs to. It identifies [TypeMapper] in
  /// the materialized runtime registry, so `Class<TypeMapper>()` comparisons
  /// and type lookups work without mirrors. Dialects and registries read it
  /// when they need to match a mapper by type.
  ///
  /// ### See Also
  /// - [TypeMapper]
  /// {@endtemplate}
  static final Class<TypeMapper> CLASS = Class<TypeMapper>(null, PackageNames.DATA);
}
