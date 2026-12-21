// sample_projects/data_app_mysql/lib/parity/marker_checks.dart

import 'package:jetleaf_data/jetleaf_data.dart';

import '../domain/entities.dart';
import '../support/parity.dart';
import '../support/parity_env.dart';

/// Covers: [Persistable].
final class DraftUser implements Persistable<String> {
  final String? _id;
  final bool _isNew;

  DraftUser(this._id, {required bool isNew}) : _isNew = isNew;

  @override
  String? getId() => _id;

  @override
  bool isNew() => _isNew;
}

Future<void> runMarkerChecks(Parity parity, ParityEnv env) async {
  parity.group('Repository markers & query building blocks');

  await parity.check('Streamable composition', () async {
    final streamable = Streamable.of([1, 2, 3, 4]);
    parity.equal(streamable.length(), 4);
    parity.isTrue(streamable.isNotEmpty());
    parity.equal(streamable.filter((v) => v.isEven).toList(), [2, 4]);
    parity.equal(streamable.map((v) => v * 10).toList(), [10, 20, 30, 40]);
    parity.equal(streamable.first(), 1);
    parity.equal(streamable.get(2), 3);
    parity.equal(streamable.and(Streamable.of([5])).toList(), [1, 2, 3, 4, 5]);
    parity.equal(Streamable<int>.empty().isEmpty(), true);
    parity.equal((await streamable.stream().toList()).length, 4);
    parity.equal(streamable.toSet().length, 4);
  }, covers: ['Streamable', 'DefaultStreamable']);

  await parity.check('Window position and content', () async {
    final window = Window.from(['a', 'b', 'c'], position: 10, hasNext: true);
    parity.equal(window.getPosition(), 10);
    parity.isTrue(window.hasNext());
    parity.equal(window.size(), 3);
    parity.equal(window.getContent().toList(), ['a', 'b', 'c']);
    parity.equal(window.map((v) => v.toUpperCase()).getContent().toList(), ['A', 'B', 'C']);
    parity.equal((await window.stream().toList()).length, 3);
    parity.isFalse(window.isEmpty());
  }, covers: ['Window', 'DefaultWindow']);

  await parity.check('Persistable decides new vs existing entities', () {
    final draft = DraftUser(null, isNew: true);
    parity.isTrue(draft.isNew());
    parity.isNull(draft.getId());

    final saved = DraftUser('u-1', isNew: false);
    parity.isFalse(saved.isNew());
    parity.equal(saved.getId(), 'u-1');
  }, covers: ['Persistable']);

  await parity.check('Specification renders MySQL SQL through the dialect', () {
    final users = env.metadata.get<AppUser>();
    final specification = DefaultSpecification.equal('email', 'ada@example.com');

    final predicate = specification.toPredicate(users);
    parity.isTrue(predicate.hasCriterion());
    parity.equal(predicate.getValues(), ['ada@example.com']);

    final criteria = specification.toQueryCriteria(
      users,
      limit: 5,
      sort: Sort.by([SortOrder.asc('age')]),
    );
    final sql = env.dialect.renderQuery(criteria).getSql();

    parity.matches(sql, RegExp(r'^SELECT '), 'rendered SQL: $sql');
    parity.contains(sql, '`app_users`');
    parity.contains(sql, '`email_address` = ?');
    parity.contains(sql, 'ORDER BY `e`.`age` ASC');
    parity.contains(sql, 'LIMIT 5');

    parity.that(DefaultSpecification.alwaysTrue().toPredicate(users).isMatchAll(), 'alwaysTrue');
    parity.that(DefaultSpecification.alwaysFalse().toPredicate(users).isMatchNone(), 'alwaysFalse');
  }, covers: ['Specification', 'DefaultSpecification', 'AbstractSpecification', 'SpecificationPredicate', 'QueryCriteria', 'SqlQueryRendering.renderQuery']);

  await parity.check('Specification composition (and/or/not)', () {
    final users = env.metadata.get<AppUser>();
    final combined = DefaultSpecification.equal('email', 'x')
        .and(DefaultSpecification.greaterThan('age', 18))
        .or(DefaultSpecification.isNull('displayName'))
        .not();

    final predicate = combined.toPredicate(users);
    parity.isTrue(predicate.hasCriterion());
  }, covers: ['Specification.and', 'Specification.or', 'Specification.not']);

  await parity.check('Example probe and matcher', () {
    final probe = AppUser()
      ..email = 'ada@example.com'
      ..age = 36;
    final example = Example.of(
      probe,
      matcher: ExampleMatcher.matching().withIgnorePaths(['id']).withIgnoreCase(),
    );

    parity.isTrue(identical(example.getProbe(), probe));
    parity.isNotNull(example.getMatcher());
    parity.that(example.getMatcher().getIgnoredPaths().contains('id'), 'ignorePaths is honoured');

    final byValues = Example.forValues({'email': 'ada@example.com'}, matcher: ExampleMatcher.matchingAny());
    parity.isNotNull(byValues.getMatcher());
  }, covers: ['Example', 'ExampleMatcher', 'DefaultExampleMatcher', 'AbstractExampleMatcher']);
}
