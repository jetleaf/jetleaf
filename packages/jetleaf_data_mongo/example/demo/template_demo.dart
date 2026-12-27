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
import 'package:jetleaf_data_mongo/testing.dart';

import '../support/console.dart';

/// Demonstrates [MongoTemplate] against the in-memory client.
///
/// The template accepts the fluent [MongoCriteria] and [MongoUpdate] builders
/// and delegates to the document capability of the client, so the whole
/// insert/find/update/delete/count cycle runs without a server. Documents are
/// printed before and after each mutation so the effect is visible.
Future<void> runTemplateDemo() async {
  printHeading('MongoTemplate - CRUD over the in-memory client');

  final client = InMemoryDocumentClient();
  final template = MongoTemplate(client);
  printEntry('supportsDocuments', client.supportsDocuments());
  printEntry('supportsSql', client.supportsSql());

  for (final document in <Map<String, Object?>>[
    {'name': 'Ada', 'age': 36, 'role': 'admin', 'tags': <String>['math']},
    {'name': 'Bob', 'age': 20, 'role': 'editor', 'tags': <String>[]},
    {'name': 'Cy', 'age': 20, 'role': 'admin', 'tags': <String>['ops']},
    {'name': 'Dee', 'age': 45, 'role': 'viewer', 'tags': <String>['design']},
  ]) {
    final stored = await template.insert('people', document);
    printDocument('insert', stored);
  }

  printDocuments('find all', await template.find('people'));
  printDocuments(
    'find role=admin, newest first',
    await template.find('people', criteria: MongoCriteria().eq('role', 'admin'), sort: {'age': -1}),
  );
  printDocuments('find youngest first, limit 2 skip 1', await template.find('people', sort: {'age': 1}, limit: 2, skip: 1));

  final oldest = await template.findOne('people', MongoCriteria(), sort: {'age': -1});
  printDocument('findOne oldest', oldest);

  printEntry('count all', await template.count('people'));
  printEntry('count age >= 30', await template.count('people', MongoCriteria().gte('age', 30)));

  final affected = await template.update(
    'people',
    MongoCriteria().eq('role', 'admin'),
    MongoUpdate().set('role', 'owner').inc('age', 1).push('tags', 'promoted'),
  );
  printEntry('update admins -> owners (affected)', affected);
  printDocuments('after update', await template.find('people', sort: {'name': 1}));

  printEntry('distinct roles', await template.distinct('people', 'role'));

  final deleted = await template.delete('people', MongoCriteria().gte('age', 40));
  printEntry('delete age >= 40 (deleted)', deleted);
  printDocuments('after delete', await template.find('people', sort: {'name': 1}));
  printEntry('count after delete', await template.count('people'));
}
