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

/// {@template jetleaf_data_document_library}
/// 📄 **Jetleaf Document Store Abstractions**
///
/// The engine-agnostic contracts for NoSQL document databases, kept separate
/// from relational SQL dialect symbols:
/// - [DatabaseDialect] and [RenderedQuery] - the dialect base shared with SQL
///   engines and a rendered statement ready for execution.
/// - [DocumentDialect] - query rendering for document engines.
/// - [DocumentTypeMapper] - attribute-to-document type mapping.
///
/// Concrete document dialects and BSON type mappers live in
/// `package:jetleaf_data_mongo`.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data/document.dart';
///
/// final class CustomDocumentDialect extends DocumentDialect {
///   // Implement document query rendering and type mapping
/// }
/// ```
/// {@endtemplate}
library;

export './src/dialect/base/database_dialect.dart';
export './src/dialect/base/document_dialect.dart';
export './src/dialect/base/document_type_mapper.dart';