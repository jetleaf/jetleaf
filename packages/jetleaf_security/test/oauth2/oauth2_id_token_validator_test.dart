import 'package:jetleaf_security/src/oauth2/client/oauth2_id_token_validator.dart';
import 'package:test/test.dart';

import './test_support.dart';

void main() {
  final registration = testRegistration();
  final validator =
      DefaultOAuth2IdTokenValidator.forRegistration(registration);

  Map<String, Object?> claims([Map<String, Object?> extra = const {}]) => {
        'iss': 'https://issuer.example.com',
        'aud': 'client-123',
        'sub': 'alice',
        'exp': epochSeconds(const Duration(minutes: 5)),
        ...extra,
      };

  test('accepts a valid ID token', () async {
    final result = await validator.validate(
      unsignedIdToken(claims({'nonce': 'n'})),
      expectedNonce: 'n',
      expectedAuthorizedParty: 'client-123',
    );

    expect(result.hasErrors(), isFalse);
  });

  test('rejects the wrong issuer', () async {
    final result = await validator.validate(
      unsignedIdToken(claims({'iss': 'https://attacker.example'})),
    );

    expect(result.hasErrors(), isTrue);
  });

  test('rejects the wrong audience', () async {
    final result = await validator.validate(
      unsignedIdToken(claims({'aud': 'other-client'})),
    );

    expect(result.hasErrors(), isTrue);
  });

  test('rejects an expired token', () async {
    final result = await validator.validate(
      unsignedIdToken(
        claims({'exp': epochSeconds(const Duration(minutes: -5))}),
      ),
    );

    expect(result.hasErrors(), isTrue);
  });

  test('rejects a token without exp', () async {
    final withoutExp = claims()..remove('exp');

    final result = await validator.validate(unsignedIdToken(withoutExp));

    expect(result.hasErrors(), isTrue);
  });

  test('rejects a mismatched nonce', () async {
    final result = await validator.validate(
      unsignedIdToken(claims({'nonce': 'other'})),
      expectedNonce: 'expected',
    );

    expect(result.hasErrors(), isTrue);
  });

  test('rejects a token with a nonce when none is expected', () async {
    final result = await validator.validate(
      unsignedIdToken(claims({'nonce': 'unexpected'})),
    );

    expect(result.hasErrors(), isTrue);
  });

  test('requires azp for multiple audiences', () async {
    final result = await validator.validate(
      unsignedIdToken(claims({'aud': ['client-123', 'other']})),
      expectedAuthorizedParty: 'client-123',
    );

    expect(result.hasErrors(), isTrue);
  });

  test('accepts a matching azp for multiple audiences', () async {
    final result = await validator.validate(
      unsignedIdToken(
        claims({'aud': ['client-123', 'other'], 'azp': 'client-123'}),
      ),
      expectedAuthorizedParty: 'client-123',
    );

    expect(result.hasErrors(), isFalse);
  });

  test('rejects a mismatched azp', () async {
    final result = await validator.validate(
      unsignedIdToken(claims({'azp': 'other'})),
      expectedAuthorizedParty: 'client-123',
    );

    expect(result.hasErrors(), isTrue);
  });

  test('reports a malformed token as a failure instead of throwing',
      () async {
    final result = await validator.validate('not-a-jwt');

    expect(result.hasErrors(), isTrue);
    expect(result.errors.single.code, 'invalid_token');
  });

  test('reports a non-object payload as a failure', () async {
    final result = await validator.validate('a.b.c');

    expect(result.hasErrors(), isTrue);
  });
}
