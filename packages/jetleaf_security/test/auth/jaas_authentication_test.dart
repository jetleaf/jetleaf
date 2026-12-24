import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:test/test.dart';

void main() {
  final token = UsernamePasswordAuthenticationToken.unauthenticated(
    principal: 'alice',
    credentials: 's3cret',
  );

  test('returns the first successful required module', () async {
    final jaas = JaasAuthenticationProvider([
      JaasLoginModule(
        _Module('first', succeeds: true),
        JaasControlFlag.required,
      ),
      JaasLoginModule(
        _Module('second', succeeds: true),
        JaasControlFlag.required,
      ),
    ]);

    final result = await jaas.authenticate(token);

    expect(result, isNotNull);
    expect(result!.obtainName(), 'first');
  });

  test('ignores an optional failure when another module succeeds', () async {
    final jaas = JaasAuthenticationProvider([
      JaasLoginModule(
        _Module('optional', succeeds: false),
        JaasControlFlag.optional,
      ),
      JaasLoginModule(
        _Module('sufficient', succeeds: true),
        JaasControlFlag.sufficient,
      ),
    ]);

    expect((await jaas.authenticate(token))!.obtainName(), 'sufficient');
  });

  test(
    'a sufficient success still loses to a later required failure',
    () async {
      final jaas = JaasAuthenticationProvider([
        JaasLoginModule(
          _Module('sufficient', succeeds: true),
          JaasControlFlag.sufficient,
        ),
        JaasLoginModule(
          _Module('required', succeeds: false),
          JaasControlFlag.required,
        ),
      ]);

      await expectLater(
        jaas.authenticate(token),
        throwsA(isA<BadCredentialsException>()),
      );
    },
  );

  test('a requisite failure stops the stack', () async {
    final calls = <String>[];
    final jaas = JaasAuthenticationProvider([
      JaasLoginModule(
        _Module('requisite', fails: true, calls: calls),
        JaasControlFlag.requisite,
      ),
      JaasLoginModule(
        _Module('later', succeeds: true, calls: calls),
        JaasControlFlag.required,
      ),
    ]);

    await expectLater(
      jaas.authenticate(token),
      throwsA(isA<BadCredentialsException>()),
    );
    expect(calls, ['requisite']);
  });

  test(
    'a required failure is reported after the remaining modules run',
    () async {
      final calls = <String>[];
      final jaas = JaasAuthenticationProvider([
        JaasLoginModule(
          _Module('required', fails: true, calls: calls),
          JaasControlFlag.required,
        ),
        JaasLoginModule(
          _Module('later', succeeds: true, calls: calls),
          JaasControlFlag.optional,
        ),
      ]);

      await expectLater(
        jaas.authenticate(token),
        throwsA(isA<BadCredentialsException>()),
      );
      expect(calls, ['required', 'later']);
    },
  );

  test('fails when every module declines', () async {
    final jaas = JaasAuthenticationProvider([
      JaasLoginModule(_Module('a', succeeds: false), JaasControlFlag.optional),
      JaasLoginModule(
        _Module('b', succeeds: false),
        JaasControlFlag.sufficient,
      ),
    ]);

    await expectLater(
      jaas.authenticate(token),
      throwsA(isA<BadCredentialsException>()),
    );
  });

  test('rejects an empty module stack', () async {
    final jaas = JaasAuthenticationProvider(const []);

    await expectLater(
      jaas.authenticate(token),
      throwsA(isA<IllegalArgumentException>()),
    );
  });

  test('supports a token when any module does', () {
    final jaas = JaasAuthenticationProvider([
      JaasLoginModule(_Module('a', supported: false), JaasControlFlag.optional),
      JaasLoginModule(_Module('b'), JaasControlFlag.required),
    ]);
    final none = JaasAuthenticationProvider([
      JaasLoginModule(_Module('a', supported: false), JaasControlFlag.optional),
    ]);

    expect(jaas.supports(token), isTrue);
    expect(none.supports(token), isFalse);
  });
}

class _Module implements AuthenticationProvider {
  final String name;
  final bool supported;
  final bool succeeds;
  final bool fails;
  final List<String>? calls;

  _Module(
    this.name, {
    this.supported = true,
    this.succeeds = false,
    this.fails = false,
    this.calls,
  });

  @override
  bool supports(Authentication authentication) => supported;

  @override
  Future<Authentication?> authenticate(Authentication authentication) async {
    calls?.add(name);
    if (fails) {
      throw BadCredentialsException('$name failed');
    }
    if (!succeeds) {
      return null;
    }
    return UsernamePasswordAuthenticationToken.authenticated(principal: name);
  }
}
