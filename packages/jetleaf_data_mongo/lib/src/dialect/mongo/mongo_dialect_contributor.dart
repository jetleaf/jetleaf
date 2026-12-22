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

import 'package:jetleaf_data/jetleaf_data.dart';

import './mongo_dialect.dart';

/// {@template jetleaf_mongo_dialect_contributor}
/// [DialectContributor] for MongoDB.
///
/// Registers the MongoDB dialect under `mongodb` and its `mongo` alias, and
/// matches connection URLs that contain `mongo`. It also registers the
/// MongoDB package name with [DataPackageNames].
///
/// It lives in `jetleaf_data_mongo`: `jetleaf_data` no longer ships a
/// MongoDB engine, so applications add this contributor to their dialect
/// registry (or rely on this package's auto-configuration).
/// {@endtemplate}
final class MongoDialectContributor implements DialectContributor {
  /// {@macro jetleaf_mongo_dialect_contributor}
  const MongoDialectContributor();

  @override
  String getName() => 'mongodb';

  @override
  void contribute(ConfigurableDialectRegistry registry) {
    DataPackageNames.register('data_mongo', DataPackageNames.DATA_MONGO);
    registry.register('mongodb', MongoDialect.new);
    registry.register('mongo', MongoDialect.new);
    registry.registerUrlPattern(RegExp('mongo', caseSensitive: false), 'mongodb');
  }
}
