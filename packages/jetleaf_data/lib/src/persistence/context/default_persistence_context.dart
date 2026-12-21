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

import './abstract_persistence_context.dart';

/// {@template jetleaf_default_persistence_context}
/// Default [AbstractPersistenceContext] implementation.
///
/// It adds nothing beyond the shared algorithm; it exists so callers have a
/// concrete, final context to instantiate. Use it directly or through the
/// [PersistenceContext] factory.
///
/// ### Example
/// ```dart
/// final context = DefaultPersistenceContext();
/// final user = context.find(userMetadata, '1');
/// ```
///
/// ### See Also
/// - [AbstractPersistenceContext]
/// - [PersistenceContext]
/// {@endtemplate}
final class DefaultPersistenceContext extends AbstractPersistenceContext {
  /// {@template jetleaf_default_persistence_context_class}
  /// Reflective [Class] descriptor for [DefaultPersistenceContext].
  ///
  /// A `Class` handle pairs a runtime type with the package that owns it so
  /// framework code can compare and look up types without `dart:mirrors`.
  ///
  /// ### Notes
  /// The field is a shared singleton; `PackageNames.DATA` marks the type as
  /// part of `jetleaf_data`.
  /// {@endtemplate}
  static final Class<DefaultPersistenceContext> CLASS = Class<DefaultPersistenceContext>(null, PackageNames.DATA);

  /// {@template jetleaf_default_persistence_context_constructor}
  /// Creates a default context.
  ///
  /// ### Parameters
  /// - [metadataRegistry]: mapping registry; defaults to the shared default
  ///   registry.
  /// - [converters]: converter registry; defaults to the shared converter
  ///   registry.
  ///
  /// ### Notes
  /// Both parameters are forwarded to [AbstractPersistenceContext]; nothing
  /// else is configured.
  /// {@endtemplate}
  DefaultPersistenceContext({
    super.metadataRegistry,
    super.converters,
  });
}
