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

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';

/// {@template jetleaf_mongo_driver_dialect_contributor}
/// [DialectContributor] that makes the MongoDB dialect available to a
/// [ConfigurableDialectRegistry].
///
/// It registers [MongoDialect] under the `mongodb` name and the `mongo` alias,
/// and adds a URL pattern so a `mongodb://` or `mongodb+srv://` connection
/// string resolves to `mongodb`. The dialect itself lives in
/// `jetleaf_data_mongo`; this contributor only wires it for applications that
/// depend on the driver.
///
/// Registration is idempotent from the registry's point of view: registering
/// an existing name replaces its factory, while URL patterns are appended.
///
/// ### Usage Example
/// ```dart
/// final registry = DefaultDialectRegistry();
/// const MongoDriverDialectContributor().contribute(registry);
/// print(registry.getDialectForUrl('mongodb://localhost/app').getName());
/// ```
///
/// ### See Also
/// - [DialectContributor]
/// - [MongoDialect]
/// {@endtemplate}
final class MongoDriverDialectContributor implements DialectContributor {
  /// {@template jetleaf_mongo_driver_dialect_contributor_constructor}
  /// Creates the MongoDB dialect contributor.
  ///
  /// It keeps no state, so a single `const` instance can be shared.
  /// {@endtemplate}
  const MongoDriverDialectContributor();

  @override
  String getName() => 'mongodb';

  @override
  void contribute(ConfigurableDialectRegistry registry) {
    registry.register('mongodb', MongoDialect.new);
    registry.register('mongo', MongoDialect.new);
    registry.registerUrlPattern(RegExp('mongo', caseSensitive: false), 'mongodb');
  }
}
