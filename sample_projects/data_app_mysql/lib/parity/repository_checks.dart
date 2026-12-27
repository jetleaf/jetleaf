// sample_projects/data_app_mysql/lib/parity/repository_checks.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import '../domain/entities.dart';
import '../domain/repositories.dart';
import '../support/parity.dart';
import '../support/parity_env.dart';
import '../support/recording_database_client.dart';

// -----------------------------------------------------------------------------
// Helpers
// -----------------------------------------------------------------------------

String _dump(RecordingDatabaseClient client) =>
    client.recorded.map((s) => '      $s').join('\n');

List<RecordedStatement> _matching(RecordingDatabaseClient client, Pattern pattern) {
  final regex = pattern is RegExp
      ? RegExp(pattern.pattern, caseSensitive: false, dotAll: true)
      : RegExp(RegExp.escape(pattern.toString()), caseSensitive: false, dotAll: true);
  return [
    for (final statement in client.recorded)
      if (regex.hasMatch(statement.sql)) statement,
  ];
}

/// A query-method runtime built directly on [ProxyableRepository], exactly as
/// the jetleaf_data test-suite does. It avoids the generated typed proxy, which
/// currently hits a framework cast error (see PARITY.md).
dynamic dynamicUsers(ParityEnv env) => ProxyableRepository(
      repositoryClass: Class<AppUserRepository>(),
      metadata: env.metadata.get<AppUser>(),
      client: env.client,
      dialect: env.dialect,
    );

/// Asserts at least one recorded statement matches [pattern] and, when
/// [parameters] is given, that one such statement bound those values first.
void expectStatement(
  Parity parity,
  RecordingDatabaseClient client,
  Pattern pattern, {
  String? label,
  List<Object?>? parameters,
}) {
  final matches = _matching(client, pattern);
  final patternText = pattern is RegExp ? pattern.pattern : pattern;
  parity.that(
    matches.isNotEmpty,
    'expected SQL matching "$patternText"${label == null ? '' : ' ($label)'}'
    '\n  recorded:\n${_dump(client)}',
  );
  if (parameters != null) {
    final bound = matches.any((s) =>
        s.parameters.length >= parameters.length &&
        _listEquals(parameters, s.parameters.take(parameters.length).toList()));
    parity.that(
      bound,
      'expected parameters starting with $parameters for "$patternText"'
      '\n  recorded:\n${_dump(client)}',
    );
  }
}

void expectNoStatement(Parity parity, RecordingDatabaseClient client, Pattern pattern) {
  final matches = _matching(client, pattern);
  parity.that(
    matches.isEmpty,
    'did not expect SQL matching "$pattern" but recorded:\n${_dump(client)}',
  );
}

bool _listEquals(List<Object?> a, List<Object?> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

Map<String, Object?> userRow({
  String id = 'u-1',
  String email = 'ada@example.com',
  String? displayName = 'Ada',
  int? age = 36,
  int? version = 1,
  int deleted = 0,
}) =>
    {
      'id': id,
      'email_address': email,
      'display_name': displayName,
      'age': age,
      'created_at': '2024-01-01T00:00:00.000Z',
      'updated_at': '2024-01-02T00:00:00.000Z',
      'created_by': 'seed',
      'updated_by': 'seed',
      'version': version,
      'city': 'London',
      'zip_code': 'N1',
      'profile_id': null,
    };

// -----------------------------------------------------------------------------
// Suite
// -----------------------------------------------------------------------------

Future<void> runRepositoryChecks(Parity parity, ParityEnv env) async {
  parity.group('Repository CRUD (MySQL SQL)');

  await parity.check('save INSERTs with backticked table and hydrates id/audit', () async {
    env.client.reset();
    final user = AppUser()
      ..email = 'ada@example.com'
      ..displayName = 'Ada'
      ..age = 36;

    final saved = await env.users.save(user);

    parity.isNotNull(saved.id, 'uuid strategy assigns an id');
    parity.equal(saved.createdBy, 'container', 'AuditorAware supplies @CreatedBy');
    parity.equal(saved.updatedBy, 'container');
    parity.isNotNull(saved.createdAt);
    parity.equal(saved.version, 0, '@DataVersion starts at 0');

    expectStatement(parity, env.client, RegExp(r'^INSERT INTO `app_users` \('), label: 'MySQL INSERT');
    expectStatement(parity, env.client, r'VALUES (?, ?, ?, ?, ?, ?', label: 'question-mark binds');
    expectNoStatement(parity, env.client, 'RETURNING');
    expectStatement(parity, env.client, RegExp(r'^INSERT'), parameters: [saved.id, 'ada@example.com', 'Ada', 36]);
  }, covers: ['JetleafRepository.save', 'AbstractCrudRepository.insert', 'MySqlDialect.buildInsertQuery']);

  await parity.check('findById SELECTs by id and maps the row', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow()]);

    final found = await env.users.findById('u-1');

    parity.isNotNull(found);
    parity.equal(found!.email, 'ada@example.com');
    parity.equal(found.displayName, 'Ada');
    parity.equal(found.address?.city, 'London', '@Embedded columns map back');
    parity.equal(found.address?.zip, 'N1');
    expectStatement(parity, env.client, RegExp(r'^SELECT .* FROM `app_users`.* WHERE .*`id` = \?'), parameters: ['u-1']);
  }, covers: ['JetleafRepository.findById', 'AbstractCrudRepository.selectById', 'Embedded']);

  await parity.check('findById returns null for a missing row', () async {
    env.client.reset();
    parity.isNull(await env.users.findById('missing'));
  }, covers: ['findById']);

  await parity.check('update issues UPDATE ... WHERE id AND version (optimistic lock)', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow(id: 'u-1', version: 1)]);
    final user = (await env.users.findById('u-1'))!;
    user.displayName = 'Ada Lovelace';

    await env.users.save(user);

    expectStatement(
      parity,
      env.client,
      RegExp(r'^UPDATE `app_users` SET .* WHERE `id` = \? AND `version` = \?'),
      label: 'versioned update',
    );
    parity.equal(user.version, 2, 'version is incremented in memory');
  }, covers: ['JetleafRepository.save (update)', 'DataVersion', 'OptimisticLockException']);

  await parity.check('stale version throws OptimisticLockException', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow(id: 'u-1', version: 9)]);
    final user = (await env.users.findById('u-1'))!;
    user.version = 1; // pretend another writer already moved on
    user.displayName = 'stale';

    await parity.throwsA<OptimisticLockException>(() => env.users.save(user));
  }, covers: ['OptimisticLockException', 'DataVersion']);

  await parity.check('delete removes by id', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow(id: 'u-1')]);
    final user = (await env.users.findById('u-1'))!;

    await env.users.delete(user);

    expectStatement(parity, env.client, RegExp(r'^DELETE FROM `app_users` WHERE .*`id` = \?'), parameters: ['u-1']);
    parity.that(env.client.rowsOf('app_users').isEmpty, 'row removed from the in-memory table');
  }, covers: ['JetleafRepository.delete', 'buildDeleteQuery']);

  await parity.check('deleteById and existsById/count', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow(id: 'u-1')]);

    parity.isTrue(await env.users.existsById('u-1'));
    parity.equal(await env.users.count(), 1);

    await env.users.deleteById('u-1');
    expectStatement(parity, env.client, r'DELETE FROM `app_users`');
  }, covers: ['deleteById', 'existsById', 'count']);

  await parity.check('saveAll inserts every entity', () async {
    env.client.reset();
    final saved = await env.users.saveAll([
      AppUser()..email = 'a@example.com',
      AppUser()..email = 'b@example.com',
    ]);
    parity.equal(saved.length, 2);
    parity.equal(_matching(env.client, RegExp(r'^INSERT INTO `app_users`')).length, 2);
  }, covers: ['saveAll']);

  await parity.check('flush runs the deferred write', () async {
    env.client.reset();
    final user = AppUser()..email = 'flush@example.com';
    await env.users.save(user);
    await env.users.flush();
    expectStatement(parity, env.client, r'INSERT INTO `app_users`');
  }, covers: ['flush', 'saveAndFlush']);
}

// -----------------------------------------------------------------------------
// Derived queries
// -----------------------------------------------------------------------------

Future<void> runDerivedQueryChecks(Parity parity, ParityEnv env) async {
  parity.group('Derived queries');

  final users = dynamicUsers(env);

  Future<dynamic> derive(Future<dynamic> Function() call) async {
    env.client.reset();
    env.client.seed('app_users', [userRow()]);
    return call();
  }

  await parity.check('findByEmail renders email_address = ?', () async {
    final found = await derive(() => users.findByEmail('ada@example.com'));
    parity.isNotNull(found);
    expectStatement(parity, env.client, RegExp(r'WHERE .*`email_address` = \?'), parameters: ['ada@example.com']);
  }, covers: ['PartTree', 'findBy']);

  await parity.check('IgnoreCase wraps both sides in LOWER()', () async {
    await derive(() => users.findByEmailIgnoreCase('ADA@EXAMPLE.COM'));
    expectStatement(parity, env.client, RegExp(r'WHERE LOWER\(.*`email_address`\) = LOWER\(\?\)'));
  }, covers: ['IgnoreCase']);

  await parity.check('GreaterThanEqual binds the operand', () async {
    await derive(() => users.findByAgeGreaterThanEqual(21));
    expectStatement(parity, env.client, RegExp(r'WHERE .*`age` >= \?'), parameters: [21]);
  }, covers: ['GreaterThanEqual']);

  await parity.check('Containing / StartingWith / EndingWith become LIKE', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow()]);

    await users.findByDisplayNameContaining('da');
    expectStatement(parity, env.client, RegExp(r'`display_name` LIKE \?'), parameters: ['%da%']);

    env.client.clearRecording();
    await users.findByDisplayNameStartingWith('Ad');
    expectStatement(parity, env.client, RegExp(r'`display_name` LIKE \?'), parameters: ['Ad%']);

    env.client.clearRecording();
    await users.findByDisplayNameEndingWith('a');
    expectStatement(parity, env.client, RegExp(r'`display_name` LIKE \?'), parameters: ['%a']);
  }, covers: ['Containing', 'StartingWith', 'EndingWith', 'Like']);

  await parity.check('Between renders BETWEEN ? AND ?', () async {
    await derive(() => users.findByAgeBetween(18, 65));
    expectStatement(parity, env.client, RegExp(r'`age` BETWEEN \? AND \?'), parameters: [18, 65]);
  }, covers: ['Between']);

  await parity.check('In / NotIn render IN lists', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow()]);

    await users.findByIdIn(['a', 'b']);
    expectStatement(parity, env.client, RegExp(r'`id` IN \(\?, \?\)'), parameters: ['a', 'b']);

    env.client.clearRecording();
    await users.findByIdNotIn(['c']);
    expectStatement(parity, env.client, RegExp(r'`id` NOT IN \(\?\)'), parameters: ['c']);
  }, covers: ['In', 'NotIn']);

  await parity.check('IsNull / IsNotNull render IS NULL predicates', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow(age: null)]);

    await users.findByAgeIsNull();
    expectStatement(parity, env.client, RegExp(r'`age` IS NULL'));

    env.client.clearRecording();
    await users.findByAgeIsNotNull();
    expectStatement(parity, env.client, RegExp(r'`age` IS NOT NULL'));
  }, covers: ['IsNull', 'IsNotNull']);

  await parity.check('OrderBy appends ORDER BY ... DESC', () async {
    await derive(() => users.findByAgeGreaterThanOrderByAgeDesc(1));
    expectStatement(parity, env.client, RegExp(r'ORDER BY .*`age` DESC'));
  }, covers: ['OrderBy']);

  await parity.check('And / Or combine predicates', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow()]);

    await users.findByEmailAndAgeGreaterThan('ada@example.com', 20);
    expectStatement(parity, env.client, RegExp(r'`email_address` = \? AND .*`age` > \?'), parameters: ['ada@example.com', 20]);

    env.client.clearRecording();
    await users.findByEmailOrDisplayName('x', 'y');
    expectStatement(parity, env.client, RegExp(r'`email_address` = \? OR .*`display_name` = \?'), parameters: ['x', 'y']);
  }, covers: ['And', 'Or']);

  await parity.check('findTopBy... renders ORDER BY + LIMIT 1', () async {
    await derive(() => users.findTopByOrderByAgeDesc());
    expectStatement(parity, env.client, RegExp(r'ORDER BY .*`age` DESC LIMIT 1'));
  }, covers: ['Top1', 'Limit']);

  await parity.check('findTop3... renders LIMIT 3', () async {
    await derive(() => users.findTop3ByOrderByAgeDesc());
    expectStatement(parity, env.client, RegExp(r'LIMIT 3'));
  }, covers: ['TopN']);

  await parity.check('findTop10ByOrderByIdDesc from the shared base', () async {
    await derive(() => users.findTop10ByOrderByIdDesc());
    expectStatement(parity, env.client, RegExp(r'ORDER BY .*`id` DESC LIMIT 10'));
  }, covers: ['BaseAppRepository', 'NoRepositoryPod']);

  await parity.check('countBy... renders COUNT(*)', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow(), userRow(id: 'u-2')]);
    final count = await users.countByAgeGreaterThan(10);
    parity.equal(count, 2);
    expectStatement(parity, env.client, RegExp(r'SELECT COUNT\(\*\) FROM `app_users`'));
  }, covers: ['countBy', 'CountQuery']);

  await parity.check('existsBy... returns a boolean', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow()]);
    parity.isTrue(await users.existsByEmail('ada@example.com'));
    expectStatement(parity, env.client, r'FROM `app_users`');
  }, covers: ['existsBy']);

  await parity.check('deleteBy... executes DELETE and returns affected rows', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow(), userRow(id: 'u-2')]);
    final removed = await users.deleteByEmail('ada@example.com');
    parity.equal(removed, 2, 'both seeded rows share the email in this fixture');
    expectStatement(parity, env.client, RegExp(r'^DELETE FROM `app_users` WHERE `email_address` = \?$'));
  }, covers: ['deleteBy']);
}

// -----------------------------------------------------------------------------
// Declared queries
// -----------------------------------------------------------------------------

Future<void> runDeclaredQueryChecks(Parity parity, ParityEnv env) async {
  parity.group('Declared queries (@Query)');

  final users = dynamicUsers(env);

  await parity.check('native query is passed through with ? binds', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow()]);

    final found = await users.findNativeByEmail('ada@example.com');

    parity.isNotNull(found);
    expectStatement(
      parity,
      env.client,
      RegExp(r'^SELECT \* FROM app_users WHERE email_address = \?$'),
      parameters: ['ada@example.com'],
    );
  }, covers: ['Query(nativeQuery: true)', 'Param']);

  await parity.check('native query projecting a list', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow()]);
    final rows = await users.findNativeListByEmail('ada@example.com');
    parity.equal(rows.length, 1);
  }, covers: ['Query(nativeQuery: true) returning List']);

  await parity.check('JQL query is translated to MySQL SQL', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow()]);

    await users.findJqlByEmail('ada@example.com');

    expectStatement(parity, env.client, RegExp(r'^SELECT `e`\.`id`, `e`\.`email_address`'), label: 'explicit columns');
    expectStatement(parity, env.client, RegExp(r'FROM `app_users` AS `e`'));
    expectStatement(parity, env.client, RegExp(r'WHERE `e`\.`email_address` = \?'), parameters: ['ada@example.com']);
  }, covers: ['Query(JQL)', 'JqlTranslator']);

  await parity.check('JQL ORDER BY is preserved', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow()]);
    await users.findJqlOlderThanOrdered(10);
    expectStatement(parity, env.client, RegExp(r'ORDER BY `e`\.`age` DESC'));
  }, covers: ['Query(JQL) OrderBy']);

  await parity.check('@Modifying UPDATE executes and returns affected rows', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow()]);
    final affected = await users.updateAge(40, 'ada@example.com');
    parity.equal(
      affected,
      1,
      'affected rows; recorded:\n${_dump(env.client)}',
    );
    expectStatement(
      parity,
      env.client,
      RegExp(r'^UPDATE `app_users` AS `e` SET `age` = \? WHERE `e`\.`email_address` = \?$'),
      parameters: [40, 'ada@example.com'],
    );
  }, covers: ['Modifying', 'Query(JQL update)']);

  await parity.check('@Modifying DELETE executes', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow()]);
    final affected = await users.deleteJqlByEmail('ada@example.com');
    parity.equal(
      affected,
      1,
      'affected rows; recorded:\n${_dump(env.client)}',
    );
    expectStatement(parity, env.client, RegExp(r'^DELETE FROM `app_users`'));
  }, covers: ['Modifying(delete)']);

  await parity.check('declared @Lock query still renders MySQL SQL', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow()]);
    await users.findForUpdate('u-1');
    expectStatement(parity, env.client, RegExp(r'WHERE `e`\.`id` = \?'), parameters: ['u-1']);
  }, covers: ['Lock', 'LockModeType.pessimisticWrite']);

  await parity.check('declared @EntityGraph / @QueryHints query executes', () async {
    env.client.reset();
    env.client.seed('app_users', [userRow()]);
    await users.findHinted();
    expectStatement(parity, env.client, RegExp(r'FROM `app_users` AS `e`'));
  }, covers: ['EntityGraph', 'QueryHint', 'QueryHints']);
}