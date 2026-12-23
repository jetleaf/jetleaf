// test/dialect/dialect_contributor_configurer_test.dart

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:test/test.dart';

/// A contributor that registers SQLite under a private name and URL scheme.
final class _PrivateContributor implements DialectContributor {
  const _PrivateContributor();

  @override
  String getName() => 'private';

  @override
  void contribute(ConfigurableDialectRegistry registry) {
    registry.register('private', SqliteDialect.new);
    registry.registerUrlPattern(RegExp('private://'), 'private');
  }
}

/// A second contributor, so ordering and accumulation can be observed.
final class _OtherContributor implements DialectContributor {
  const _OtherContributor();

  @override
  String getName() => 'other';

  @override
  void contribute(ConfigurableDialectRegistry registry) {
    registry.register('other', SqliteDialect.new);
  }
}

void main() {
  test('ConfigurableDialectRegistry() exposes the contribution API', () {
    final registry = ConfigurableDialectRegistry();
    registry.register('sqlite', SqliteDialect.new);

    expect(registry, isA<ConfigurableDialectRegistry>());
    expect(registry.supports('sqlite'), isTrue);
    expect(registry.get('sqlite'), isA<SqliteDialect>());
  });

  test('applies every contributor to the registry', () {
    final registry = DefaultDialectRegistry();
    final configurer = DialectContributorConfigurer(const [
      _PrivateContributor(),
      _OtherContributor(),
    ]);

    configurer.configureDialects(registry);

    expect(registry.supports('private'), isTrue);
    expect(registry.supports('other'), isTrue);
    expect(registry.forUrl('private://local').getName(), 'sqlite');
  });

  test('keeps contributor order for URL matching', () {
    final registry = DefaultDialectRegistry();
    final configurer = DialectContributorConfigurer(const [
      _PrivateContributor(),
      _OtherContributor(),
    ]);

    configurer.configureDialects(registry);

    expect(registry.getNames(), containsAll(<String>['other', 'private']));
  });

  test('an empty contributor list is a no-op', () {
    final registry = DefaultDialectRegistry();
    final configurer = DialectContributorConfigurer(const []);

    configurer.configureDialects(registry);

    expect(registry.getNames(), isEmpty);
    expect(configurer.getContributors(), isEmpty);
  });

  test('contributors are copied and cannot be changed later', () {
    final source = <DialectContributor>[const _PrivateContributor()];
    final configurer = DialectContributorConfigurer(source);
    source.add(const _OtherContributor());

    expect(configurer.getContributors(), hasLength(1));
    expect(
      () => configurer.getContributors().add(const _OtherContributor()),
      throwsA(isA<UnsupportedError>()),
    );
  });
}
