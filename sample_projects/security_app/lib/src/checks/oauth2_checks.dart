// ignore_for_file: constant_identifier_names

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';

import 'check.dart';

/// Fake transport that records requests and answers from a handler.
final class _FakeHttpClient extends http.BaseClient {
  final List<http.Request> requests = [];
  final http.Response Function(http.Request request) handler;

  _FakeHttpClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final recorded = request as http.Request;
    requests.add(recorded);
    final response = handler(recorded);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  }
}

/// Checks resource-server verification and the OAuth2/OIDC client flow.
class OAuth2Checks implements CheckGroup {
  static const String SECRET = 'oauth2-test-secret-with-enough-entropy';
  static const String ISSUER = 'https://issuer.security-app.test';

  JwtSecretKey obtainKey() => JwtSecretKey.fromString(SECRET);

  OAuth2ClientRegistration obtainRegistration({Uri? revocationUri, Uri? introspectionUri}) {
    return OAuth2ClientRegistration(
      registrationId: 'test',
      clientId: 'client-id',
      clientSecret: 'client-secret',
      redirectUri: Uri.parse('https://app.test/callback'),
      provider: OAuth2ProviderConfiguration(
        name: 'test',
        authorizationUri: Uri.parse('https://provider.test/authorize'),
        tokenUri: Uri.parse('https://provider.test/token'),
        issuerUri: ISSUER,
        revocationUri: revocationUri,
        introspectionUri: introspectionUri,
      ),
      scopes: const {'openid', 'profile'},
    );
  }

  @override
  String obtainName() => 'OAuth2 / OIDC';

  @override
  Future<void> run(CheckRunner runner) async {
    await _resourceServer(runner);
    await _clientFlow(runner);
    await _tokenEndpoints(runner);
    await _introspection(runner);
    await _idTokens(runner);
  }

  Future<void> _resourceServer(CheckRunner runner) async {
    await runner.check('OAuth2ResourceServer verifies a locally signed bearer token', () async {
      final encoder = DartJwtEncoder(signingKey: obtainKey());
      final decoder = DartJwtDecoder.withKey(obtainKey(), allowedAlgorithms: const {JwsAlgorithms.HS256});
      final server = OAuth2ResourceServer(jwtDecoder: decoder);
      final token = encoder.encode(
        JwtClaimsSet({
          'sub': 'alice',
          'scope': 'read write',
          'roles': ['ROLE_USER'],
        }),
        expiresIn: const Duration(minutes: 1),
      );
      final authentication = await server.authenticateBearer(token);
      final authorities = authentication.obtainAuthorities().map((a) => a.obtainAuthority()).toSet();
      runner.ensure(authentication.isAuthenticated(), 'authenticated');
      runner.ensure(authorities.containsAll({'SCOPE_read', 'SCOPE_write', 'ROLE_USER'}), 'scopes and roles mapped');
    });

    await runner.check('OAuth2ResourceServer falls back from scope to scp', () {
      final server = OAuth2ResourceServer(
        jwtDecoder: DartJwtDecoder.withKey(obtainKey(), allowedAlgorithms: const {JwsAlgorithms.HS256}),
      );
      final authorities = server
          .extractAuthorities(JwtClaimsSet({'scp': ['read'], 'scope': ''}))
          .map((a) => a.obtainAuthority())
          .toSet();
      runner.ensure(authorities.contains('SCOPE_read'), 'scp used when scope is empty');
    });

    await runner.expectThrows<BadCredentialsException>(
      'OAuth2ResourceServer rejects an empty bearer token',
      () => OAuth2ResourceServer(
        jwtDecoder: DartJwtDecoder.withKey(obtainKey()),
      ).authenticateBearer(''),
    );
  }

  Future<void> _clientFlow(CheckRunner runner) async {
    await runner.check('OAuth2ClientRegistration and repository', () async {
      final registration = obtainRegistration();
      runner.ensure(registration.scopes.contains('openid'), 'scopes stored');
      final repository = InMemoryOAuth2ClientRegistrationRepository([registration]);
      runner.ensure((await repository.findByRegistrationId('test')) == registration, 'lookup by id');
      runner.ensure((await repository.findByRegistrationId('missing')) == null, 'unknown id is null');
    });

    await runner.expectThrows<IllegalArgumentException>(
      'OAuth2ClientRegistrationRepository rejects duplicate ids',
      () => InMemoryOAuth2ClientRegistrationRepository([obtainRegistration(), obtainRegistration()]),
    );

    await runner.check('PkceGenerator produces an S256 challenge', () {
      final pkce = DefaultPkceGenerator().generate();
      runner.ensure(pkce.codeVerifier.length >= 43, 'verifier has entropy');
      runner.ensure(pkce.codeChallenge.length == 43, 'challenge is a 32-byte digest in base64url');
      runner.ensure(pkce.codeChallengeMethod == PkceCode.S256, 'method is S256');
      runner.ensure(pkce.codeChallenge != pkce.codeVerifier, 'challenge is derived, not the verifier');
      runner.ensure(
        pkce == PkceCode(codeVerifier: 'other', codeChallenge: pkce.codeChallenge),
        'equality ignores the verifier secret',
      );
    });

    await runner.check('OAuth2 authorization state is stored for one-time use', () async {
      final store = InMemoryOAuth2AuthorizationStateStore();
      final state = OAuth2AuthorizationState(
        state: 'state-1',
        registrationId: 'test',
        redirectUri: Uri.parse('https://app.test/callback'),
        codeVerifier: 'verifier',
        timeToLive: const Duration(minutes: 5),
      );
      await store.save(state);
      runner.ensure((await store.consume('state-1'))?.codeVerifier == 'verifier', 'first consume succeeds');
      runner.ensure((await store.consume('state-1')) == null, 'second consume is rejected');

      await store.save(OAuth2AuthorizationState(
        state: 'expired',
        registrationId: 'test',
        redirectUri: Uri.parse('https://app.test/callback'),
        createdAt: DateTime.now().toUtc().subtract(const Duration(hours: 1)),
        timeToLive: const Duration(minutes: 1),
      ));
      runner.ensure((await store.consume('expired')) == null, 'expired state is rejected');
    });

    await runner.check('OAuth2AuthorizationRequestBuilder composes a safe redirect', () async {
      final store = InMemoryOAuth2AuthorizationStateStore();
      final builder = OAuth2AuthorizationRequestBuilder(
        registration: obtainRegistration(),
        stateStore: store,
        stateGenerator: () => 'fixed-state',
        nonceGenerator: () => 'fixed-nonce',
        additionalParameters: const {'state': 'attacker', 'client_id': 'attacker', 'prompt': 'consent'},
      );
      final request = await builder.build(includeNonce: true);
      final query = request.authorizationUri.queryParameters;
      runner.ensure(query['response_type'] == 'code', 'response type');
      runner.ensure(query['client_id'] == 'client-id', 'reserved client id wins');
      runner.ensure(query['state'] == 'fixed-state', 'reserved state wins');
      runner.ensure(query['prompt'] == 'consent', 'extra parameter is kept');
      runner.ensure(query['code_challenge_method'] == 'S256', 'PKCE challenge method');
      runner.ensure(query['nonce'] == 'fixed-nonce', 'nonce included');
      final stored = await store.consume('fixed-state');
      runner.ensure(stored?.codeVerifier != null, 'PKCE verifier stored for the callback');
      runner.ensure(stored?.nonce == 'fixed-nonce', 'nonce stored');
    });
  }

  Future<void> _tokenEndpoints(CheckRunner runner) async {
    await runner.check('Access-token exchange posts the code and parses the response', () async {
      final client = _FakeHttpClient((request) => http.Response(
            jsonEncode({
              'access_token': 'access-1',
              'token_type': 'Bearer',
              'expires_in': 3600,
              'refresh_token': 'refresh-1',
              'scope': 'openid profile',
            }),
            200,
            headers: {'content-type': 'application/json'},
          ));
      final exchange = DefaultOAuth2AccessTokenResponseClient(httpClient: client);
      final response = await exchange.exchangeAuthorizationCode(
        registration: obtainRegistration(),
        code: 'code-1',
        codeVerifier: 'verifier',
      );
      runner.ensure(response.accessToken == 'access-1', 'access token parsed');
      runner.ensure(response.refreshToken == 'refresh-1', 'refresh token parsed');
      runner.ensure(response.expiresIn == const Duration(hours: 1), 'expiry parsed');
      final body = client.requests.single.body;
      runner.ensure(body.contains('grant_type=authorization_code'), 'grant type sent');
      runner.ensure(body.contains('code=code-1'), 'code sent');
      runner.ensure(body.contains('code_verifier=verifier'), 'PKCE verifier sent');
    });

    await runner.check('Refresh-token rotation replaces the stored token', () async {
      final client = _FakeHttpClient((request) => http.Response(
            jsonEncode({'access_token': 'access-2', 'refresh_token': 'refresh-2', 'expires_in': 60}),
            200,
            headers: {'content-type': 'application/json'},
          ));
      final exchange = DefaultOAuth2AccessTokenResponseClient(httpClient: client);
      final response = await exchange.refreshAccessToken(
        registration: obtainRegistration(),
        refreshToken: 'refresh-1',
      );
      runner.ensure(response.accessToken == 'access-2', 'new access token');
      runner.ensure(response.refreshToken == 'refresh-2', 'rotated refresh token');
      runner.ensure(client.requests.single.body.contains('grant_type=refresh_token'), 'refresh grant sent');
    });

    await runner.check('Refresh keeps the old token when the server does not rotate', () async {
      final client = _FakeHttpClient((request) => http.Response(
            jsonEncode({'access_token': 'access-3'}),
            200,
            headers: {'content-type': 'application/json'},
          ));
      final response = await DefaultOAuth2AccessTokenResponseClient(httpClient: client)
          .refreshAccessToken(registration: obtainRegistration(), refreshToken: 'refresh-1');
      runner.ensure(response.refreshToken == 'refresh-1', 'old refresh token retained');
    });

    await runner.expectThrows<OAuth2AuthorizationException>(
      'A token-endpoint protocol error becomes OAuth2AuthorizationException',
      () async {
        final client = _FakeHttpClient((request) => http.Response(
              jsonEncode({'error': 'invalid_grant', 'error_description': 'bad code'}),
              400,
              headers: {'content-type': 'application/json'},
            ));
        await DefaultOAuth2AccessTokenResponseClient(httpClient: client).exchangeAuthorizationCode(
          registration: obtainRegistration(),
          code: 'bad',
        );
      },
    );

    await runner.check('Token revocation posts the token', () async {
      final client = _FakeHttpClient((request) => http.Response('', 200));
      final registration = obtainRegistration(revocationUri: Uri.parse('https://provider.test/revoke'));
      await DefaultOAuth2TokenRevocationClient(httpClient: client).revoke(
        registration: registration,
        token: 'access-1',
        tokenTypeHint: 'access_token',
      );
      runner.ensure(client.requests.single.body.contains('token=access-1'), 'token sent');
    });

    await runner.expectThrows<OAuth2AuthorizationException>(
      'Revocation reports a non-2xx answer',
      () {
        final client = _FakeHttpClient((request) => http.Response('', 500));
        return DefaultOAuth2TokenRevocationClient(httpClient: client).revoke(
          registration: obtainRegistration(revocationUri: Uri.parse('https://provider.test/revoke')),
          token: 'access-1',
        );
      },
    );

    await runner.check('OAuth2AccessToken expiry helpers', () {
      final expired = OAuth2AccessToken(
        tokenValue: 't',
        expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
      );
      runner.ensure(expired.isExpired(), 'expired token reported');
      runner.ensure(!OAuth2AccessToken(tokenValue: 't').isExpired(), 'no expiry is not expired');
    });
  }

  Future<void> _introspection(CheckRunner runner) async {
    await runner.check('Opaque token introspection and authentication', () async {
      final client = _FakeHttpClient((request) => http.Response(
            jsonEncode({
              'active': true,
              'sub': 'alice',
              'scope': 'read',
              'roles': ['ROLE_USER'],
            }),
            200,
            headers: {'content-type': 'application/json'},
          ));
      final introspector = DefaultOpaqueTokenIntrospector(
        introspectionUri: Uri.parse('https://provider.test/introspect'),
        clientId: 'client-id',
        clientSecret: 'client-secret',
        httpClient: client,
      );
      final introspection = await introspector.introspect('opaque-1');
      runner.ensure(introspection.active, 'active');
      runner.ensure(introspection.subject == 'alice', 'subject');
      final authorities = introspection.authorities().map((a) => a.obtainAuthority()).toSet();
      runner.ensure(authorities.containsAll({'SCOPE_read', 'ROLE_USER'}), 'authorities');

      final provider = OpaqueTokenAuthenticationProvider(introspector: introspector);
      final authentication = await provider.authenticate(
        OpaqueTokenAuthenticationToken.unauthenticated('opaque-1'),
      );
      runner.ensure(authentication != null && authentication.isAuthenticated(), 'provider authenticates');
      runner.ensure(authentication!.obtainName() == 'alice', 'name from introspection');
      runner.ensure(client.requests.length == 2, 'each check introspects once');
    });

    await runner.expectThrows<BadCredentialsException>(
      'OpaqueTokenAuthenticationProvider rejects an inactive token',
      () async {
        final introspector = DefaultOpaqueTokenIntrospector(
          introspectionUri: Uri.parse('https://provider.test/introspect'),
          clientId: 'client-id',
          httpClient: _FakeHttpClient((request) => http.Response('{"active":false}', 200)),
        );
        await OpaqueTokenAuthenticationProvider(introspector: introspector)
            .authenticate(OpaqueTokenAuthenticationToken.unauthenticated('opaque-1'));
      },
    );
  }

  Future<void> _idTokens(CheckRunner runner) async {
    await runner.check('OidcIdToken exposes claims and fails closed on email verification', () {
      final token = OidcIdToken(
        tokenValue: 'raw',
        claims: JwtClaimsSet({
          'sub': 'alice',
          'iss': ISSUER,
          'email': 'alice@example.com',
          'email_verified': 'true',
          'nonce': 'n',
          'azp': 'client-id',
          'aud': ['client-id', 'other'],
        }),
      );
      runner.ensure(token.obtainSubject() == 'alice', 'subject');
      runner.ensure(token.obtainEmailVerified(), 'string true is verified');
      runner.ensure(token.obtainAuthorizedParty() == 'client-id', 'azp');
      runner.ensure(
        !OidcIdToken(tokenValue: 'raw', claims: JwtClaimsSet({'sub': 'alice'})).obtainEmailVerified(),
        'missing email_verified is false',
      );
    });

    await runner.check('DefaultOidcIdTokenValidator enforces nonce and azp', () {
      const validator = DefaultOidcIdTokenValidator();
      final token = OidcIdToken(
        tokenValue: 'raw',
        claims: JwtClaimsSet({'nonce': 'n', 'azp': 'client-id', 'aud': ['client-id']}),
      );
      runner.ensure(!validator.validate(token, expectedNonce: 'n', expectedAuthorizedParty: 'client-id').hasErrors(), 'valid');
      runner.ensure(validator.validate(token, expectedNonce: 'other').hasErrors(), 'wrong nonce');
      runner.ensure(validator.validate(token).hasErrors(), 'token nonce with no expected nonce');
      runner.ensure(validator.validate(token, expectedAuthorizedParty: 'wrong').hasErrors(), 'wrong azp');
      final multiAudience = OidcIdToken(
        tokenValue: 'raw',
        claims: JwtClaimsSet({'aud': ['a', 'b']}),
      );
      runner.ensure(
        validator.validate(multiAudience, expectedAuthorizedParty: 'a').hasErrors(),
        'multiple audiences require azp',
      );
    });
  }
}
