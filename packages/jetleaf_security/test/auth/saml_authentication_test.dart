import 'package:jetleaf_security/authentication.dart';
import 'package:test/test.dart';

Saml2RelyingPartyRegistration _registration() => Saml2RelyingPartyRegistration(
  registrationId: 'okta',
  entityId: 'https://app.example.com/saml/metadata',
  assertionConsumerServiceUrl: Uri.parse('https://app.example.com/saml/acs'),
  assertingPartyEntityId: 'http://www.okta.com/exk123',
  verificationCertificatePems: const {'PEM'},
);

Saml2Assertion _assertion({
  String id = 'assertion-1',
  Set<String> audiences = const {'https://app.example.com/saml/metadata'},
  DateTime? notBefore,
  DateTime? notOnOrAfter,
  Map<String, List<String>> attributes = const {
    'memberOf': ['admin'],
  },
}) => Saml2Assertion(
  id: id,
  issuer: 'http://www.okta.com/exk123',
  nameId: 'alice@example.com',
  audiences: audiences,
  notBefore: notBefore,
  notOnOrAfter: notOnOrAfter,
  attributes: attributes,
);

void main() {
  final now = DateTime.utc(2026, 12, 23, 12);

  group('Saml2Assertion', () {
    test('checks its time window with skew', () {
      final assertion = _assertion(
        notBefore: DateTime.utc(2026, 12, 23, 11),
        notOnOrAfter: DateTime.utc(2026, 12, 23, 13),
      );

      expect(assertion.isValidAt(now), isTrue);
      expect(assertion.isValidAt(DateTime.utc(2026, 12, 23, 10, 59)), isFalse);
      expect(assertion.isValidAt(DateTime.utc(2026, 12, 23, 13)), isFalse);
      expect(
        assertion.isValidAt(
          DateTime.utc(2026, 12, 23, 10, 59),
          clockSkew: const Duration(minutes: 2),
        ),
        isTrue,
      );
    });

    test('treats absent bounds as satisfied and exposes attributes', () {
      final assertion = _assertion();

      expect(assertion.isValidAt(now), isTrue);
      expect(
        assertion.isForAudience('https://app.example.com/saml/metadata'),
        isTrue,
      );
      expect(assertion.valuesFor('memberOf'), ['admin']);
      expect(assertion.valuesFor('missing'), isEmpty);
    });
  });

  group('Saml2RelyingPartyRegistrationRepository', () {
    test('finds registrations by id and entity id', () {
      final registration = _registration();
      final repository = InMemorySaml2RelyingPartyRegistrationRepository([
        registration,
      ]);

      expect(repository.findByRegistrationId('okta'), registration);
      expect(
        repository.findByEntityId('https://app.example.com/saml/metadata'),
        registration,
      );
      expect(repository.findByRegistrationId('missing'), isNull);
      expect(repository.findAll(), [registration]);
    });
  });

  group('InMemorySaml2ReplayCache', () {
    test('remembers ids until they expire', () {
      var clock = now;
      final cache = InMemorySaml2ReplayCache(clock: () => clock);

      expect(cache.contains('a'), isFalse);
      cache.add('a', now.add(const Duration(minutes: 5)));
      expect(cache.contains('a'), isTrue);

      clock = now.add(const Duration(minutes: 5));
      expect(cache.contains('a'), isFalse);
    });

    test('removes only expired entries', () {
      final cache = InMemorySaml2ReplayCache(clock: () => now)
        ..add('old', now.subtract(const Duration(seconds: 1)))
        ..add('fresh', now.add(const Duration(minutes: 1)));

      cache.removeExpired();

      expect(cache.contains('old'), isFalse);
      expect(cache.contains('fresh'), isTrue);
    });
  });

  group('Saml2AuthenticationProvider', () {
    Saml2AuthenticationToken token({String registrationId = 'okta'}) =>
        Saml2AuthenticationToken(
          samlResponse: 'BASE64',
          registrationId: registrationId,
        );

    Saml2AuthenticationProvider provider({
      Saml2Assertion? assertion,
      Saml2ReplayCache? replayCache,
    }) => Saml2AuthenticationProvider(
      validator: _FixedValidator(assertion ?? _assertion()),
      registrations: InMemorySaml2RelyingPartyRegistrationRepository([
        _registration(),
      ]),
      replayCache: replayCache ?? InMemorySaml2ReplayCache(clock: () => now),
      clock: () => now,
    );

    test('validates, maps authorities and returns a verified token', () async {
      final result = await provider().authenticate(token());

      expect(result, isA<Saml2AuthenticationToken>());
      expect(result!.isAuthenticated(), isTrue);
      expect(result.obtainName(), 'alice@example.com');
      expect(
        result.obtainAuthorities().map((authority) => authority.obtainAuthority()),
        contains('ROLE_admin'),
      );
    });

    test('rejects a replayed assertion id', () async {
      final saml = provider();

      await saml.authenticate(token());

      await expectLater(
        saml.authenticate(token()),
        throwsA(
          isA<Saml2AuthenticationException>().having(
            (error) => error.code,
            'code',
            'replay',
          ),
        ),
      );
    });

    test('rejects an expired assertion', () async {
      final saml = provider(
        assertion: _assertion(notOnOrAfter: DateTime.utc(2026, 12, 23, 11)),
      );

      await expectLater(
        saml.authenticate(token()),
        throwsA(
          isA<Saml2AuthenticationException>().having(
            (error) => error.code,
            'code',
            'invalid_assertion',
          ),
        ),
      );
    });

    test('rejects an assertion for another audience', () async {
      final saml = provider(
        assertion: _assertion(audiences: const {'https://other.example.com'}),
      );

      await expectLater(
        saml.authenticate(token()),
        throwsA(
          isA<Saml2AuthenticationException>().having(
            (error) => error.code,
            'code',
            'audience_mismatch',
          ),
        ),
      );
    });

    test('rejects an unknown registration and an empty response', () async {
      final saml = provider();

      await expectLater(
        saml.authenticate(token(registrationId: 'missing')),
        throwsA(
          isA<Saml2AuthenticationException>().having(
            (error) => error.code,
            'code',
            'registration_not_found',
          ),
        ),
      );
      await expectLater(
        saml.authenticate(
          Saml2AuthenticationToken(samlResponse: '', registrationId: 'okta'),
        ),
        throwsA(
          isA<Saml2AuthenticationException>().having(
            (error) => error.code,
            'code',
            'invalid_response',
          ),
        ),
      );
    });

    test('returns null for an unsupported token', () async {
      expect(
        await provider().authenticate(
          UsernamePasswordAuthenticationToken.unauthenticated(
            principal: 'alice',
            credentials: 'x',
          ),
        ),
        isNull,
      );
    });
  });
}

class _FixedValidator implements Saml2AssertionValidator {
  final Saml2Assertion assertion;

  _FixedValidator(this.assertion);

  @override
  Future<Saml2Assertion> validate({
    required String samlResponse,
    required Saml2RelyingPartyRegistration registration,
  }) async => assertion;
}
