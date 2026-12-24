import 'package:jetleaf_security_example/config/security_example_configuration.dart';
import 'package:test/test.dart';

void main() {
  const configuration = SecurityExampleConfiguration();

  test('the password encoder verifies its own hash', () {
    final encoder = configuration.passwordEncoder();
    final hash = encoder.encode('secret');

    expect(encoder.matches('secret', hash), isTrue);
    expect(encoder.matches('wrong', hash), isFalse);
  });

  test('a JWT round trip preserves the subject', () async {
    final provider = configuration.jwtTokenProvider();
    final token = provider.generateAccessToken(subject: 'alice', roles: ['USER']);
    final claims = await provider.verifyToken(token);

    expect(claims.obtainSubject(), 'alice');
  });
}
