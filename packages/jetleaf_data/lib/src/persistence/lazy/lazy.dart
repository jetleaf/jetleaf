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

/// {@template jetleaf_lazy_persistence_library}
/// Explicit asynchronous relationship loading.
///
/// Dart property access is synchronous, so a relationship cannot load itself
/// transparently. This library provides the honest alternative:
/// - [LazyReference] caches a relationship value and loads it on demand.
/// - [LazyLoader] resolves to-one and to-many relationships through a
///   `PersistenceContext` or `Repository`.
///
/// Generated extensions on `@Entity` classes build these references for
/// fields marked with `@Lazy()`.
/// {@endtemplate}
library;

export './lazy_loader.dart';
export './lazy_reference.dart';
