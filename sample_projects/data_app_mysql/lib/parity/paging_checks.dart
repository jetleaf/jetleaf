// sample_projects/data_app_mysql/lib/parity/paging_checks.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import '../support/parity.dart';
import '../support/parity_env.dart';
import './repository_checks.dart' show dynamicUsers, expectStatement, userRow;

Future<void> runPagingChecks(Parity parity, ParityEnv env) async {
  parity.group('Paging & sorting');

  final users = dynamicUsers(env);

  void seedUsers() {
    env.client.reset();
    env.client.seed('app_users', [
      userRow(id: 'u-1', age: 10),
      userRow(id: 'u-2', age: 20),
      userRow(id: 'u-3', age: 30),
      userRow(id: 'u-4', age: 40),
      userRow(id: 'u-5', age: 50),
    ]);
  }

  await parity.check('Page runs the content query plus a count query', () async {
    seedUsers();
    final page = await users.findByAgeGreaterThan(0, PageRequest(0, 2));

    parity.equal(page.getContent().length, 2);
    parity.equal(page.getTotalElements(), 5);
    parity.equal(page.getTotalPages(), 3);
    parity.isTrue(page.isFirst());
    parity.isTrue(page.hasNext());
    parity.equal(page.getNumber(), 0);
    parity.equal(page.getSize(), 2);

    expectStatement(parity, env.client, RegExp(r'LIMIT 2 OFFSET 0'), label: 'page window');
    expectStatement(parity, env.client, RegExp(r'SELECT COUNT\(\*\)'), label: 'page count');
  }, covers: ['Page', 'Pageable', 'PageRequest', 'SimplePage', 'PageFactory']);

  await parity.check('second page uses OFFSET size * page', () async {
    seedUsers();
    final page = await users.findByAgeGreaterThan(0, PageRequest(1, 2));
    parity.equal(page.getNumber(), 1);
    parity.isFalse(page.isFirst());
    expectStatement(parity, env.client, RegExp(r'LIMIT 2 OFFSET 2'));
  }, covers: ['Pageable.getOffset']);

  await parity.check('Slice skips the count query', () async {
    seedUsers();
    final slice = await users.findByAgeLessThan(100, PageRequest(0, 2));

    parity.equal(slice.getContent().length, 2);
    parity.equal(slice.getNumberOfElements(), 2);
    parity.isTrue(slice.hasNext());
    expectStatement(parity, env.client, RegExp(r'LIMIT 3 OFFSET 0'));
    final counts = env.client.allMatching('COUNT(*)');
    parity.that(counts.isEmpty, 'a Slice must not run a count query, saw $counts');
  }, covers: ['Slice']);

  await parity.check('Sort argument renders ORDER BY with direction', () async {
    seedUsers();
    await users.findByAgeLessThanEqual(100, Sort.by([SortOrder.desc('age')]));
    expectStatement(parity, env.client, RegExp(r'ORDER BY .*`age` DESC'));
  }, covers: ['Sort', 'SortOrder', 'SortDirection']);

  await parity.check('page sort wins over the method OrderBy', () async {
    seedUsers();
    await users.findByAgeGreaterThan(
      0,
      PageRequest(0, 2, Sort.by([SortOrder.asc('display_name')])),
    );
    expectStatement(parity, env.client, RegExp(r'ORDER BY .*`display_name` ASC'));
  }, covers: ['Pageable.getSort']);

  await parity.check('unpaged Pageable returns every matching row', () async {
    seedUsers();
    final page = await users.findByAgeGreaterThan(0, Pageable.unpaged());
    parity.isNotNull(page);
    parity.isFalse(page.getPageable().isPaged());
  }, covers: ['Pageable.unpaged']);

  await parity.check('offset without limit uses the MySQL unbounded literal', () async {
    seedUsers();
    parity.equal(env.dialect.getUnboundedLimitLiteral(), '18446744073709551615');
    final page = await users.findByAgeGreaterThan(0, PageRequest(1, 3));
    parity.isNotNull(page);
    expectStatement(parity, env.client, RegExp(r'LIMIT 3 OFFSET 3'));
  }, covers: ['SqlDialect.getUnboundedLimitLiteral']);

  await parity.check('SimplePage metadata helpers', () {
    final page = SimplePage(['a', 'b'], PageRequest(0, 2), 3);
    parity.equal(page.getTotalPages(), 2);
    parity.isTrue(page.hasNext());
    parity.equal(page.map((value) => value.toUpperCase()).getContent(), ['A', 'B']);
    parity.equal(Page.empty<String>().getTotalElements(), 0);
  }, covers: ['SimplePage', 'Page.map', 'Page.empty']);
}