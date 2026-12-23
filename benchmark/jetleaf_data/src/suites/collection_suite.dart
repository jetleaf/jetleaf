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

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';

import '../harness.dart';
import '../support/fake_database_client.dart';
import '../support/fixtures.dart';

/// {@template bench_collection_suite}
/// Measures managed collection synchronization in the persistence context.
///
/// Each benchmark creates a fresh context and a managed author, captures its
/// snapshot, mutates one collection and then runs the phase under test. The
/// setup is intentionally part of the measurement: synchronization always
/// happens on a loaded aggregate, so isolating only the diff loop would hide
/// the snapshot cost that dominates real flushes.
///
/// Three collection kinds are covered: a one-to-many with orphan removal, a
/// many-to-many join table, and an element collection of scalar values.
///
/// ### See Also
/// - [BenchFixtures]
/// - [DefaultPersistenceContext]
/// {@endtemplate}
BenchmarkSuite collectionSuite(BenchFixtures fixtures) {
  final authorMetadata = fixtures.authorMetadata;

  DefaultPersistenceContext newContext() =>
      DefaultPersistenceContext(metadataRegistry: fixtures.registry);

  /// Attaches [author] and returns its context.
  DefaultPersistenceContext attached(BenchAuthor author) {
    final context = newContext();
    context.attachLoaded(authorMetadata, author);
    return context;
  }

  final flushClient = FakeDatabaseClient()..recordStatements = false;
  final flushRepository = SimpleJetleafRepository<BenchAuthor, String>(
    authorMetadata,
    flushClient,
    SqliteDialect(fixtures.registry),
  );

  return BenchmarkSuite(
    name: 'collection',
    description:
        'Element collection, one-to-many and many-to-many synchronization.',
    benchmarks: [
      Benchmark(
        'collection.attach_loaded_100',
        () => attached(fixtures.authorWithCollections(100)),
        description:
            'Captures a snapshot of four collections with 100 elements each.',
      ),
      Benchmark('collection.diff_books_added', () {
        final author = fixtures.authorWithCollections(100);
        final context = attached(author);
        for (var i = 0; i < 10; i++) {
          author.books.add(fixtures.book(2000 + i));
        }
        context.getCollectionChanges();
      }, description: 'Detects ten added one-to-many children.'),
      Benchmark('collection.diff_books_removed', () {
        final author = fixtures.authorWithCollections(100);
        final context = attached(author);
        author.books.removeRange(0, 10);
        context.getCollectionChanges();
      }, description: 'Detects ten removed one-to-many children.'),
      Benchmark('collection.diff_many_to_many_added', () {
        final author = fixtures.authorWithCollections(100);
        final context = attached(author);
        for (var i = 0; i < 10; i++) {
          author.labels.add(fixtures.tag(2000 + i));
        }
        context.getCollectionChanges();
      }, description: 'Detects ten added many-to-many targets.'),
      Benchmark('collection.diff_element_collection_added', () {
        final author = fixtures.authorWithCollections(100);
        final context = attached(author);
        for (var i = 0; i < 10; i++) {
          author.tags.add('new-tag-$i');
        }
        context.getCollectionChanges();
      }, description: 'Detects ten added element-collection values.'),
      Benchmark('collection.process_books', () {
        final author = fixtures.authorWithCollections(100);
        final context = attached(author);
        for (var i = 0; i < 10; i++) {
          author.books.add(fixtures.book(2000 + i));
        }
        context.processCollectionChanges();
      }, description: 'Links ten added children and acknowledges the change.'),
      Benchmark('collection.process_many_to_many', () {
        final author = fixtures.authorWithCollections(100);
        final context = attached(author);
        for (var i = 0; i < 10; i++) {
          author.labels.add(fixtures.tag(2000 + i));
        }
        context.processCollectionChanges();
      }, description: 'Registers ten many-to-many targets for save.'),
      Benchmark('collection.process_element_collection', () {
        final author = fixtures.authorWithCollections(100);
        final context = attached(author);
        for (var i = 0; i < 10; i++) {
          author.tags.add('new-tag-$i');
        }
        context.processCollectionChanges();
      }, description: 'Acknowledges an element-collection delta.'),
      Benchmark('collection.flush_books', () async {
        final context = newContext();
        await PersistenceContextHolder.run(context, () async {
          final author = fixtures.authorWithCollections(20);
          context.attachLoaded(authorMetadata, author);
          author.books.add(fixtures.book(9999));
          await flushRepository.flush();
        });
      }, description: 'Flushes a repository with one pending child link.'),
      Benchmark('collection.flush_many_to_many', () async {
        final context = newContext();
        await PersistenceContextHolder.run(context, () async {
          final author = fixtures.authorWithCollections(20);
          context.attachLoaded(authorMetadata, author);
          author.labels.add(fixtures.tag(9999));
          await flushRepository.flush();
        });
      }, description: 'Flushes a repository with one pending join-table row.'),
      Benchmark(
        'collection.flush_element_collection',
        () async {
          final context = newContext();
          await PersistenceContextHolder.run(context, () async {
            final author = fixtures.authorWithCollections(20);
            context.attachLoaded(authorMetadata, author);
            author.tags.add('new-tag');
            await flushRepository.flush();
          });
        },
        description:
            'Flushes a repository with one pending element-collection row.',
      ),
    ],
  );
}
