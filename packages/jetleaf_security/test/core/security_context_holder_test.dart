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

      context.setAuthentication(token);
      expect(context.authentication, same(token));

      context.authentication = null;
      expect(context.authentication, isNull);

      context.setAuthentication(null);
      expect(context.authentication, isNull);
    });
  });

  group('SecurityContextHolder', () {
    test('getContext outside a zone returns a detached empty context', () {
      final first = SecurityContextHolder.getContext();
      expect(first.authentication, isNull);

      final second = SecurityContextHolder.getContext();

      expect(second.authentication, isNull);
      expect(identical(first, second), isFalse);
    });

    test('mutating the detached context throws instead of silently losing the value', () {
      final detached = SecurityContextHolder.getContext();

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
          return SecurityContextHolder.getContext().authentication?.name;
        }, SecurityContext(auth('alice'))),
        SecurityContextHolder.runWithContext(() async {
          await Future<void>.delayed(const Duration(milliseconds: 2));
          return SecurityContextHolder.getContext().authentication?.name;
        }, SecurityContext(auth('bob'))),
      ]);

      expect(results, ['alice', 'bob']);
    });

    test('nested zones restore the outer context', () async {
      await SecurityContextHolder.runWithContext(() async {
        expect(SecurityContextHolder.getContext().authentication?.name, 'outer');
        await SecurityContextHolder.runWithContext(() async {
          expect(SecurityContextHolder.getContext().authentication?.name, 'inner');
        }, SecurityContext(auth('inner')));
        expect(SecurityContextHolder.getContext().authentication?.name, 'outer');
      }, SecurityContext(auth('outer')));
    });

    test('nested runWithContext without a context inherits the outer binding', () async {
      await SecurityContextHolder.runWithContext(() async {
        final outer = SecurityContextHolder.getContext();

        await SecurityContextHolder.runWithContext(() async {
          expect(identical(SecurityContextHolder.getContext(), outer), isTrue);
          SecurityContextHolder.getContext().authentication = auth('inner');
        });

        expect(SecurityContextHolder.getContext().authentication?.name, 'inner');
      }, SecurityContext(auth('outer')));
    });

    test('setContext outside a bound zone throws', () {
      expect(
        () => SecurityContextHolder.setContext(SecurityContext(auth('alice'))),
        throwsA(isA<IllegalStateException>()),
      );
    });

    test('setContext replaces the authentication of the bound context', () async {
      await SecurityContextHolder.runWithContext(() async {
        SecurityContextHolder.setContext(SecurityContext(auth('alice')));
        expect(SecurityContextHolder.getContext().authentication?.name, 'alice');
      });
    });
  });
}
