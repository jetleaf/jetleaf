// test/dialect/dialect_contributor_test.dart

import 'package:test/test.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/postgres.dart';
import 'package:jetleaf_data_sql/sqlite.dart';

/// A contributor that registers SQLite under a private name and URL scheme.
final class _CustomContributor implements DialectContributor {
  const _CustomContributor();

  @override
  String getName() => 'custom';

  @override
  void contribute(ConfigurableDialectRegistry registry) {
    registry.register('custom', SqliteDialect.new);
    registry.registerUrlPattern(RegExp('custom://'), 'custom');
  }
}

void main() {
  test('SQL contributors keep the relational engines registered', () {
    // jetleaf_data is engine-free, so the SQL contributor comes from
    // jetleaf_data_sql. MongoDB coverage lives in jetleaf_data_mongo.
    final registry = DefaultDialectRegistry.defaults(
      contributors: const [SqlDialectContributor()],
    );

    expect(registry.supports('postgresql'), isTrue);
    expect(registry.supports('postgres'), isTrue);
    expect(registry.supports('mysql'), isTrue);
    expect(registry.supports('mariadb'), isTrue);
    expect(registry.supports('sqlite'), isTrue);
  });

  test('SQL contributors keep URL inference working', () {
    final registry = DefaultDialectRegistry.defaults(
      contributors: const [SqlDialectContributor()],
    );

    expect(registry.forUrl('jdbc:postgresql://localhost:5432/app').getName(), 'postgresql');
    expect(registry.forUrl('mysql://root@localhost/app').getName(), 'mysql');
    expect(registry.forUrl('file:app.db').getName(), 'sqlite');
    expect(registry.forUrl(':memory:').getName(), 'sqlite');
  });

  test('an empty contributor list produces an empty registry', () {
    final registry = DefaultDialectRegistry.defaults(contributors: const []);

    expect(registry.getNames(), isEmpty);
    expect(
      () => registry.forUrl('postgres://localhost/app'),
      throwsA(isA<IllegalArgumentException>()),
    );
  });

  test('URL inference comes from contributors, not hardcoded heuristics', () {
    final registry = DefaultDialectRegistry();
    registry.register('postgresql', PostgreSqlDialect.new);

    expect(registry.supports('postgresql'), isTrue);
    expect(
      () => registry.forUrl('postgres://localhost/app'),
      throwsA(isA<IllegalArgumentException>()),
    );
  });

  test('a custom contributor registers its dialect and URL pattern', () {
    final registry = DefaultDialectRegistry();
    registry.registerContributor(const _CustomContributor());

    expect(registry.get('custom'), isA<SqliteDialect>());
    expect(registry.forUrl('custom://local').getName(), 'sqlite');
  });

  test('contributor order controls URL matching', () {
    final registry = DefaultDialectRegistry.defaults(
      contributors: const [SqlDialectContributor()],
    );
    // The built-in SQLite pattern is registered before the custom one, so a
    // URL matching both resolves to the first registered pattern.
    registry.registerUrlPattern(RegExp('file:'), 'postgresql');

    expect(registry.forUrl('file:app.db').getName(), 'sqlite');
  });
}
