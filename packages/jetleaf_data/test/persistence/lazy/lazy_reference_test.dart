import 'dart:async';

import 'package:jetleaf_data/persistence.dart';
import 'package:test/test.dart';

void main() {
  group('LazyReference', () {
    test('loads once and caches the value', () async {
      var calls = 0;
      final owner = Object();
      final reference = LazyReference<String>(
        owner: owner,
        property: 'name',
        loader: () async {
          calls++;
          return 'Ada';
        },
      );

      expect(reference.getOwner(), same(owner));
      expect(reference.getProperty(), 'name');
      expect(reference.isLoaded(), isFalse);
      expect(reference.peek(), isNull);

      expect(await reference.get(), 'Ada');
      expect(await reference.get(), 'Ada');

      expect(calls, 1);
      expect(reference.isLoaded(), isTrue);
      expect(reference.peek(), 'Ada');
    });

    test('de-duplicates concurrent loads', () async {
      final completer = Completer<String?>();
      var calls = 0;
      final reference = LazyReference<String>(
        owner: Object(),
        loader: () {
          calls++;
          return completer.future;
        },
      );

      final first = reference.get();
      final second = reference.get();

      expect(reference.isLoading(), isTrue);
      expect(identical(first, second), isTrue);
      expect(calls, 1);

      completer.complete('shared');

      expect(await first, 'shared');
      expect(await second, 'shared');
      expect(reference.isLoading(), isFalse);
    });

    test('caches an absent (null) result', () async {
      var calls = 0;
      final reference = LazyReference<String>(
        owner: Object(),
        loader: () async {
          calls++;
          return null;
        },
      );

      expect(await reference.get(), isNull);
      expect(reference.isLoaded(), isTrue);
      expect(await reference.get(), isNull);
      expect(calls, 1);
    });

    test('clear drops the value so the next get reloads', () async {
      var calls = 0;
      final reference = LazyReference<int>(
        owner: Object(),
        loader: () async => ++calls,
      );

      expect(await reference.get(), 1);
      reference.clear();

      expect(reference.isLoaded(), isFalse);
      expect(reference.peek(), isNull);
      expect(await reference.get(), 2);
    });

    test(
      'clear during an in-flight load does not cache the stale result',
      () async {
        final completer = Completer<String?>();
        final reference = LazyReference<String>(
          owner: Object(),
          loader: () => completer.future,
        );

        final pending = reference.get();
        reference.clear();
        completer.complete('stale');

        expect(await pending, 'stale');
        expect(reference.isLoaded(), isFalse);
        expect(reference.peek(), isNull);
      },
    );

    test('does not cache a failed load', () async {
      var calls = 0;
      final reference = LazyReference<String>(
        owner: Object(),
        loader: () async {
          calls++;
          if (calls == 1) throw StateError('boom');
          return 'recovered';
        },
      );

      await expectLater(reference.get(), throwsStateError);
      expect(reference.isLoaded(), isFalse);

      expect(await reference.get(), 'recovered');
      expect(calls, 2);
      expect(reference.isLoaded(), isTrue);
    });

    test('cache stores an externally loaded value', () async {
      var calls = 0;
      final reference = LazyReference<String>(
        owner: Object(),
        loader: () async {
          calls++;
          return 'from-loader';
        },
      );

      reference.cache('from-loader');

      expect(reference.isLoaded(), isTrue);
      expect(await reference.get(), 'from-loader');
      expect(calls, 0);
    });

    test('has value semantics for owner, property and loaded state', () async {
      final owner = Object();
      final first = LazyReference<String>(
        owner: owner,
        property: 'name',
        loader: () async => 'Ada',
      );
      final second = LazyReference<String>(
        owner: owner,
        property: 'name',
        loader: () async => 'Grace',
      );

      expect(first, equals(second));

      await first.get();
      expect(first, isNot(equals(second)));

      second.cache('Ada');
      expect(first, equals(second));
    });

    test('defaults the property to an empty string', () {
      final reference = LazyReference<int>(
        owner: Object(),
        loader: () async => 1,
      );
      expect(reference.getProperty(), isEmpty);
    });
  });
}
