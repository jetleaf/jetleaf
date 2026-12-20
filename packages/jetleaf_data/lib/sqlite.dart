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

/// 🪶 **JetLeaf SQLite Data Support**
///
/// Import `package:jetleaf_data/sqlite.dart` when configuring an embedded or
/// in-memory SQLite data source so your application only imports
/// [SqliteDialect], [SqliteTypeMapper], and SQL dialect abstractions.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data/sqlite.dart';
///
/// const dialect = SqliteDialect();
/// final ddl = dialect.renderCreateTable(userMetadata);
/// ```
library;

export './sql.dart';
export './src/dialect/sqlite/sqlite_dialect.dart';
export './src/dialect/sqlite/sqlite_type_mapper.dart';