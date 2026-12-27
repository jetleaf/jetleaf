import 'package:jetleaf_core/lang.dart' show IllegalStateException;
import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:test/test.dart';

Authentication auth(String name) => UsernamePasswordAuthenticationToken.authenticated(
      principal: name,
    );

void main() {
  group('SecurityContext', () {
    test('setAuthentication is equivalent to direct assignment', () {
      final context = SecurityContext();
      final token = auth('alice');

      context.updateAuthentication(token);
      expect(context.authentication, same(token));

      context.authentication = null;
      expect(context.authentication, isNull);

      context.updateAuthentication(null);
      expect(context.authentication, isNull);
    });
  });

  group('SecurityContextHolder', () {
    test('getContext outside a zone returns a detached empty context', () {
      final first = SecurityContextHolder.obtainContext();
      expect(first.authentication, isNull);

      final second = SecurityContextHolder.obtainContext();

      expect(second.authentication, isNull);
      expect(identical(first, second), isFalse);
    });

    test('mutating the detached context throws instead of silently losing the value', () {
      final detached = SecurityContextHolder.obtainContext();

      expect(
        () => detached.authentication = auth('alice'),
        throwsA(isA<IllegalStateException>()),
      );
      expect(detached.authentication, isNull);
    });

    test('concurrent zones do not share authentication', () async {
      final results = await Future.wait([
        SecurityContextHolder.runWithContext(() async {
          await Future<void>.delayed(const Duration(milliseconds: 2));
          return SecurityContextHolder.obtainContext().authentication?.obtainName();
        }, SecurityContext(auth('alice'))),
        SecurityContextHolder.runWithContext(() async {
          await Future<void>.delayed(const Duration(milliseconds: 2));
          return SecurityContextHolder.obtainContext().authentication?.obtainName();
        }, SecurityContext(auth('bob'))),
      ]);

      expect(results, ['alice', 'bob']);
    });

    test('nested zones restore the outer context', () async {
      await SecurityContextHolder.runWithContext(() async {
        expect(SecurityContextHolder.obtainContext().authentication?.obtainName(), 'outer');
        await SecurityContextHolder.runWithContext(() async {
          expect(SecurityContextHolder.obtainContext().authentication?.obtainName(), 'inner');
        }, SecurityContext(auth('inner')));
        expect(SecurityContextHolder.obtainContext().authentication?.obtainName(), 'outer');
      }, SecurityContext(auth('outer')));
    });

    test('nested runWithContext without a context inherits the outer binding', () async {
      await SecurityContextHolder.runWithContext(() async {
        final outer = SecurityContextHolder.obtainContext();

        await SecurityContextHolder.runWithContext(() async {
          expect(identical(SecurityContextHolder.obtainContext(), outer), isTrue);
          SecurityContextHolder.obtainContext().authentication = auth('inner');
        });

        expect(SecurityContextHolder.obtainContext().authentication?.obtainName(), 'inner');
      }, SecurityContext(auth('outer')));
    });

    test('setContext outside a bound zone throws', () {
      expect(
        () => SecurityContextHolder.updateContext(SecurityContext(auth('alice'))),
        throwsA(isA<IllegalStateException>()),
      );
    });

    test('setContext replaces the authentication of the bound context', () async {
      await SecurityContextHolder.runWithContext(() async {
        SecurityContextHolder.updateContext(SecurityContext(auth('alice')));
        expect(SecurityContextHolder.obtainContext().authentication?.obtainName(), 'alice');
      });
    });

    test('clearContext detaches without mutating a context the caller still holds', () async {
      final context = SecurityContext(auth('alice'));

      await SecurityContextHolder.runWithContext(() async {
        expect(SecurityContextHolder.obtainContext(), same(context));

        SecurityContextHolder.clearContext();

        expect(SecurityContextHolder.hasContext(), isTrue);
        expect(SecurityContextHolder.obtainContext().authentication, isNull);
        expect(identical(SecurityContextHolder.obtainContext(), context), isFalse);
      }, context);

      expect(context.authentication?.obtainName(), 'alice');
    });

    test('clearing a nested binding leaves the outer context intact', () async {
      final outer = SecurityContext(auth('outer'));

      await SecurityContextHolder.runWithContext(() async {
        await SecurityContextHolder.runWithContext(() async {
          SecurityContextHolder.clearContext();
          expect(SecurityContextHolder.obtainContext().authentication, isNull);
        });

        expect(SecurityContextHolder.hasContext(), isTrue);
        expect(SecurityContextHolder.obtainContext().authentication?.obtainName(), 'outer');
      }, outer);

      expect(outer.authentication?.obtainName(), 'outer');
    });

    test('a context can be authenticated again after clearContext', () async {
      await SecurityContextHolder.runWithContext(() async {
        SecurityContextHolder.clearContext();

        SecurityContextHolder.obtainContext().authentication = auth('alice');

        expect(SecurityContextHolder.obtainContext().authentication?.obtainName(), 'alice');
      }, SecurityContext(auth('before')));
    });
  });
}
