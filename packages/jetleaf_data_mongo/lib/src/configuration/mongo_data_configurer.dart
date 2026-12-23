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

import 'package:jetleaf_core/lang.dart';

import 'package:jetleaf_data/jetleaf_data.dart';

import '../mapping/mongo_document_reference_converter.dart';

/// {@template jetleaf_mongo_data_configurer}
/// [DataConfigurer] that installs the MongoDB-specific type converters into
/// the application's converter registry at startup.
///
/// Today it registers [MongoDocumentReferenceConverter], which turns `@DBRef`
/// properties into stored identifiers and rebuilds their targets on read.
/// Registration is idempotent: if the registry already holds that converter it
/// is left untouched, so several MongoDB modules can contribute the same
/// configurer without duplicating the chain.
///
/// ### Usage Example
/// ```dart
/// const configurer = MongoDataConfigurer();
/// configurer.configureTypeConverters(TypeConverterRegistry.defaults());
/// ```
///
/// ### See Also
/// - [DataConfigurer]
/// - [MongoDocumentReferenceConverter]
/// {@endtemplate}
final class MongoDataConfigurer extends DataConfigurer {
  /// {@template jetleaf_mongo_data_configurer_class}
  /// Reflective [Class] handle for [MongoDataConfigurer].
  /// {@endtemplate}
  static final Class<MongoDataConfigurer> CLASS =
      Class<MongoDataConfigurer>(null, PackageNames.DATA);

  /// {@macro jetleaf_mongo_data_configurer}
  const MongoDataConfigurer();

  @override
  void configureTypeConverters(TypeConverterRegistry registry) {
    if (registry.getConverters().any((converter) => converter is MongoDocumentReferenceConverter)) {
      return;
    }
    registry.register(const MongoDocumentReferenceConverter());
  }
}
