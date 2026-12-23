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

/// Small printing helpers shared by the example demos.
///
/// Every demo prints through these functions so headings, labels and MongoDB
/// documents share one shape. Documents are rendered with
/// [AbstractDocumentDialect.formatDebugDocument], the same diagnostic format
/// the MongoDB dialect uses in its own logs, so the output reads like the
/// shell notation MongoDB users already know.
library;

import 'package:jetleaf_data_mongo/mongo.dart';

/// Width of the rule printed under a heading.
const int _ruleWidth = 68;

/// Prints a section heading followed by a rule.
void printHeading(String title) {
  print('');
  print(title);
  print('─' * _ruleWidth);
}

/// Prints an indented `label: value` line.
void printEntry(String label, Object? value) {
  print('  $label: $value');
}

/// Prints [document] with the MongoDB diagnostic renderer.
void printDocument(String label, Object? document) {
  printEntry(label, AbstractDocumentDialect.formatDebugDocument(document));
}

/// Prints each document of [documents] on its own numbered line.
void printDocuments(String label, List<Map<String, Object?>> documents) {
  print('  $label (${documents.length}):');
  if (documents.isEmpty) {
    print('    (none)');
    return;
  }
  for (var index = 0; index < documents.length; index++) {
    print('    ${index + 1}. ${AbstractDocumentDialect.formatDebugDocument(documents[index])}');
  }
}
