import 'package:jetleaf_core/lang.dart' show IllegalStateException;
import 'package:jetleaf_security/config.dart';
import 'package:jetleaf_security/filter.dart';
import 'package:test/test.dart';

void main() {
  group('SharedObjects', () {
    test('returns an exact-key value', () {
      final shared = SharedObjects()..put<RequestMatcher>(const AnyRequestMatcher());

      expect(shared.get<RequestMatcher>(), isA<AnyRequestMatcher>());
      expect(shared.contains<RequestMatcher>(), isTrue);
    });

    test('finds a value stored under a subtype', () {
      final shared = SharedObjects()..put<AnyRequestMatcher>(const AnyRequestMatcher());

      expect(shared.get<RequestMatcher>(), isA<AnyRequestMatcher>());
    });

    test('put replaces the value for the same type', () {
      final first = AnyRequestMatcher();
      final second = AnyRequestMatcher();
      final shared = SharedObjects()
        ..put<RequestMatcher>(first)
        ..put<RequestMatcher>(second);

      expect(shared.get<RequestMatcher>(), same(second));
      expect(shared.entries, hasLength(1));
    });

    test('require fails with a Jetleaf exception when absent', () {
      expect(
        () => SharedObjects().require<RequestMatcher>(),
        throwsA(isA<IllegalStateException>()),
      );
    });
  });
}
