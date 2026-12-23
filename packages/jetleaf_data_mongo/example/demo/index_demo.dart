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

import 'package:jetleaf_data_mongo/mongo.dart';

import '../support/console.dart';

/// Demonstrates [MongoIndexSpecification].
///
/// Each specification turns a MongoDB annotation into the key document and
/// options document that `createIndex` expects, and [MongoIndexSpecification.render]
/// prints a shell-like diagnostic statement. The demo covers single-field,
/// compound, text and geospatial indexes.
Future<void> runIndexDemo() async {
  printHeading('MongoIndexSpecification - index documents');

  final uniqueEmail = MongoIndexSpecification.indexed(
    'users',
    'email',
    const Indexed(name: 'idx_email', unique: true, sparse: true, expireAfterSeconds: 3600),
  );
  printEntry('single-field collection', uniqueEmail.getCollection());
  printDocument('single-field keys', uniqueEmail.getKeys());
  printDocument('single-field options', uniqueEmail.toOptions());
  printEntry('single-field render', uniqueEmail.render());

  final compound = MongoIndexSpecification.compound(
    'users',
    const CompoundIndex(name: 'idx_name', def: "{'lastName': 1, 'firstName': -1}", unique: true),
  );
  printDocument('compound keys', compound.getKeys());
  printEntry('compound render', compound.render());

  final text = MongoIndexSpecification.text('articles', {
    'title': const TextIndexed(5),
    'body': const TextIndexed(),
  }, name: 'idx_text');
  printDocument('text keys', text.getKeys());
  printDocument('text weights', text.getWeights());
  printEntry('text render', text.render());

  final geo = MongoIndexSpecification.geoSpatial(
    'places',
    'location',
    const GeoSpatialIndexed(name: 'idx_location', min: -180, max: 180, bits: 26),
  );
  printDocument('geo options', geo.toOptions());
  printEntry('geo render', geo.render());

  printDocument('parseCompoundDef', MongoIndexSpecification.parseCompoundDef('a:1,b:text'));
}
