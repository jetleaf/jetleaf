import 'package:jetleaf_core/lang.dart' show IllegalStateException;
import 'package:jetleaf_security/src/oauth2/client/oauth2_authorization_request.dart';
import 'package:jetleaf_security/src/oauth2/client/oauth2_client_registration.dart';
import 'package:test/test.dart';

import './test_support.dart';

void main() {
  group('OAuth2AuthorizationRequestBuilder', () {
    late InMemoryOAuth2AuthorizationStateStore store;
    late OAuth2ClientRegistration registration;

    setUp(() {
      store = InMemoryOAuth2AuthorizationStateStore();
      registration = testRegistration(
        provider: OAuth2ProviderConfiguration(
          name: 'test',
          authorizationUri: Uri.parse('https://issuer.example.com/authorize'),
          tokenUri: Uri.parse('https://issuer.example.com/token'),
          authorizationRequestParameters: const {'prompt': 'consent'},
        ),
      );
    });

    OAuth2AuthorizationRequestBuilder builder() =>
        OAuth2AuthorizationRequestBuilder(
          registration: registration,
          stateStore: store,
          stateGenerator: () => 'fixed-state',
          nonceGenerator: () => 'fixed-nonce',
          clock: () => DateTime.now().toUtc(),
        );

    test('builds an authorization-code URL with state and PKCE', () async {
      final request = await builder().build();
      final params = request.authorizationUri.queryParameters;

      expect(request.authorizationUri.path, '/authorize');
      expect(params['response_type'], 'code');
      expect(params['client_id'], 'client-123');
      expect(params['redirect_uri'], 'https://app.example.com/callback');
      expect(params['scope'], 'openid profile');
      expect(params['state'], 'fixed-state');
      expect(params['code_challenge'], request.codeChallenge);
      expect(params['code_challenge_method'], 'S256');
      expect(params['prompt'], 'consent');
      expect(params.containsKey('nonce'), isFalse);
    });

    test('includes a nonce only when requested', () async {
      final request = await builder().build(includeNonce: true);

      expect(request.nonce, 'fixed-nonce');
      expect(
        request.authorizationUri.queryParameters['nonce'],
        'fixed-nonce',
      );
    });

    test('can disable PKCE', () async {
      final request = await builder().build(usePkce: false);

      expect(request.codeChallenge, isNull);
      expect(
        request.authorizationUri.queryParameters.containsKey('code_challenge'),
        isFalse,
      );
      expect((await store.consume('fixed-state'))?.codeVerifier, isNull);
    });

    test('stores the verifier and nonce for the callback', () async {
      final request = await builder().build(includeNonce: true);

      final state = await store.consume(request.state);

      expect(state, isNotNull);
      expect(state!.registrationId, 'test');
      expect(state.redirectUri, registration.redirectUri);
      expect(state.codeVerifier, isNotNull);
      expect(state.nonce, 'fixed-nonce');
    });

    test('state can be consumed only once', () async {
      final request = await builder().build();

      expect(await store.consume(request.state), isNotNull);
      expect(await store.consume(request.state), isNull);
    });

    test('reserved parameters cannot be overridden', () async {
      final request = await OAuth2AuthorizationRequestBuilder(
        registration: registration,
        stateStore: store,
        stateGenerator: () => 'fixed-state',
        additionalParameters: const {
          'state': 'attacker-state',
          'client_id': 'attacker-client',
          'code_challenge_method': 'plain',
        },
      ).build();
      final params = request.authorizationUri.queryParameters;

      expect(params['state'], 'fixed-state');
      expect(params['client_id'], 'client-123');
      expect(params['code_challenge_method'], 'S256');
    });

    test('existing authorization URI parameters are preserved', () async {
      final request = await OAuth2AuthorizationRequestBuilder(
        registration: testRegistration(
          provider: OAuth2ProviderConfiguration(
            name: 'test',
            authorizationUri:
                Uri.parse('https://issuer.example.com/authorize?tenant=a'),
            tokenUri: Uri.parse('https://issuer.example.com/token'),
          ),
        ),
        stateStore: store,
        stateGenerator: () => 's',
      ).build();

      expect(request.authorizationUri.queryParameters['tenant'], 'a');
    });

    test('rejects a registration that is not authorization_code', () async {
      final clientCredentials = OAuth2ClientRegistration(
        registrationId: 'machine',
        clientId: 'c',
        clientSecret: 's',
        redirectUri: Uri.parse('https://app.example.com/callback'),
        provider: registration.provider,
        authorizationGrantType: AuthorizationGrantType.clientCredentials,
      );

      await expectLater(
        OAuth2AuthorizationRequestBuilder(
          registration: clientCredentials,
          stateStore: store,
        ).build(),
        throwsA(isA<IllegalStateException>()),
      );
    });
  });

  group('InMemoryOAuth2AuthorizationStateStore', () {
    test('discards an expired state on consume', () async {
      final store = InMemoryOAuth2AuthorizationStateStore();
      await store.save(
        OAuth2AuthorizationState(
          state: 'expired',
          registrationId: 'test',
          redirectUri: Uri.parse('https://app.example.com/callback'),
          createdAt: DateTime.now().toUtc().subtract(const Duration(hours: 1)),
          timeToLive: const Duration(minutes: 5),
        ),
      );

      expect(await store.consume('expired'), isNull);
    });

    test('a state without a lifetime never expires', () async {
      final store = InMemoryOAuth2AuthorizationStateStore();
      final state = OAuth2AuthorizationState(
        state: 'forever',
        registrationId: 'test',
        redirectUri: Uri.parse('https://app.example.com/callback'),
        createdAt: DateTime.utc(2000),
      );
      await store.save(state);

      expect(await store.consume('forever'), state);
    });
  });
}
