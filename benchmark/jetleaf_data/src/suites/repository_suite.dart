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

/// {@template bench_repository_suite}
/// Measures the repository write and read pipelines end to end.
///
/// Every operation goes through the real repository, the SQLite dialect, the
/// executor and the entity row mapper, backed by an in-memory driver. That
/// isolates framework cost from database latency: the numbers answer "how much
/// does Jetleaf add around one statement", not "how fast is SQLite".
///
/// Derived-query benchmarks split the three phases: parsing a method name,
/// rendering and executing a parsed tree, and paging.
///
/// ### See Also
/// - [BenchFixtures]
/// - [FakeDatabaseClient]
/// {@endtemplate}
BenchmarkSuite repositorySuite(BenchFixtures fixtures) {
  SimpleJetleafRepository<BenchUser, int> repositoryFor(
    FakeDatabaseClient client,
  ) => SimpleJetleafRepository<BenchUser, int>(
    fixtures.userMetadata,
    client,
    SqliteDialect(fixtures.registry),
  );

  final listReadRepo = repositoryFor(
    FakeDatabaseClient(defaultRows: fixtures.userRows(100))
      ..recordStatements = false,
  );
  final singleReadRepo = repositoryFor(
    FakeDatabaseClient(defaultRows: [fixtures.userRow(id: 42)])
      ..recordStatements = false,
  );

  final insertClient = FakeDatabaseClient()..recordStatements = false;
  final insertRepo = repositoryFor(insertClient);

  final updateEntity = fixtures.user(id: 1);
  final updateClient = FakeDatabaseClient()..recordStatements = false;
  final updateRepo = repositoryFor(updateClient);

  final deleteClient = FakeDatabaseClient(
    defaultRows: [fixtures.userRow(id: 1)],
  )..recordStatements = false;
  final deleteRepo = repositoryFor(deleteClient);

  final countClient = FakeDatabaseClient(
    defaultRows: [
      {'COUNT(*)': 137},
    ],
  )..recordStatements = false;
  final countRepo = repositoryFor(countClient);

  final pagingClient = FakeDatabaseClient(defaultRows: fixtures.userRows(20))
    ..recordStatements = false;
  pagingClient.whenSqlContains('COUNT(*)', [
    {'COUNT(*)': 137},
  ]);
  final pagingRepo = repositoryFor(pagingClient);

  final deleteQueryClient = FakeDatabaseClient(defaultAffectedRows: 5)
    ..recordStatements = false;
  final deleteQueryRepo = repositoryFor(deleteQueryClient);

  final complexMethod =
      'findTop10ByAgeGreaterThanEqualAndActiveTrueOrLastNameContainingIgnoreCaseOrderByCreatedAtDesc';
  final simpleTree = PartTree.parse(
    'findByAgeGreaterThanEqualAndActiveTrue',
    metadata: fixtures.userMetadata,
  );

  final batchEntities = [
    for (var i = 0; i < 100; i++) fixtures.user(id: i + 1),
  ];
  final ids = [for (var i = 0; i < 10; i++) i + 1];
  final sort = Sort.by([
    SortOrder.desc('createdAt'),
    SortOrder.asc('lastName'),
  ]);

  return BenchmarkSuite(
    name: 'repository',
    description:
        'Repository CRUD, derived queries and paging over an in-memory driver.',
    benchmarks: [
      Benchmark(
        'repository.save_insert',
        () => insertRepo.save(BenchUser()),
        description: 'Inserts a new entity: render, bind, execute, audit.',
      ),
      Benchmark(
        'repository.save_update',
        () => updateRepo.save(updateEntity),
        description: 'Updates an entity with an optimistic-lock predicate.',
      ),
      Benchmark(
        'repository.find_by_id',
        () => singleReadRepo.findById(42),
        description: 'Renders an id lookup and maps the returned row.',
      ),
      Benchmark(
        'repository.find_all_100',
        () => listReadRepo.findAll(),
        description: 'Maps one hundred rows into entities.',
      ),
      Benchmark(
        'repository.find_all_by_id_10',
        () => listReadRepo.findAllById(ids),
        description: 'Expands an IN list with ten identifiers.',
      ),
      Benchmark(
        'repository.find_all_sorted',
        () => listReadRepo.findAllSorted(sort),
        description: 'Adds a two-column ORDER BY.',
      ),
      Benchmark(
        'repository.count',
        () => countRepo.count(),
        description: 'Renders COUNT(*) and unwraps the scalar.',
      ),
      Benchmark(
        'repository.exists_by_id',
        () => singleReadRepo.existsById(42),
        description: 'Probes for one row.',
      ),
      Benchmark(
        'repository.delete_by_id',
        () => deleteRepo.deleteById(1),
        description: 'Fetches, then deletes with the version predicate.',
      ),
      Benchmark(
        'repository.delete_all_in_batch',
        () => deleteRepo.deleteAllInBatch(batchEntities),
        description: 'Builds one DELETE with a hundred placeholders.',
      ),
      Benchmark(
        'repository.find_page_20',
        () => pagingRepo.findPage(PageRequest(0, 20)),
        description: 'Runs a content query plus a count query.',
      ),
      Benchmark(
        'query.parse_complex',
        () => PartTree.parse(complexMethod, metadata: fixtures.userMetadata),
        description: 'Parses a long derived method name.',
      ),
      Benchmark(
        'query.parse_simple',
        () => PartTree.parse(
          'findByAgeGreaterThanEqualAndActiveTrue',
          metadata: fixtures.userMetadata,
        ),
        description: 'Parses a two-part predicate.',
      ),
      Benchmark(
        'query.execute_list',
        () => listReadRepo.executeQueryList(simpleTree, [30]),
        description: 'Renders a parsed tree and maps the result list.',
      ),
      Benchmark(
        'query.execute_count',
        () => countRepo.executeQueryCount(
          PartTree.parse('countByActiveTrue', metadata: fixtures.userMetadata),
          const [],
        ),
        description: 'Renders and executes a count projection.',
      ),
      Benchmark(
        'query.execute_exists',
        () => singleReadRepo.executeQueryExists(
          PartTree.parse('existsByEmail', metadata: fixtures.userMetadata),
          ['a@b.c'],
        ),
        description: 'Renders and executes an existence probe.',
      ),
      Benchmark(
        'query.execute_delete',
        () => deleteQueryRepo.executeQueryDelete(
          PartTree.parse('deleteByLastName', metadata: fixtures.userMetadata),
          ['Lovelace'],
        ),
        description: 'Renders and executes a derived delete.',
      ),
      Benchmark(
        'paging.page_request',
        () => PageRequest(3, 20, sort),
        description: 'Creates a paged request with a sort.',
      ),
      Benchmark(
        'paging.sort_by',
        () => Sort.by([SortOrder.desc('createdAt'), SortOrder.asc('lastName')]),
        description: 'Builds a two-order sort.',
      ),
      Benchmark(
        'paging.page_from_content',
        () => fixtures.userMetadata.createPage(
          [for (var i = 0; i < 20; i++) fixtures.user(id: i)],
          PageRequest(0, 20),
          137,
        ),
        description: 'Wraps twenty entities in a typed Page.',
      ),
    ],
  );
}
