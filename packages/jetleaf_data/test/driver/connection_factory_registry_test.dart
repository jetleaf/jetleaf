// test/driver/connection_factory_registry_test.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/driver.dart';
import 'package:test/test.dart';

/// A [ConnectionFactory] that is never called by these tests.
///
/// The registry only stores and selects factories; acquiring a connection is
/// the job of the factory itself, so the operations here fail loudly if the
/// registry ever touches a connection.
final class _StubConnectionFactory implements ConnectionFactory {
  final String label;

  const _StubConnectionFactory(this.label);

  @override
  Future<PooledConnection> getConnection() =>
      throw UnsupportedOperationException(
        '$_StubConnectionFactory never opens a connection',
      );

  @override
  Future<void> close() async {}

  @override
  int? getMaxConnections() => null;
}

void main() {
  const primary = _StubConnectionFactory('primary');
  const reporting = _StubConnectionFactory('reporting');

  test('a single factory is the default without configuration', () {
    final registry = DefaultConnectionFactoryRegistry({'main': primary});

    expect(registry.getDefault(), same(primary));
    expect(registry.getNames(), ['main']);
  });

  test('several factories coexist and are reachable by name', () {
    final registry = DefaultConnectionFactoryRegistry({
      'primary': primary,
      'reporting': reporting,
    });

    expect(registry.get('primary'), same(primary));
    expect(registry.get('reporting'), same(reporting));
    expect(registry.getNames(), ['primary', 'reporting']);
    expect(
      registry.getFactories().keys,
      containsAll(<String>['primary', 'reporting']),
    );
  });

  test('an explicit default selects among several factories', () {
    final registry = DefaultConnectionFactoryRegistry({
      'primary': primary,
      'reporting': reporting,
    }, defaultName: 'reporting');

    expect(registry.getDefault(), same(reporting));
    expect(registry.withDefault('primary').getDefault(), same(primary));
  });

  test('several factories without a default are ambiguous', () {
    final registry = DefaultConnectionFactoryRegistry({
      'primary': primary,
      'reporting': reporting,
    });

    expect(
      () => registry.getDefault(),
      throwsA(
        isA<IllegalArgumentException>().having(
          (error) => error.message,
          'message',
          contains('@Primary'),
        ),
      ),
    );
  });

  test('an unknown name lists the available factories', () {
    final registry = DefaultConnectionFactoryRegistry({'primary': primary});

    expect(
      () => registry.get('missing'),
      throwsA(
        isA<IllegalArgumentException>().having(
          (error) => error.message,
          'message',
          contains('primary'),
        ),
      ),
    );
  });

  test('lookups are case-insensitive and find is null-safe', () {
    final registry = DefaultConnectionFactoryRegistry({'MainPool': primary});

    expect(registry.get('mainpool'), same(primary));
    expect(registry.contains('MAINPOOL'), isTrue);
    expect(registry.find('missing'), isNull);
  });

  test('an empty registry fails with a clear message', () {
    final registry = DefaultConnectionFactoryRegistry(const {});

    expect(
      () => registry.getDefault(),
      throwsA(
        isA<IllegalArgumentException>().having(
          (error) => error.message,
          'message',
          contains('No ConnectionFactory'),
        ),
      ),
    );
  });

  test('value equality compares factories and the default', () {
    final one = DefaultConnectionFactoryRegistry({'primary': primary});
    final two = DefaultConnectionFactoryRegistry({'primary': primary});

    expect(one, equals(two));
    expect(one.withDefault('primary'), isNot(equals(one)));
  });
}
