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

/// 📄 **Jetleaf Document Store Abstractions**
///
/// Provides the base [DatabaseDialect], [RenderedQuery], [DocumentDialect], and
/// [DocumentTypeMapper] abstractions for NoSQL document databases without
/// pulling any relational SQL dialect symbols into scope.
///
/// ### Exported groups
/// - `package:jetleaf_data/document.dart` - the engine-agnostic contracts:
///   [DatabaseDialect] and [RenderedQuery], [DocumentDialect] and
///   [DocumentTypeMapper].
/// - `src/dialect/document/abstract_document_dialect.dart` -
///   [AbstractDocumentDialect], the shared base for concrete document dialects.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_mongo/document.dart';
///
/// final class CustomDocumentDialect extends DocumentDialect {
///   // Implement document query rendering and type mapping
/// }
/// ```
library;

// The engine-agnostic document contracts live in `jetleaf_data`. The MongoDB
// package re-exports them so a document store only imports this library, and
// adds the `AbstractDocumentDialect` base class owned here.
export 'package:jetleaf_data/document.dart';
export './src/dialect/document/abstract_document_dialect.dart';