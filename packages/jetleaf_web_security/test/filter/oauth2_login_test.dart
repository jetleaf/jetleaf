import 'package:jetleaf_core/lang.dart' show UnsupportedOperationException;
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';
import './authentication_test_support.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

const String _ISSUER = 'https://issuer.example.com';
const String _CLIENT_ID = 'client-123';

final JwtSecretKey _signingKey =
    JwtSecretKey.fromString('a-test-secret-long-enough-for-hmac');

OAuth2ClientRegistration _registration({
  String registrationId = 'test',
  Set<String> scopes = const {'openid', 'profile', 'email'},
}) =>
    OAuth2ClientRegistration(
      registrationId: registrationId,
      clientId: _CLIENT_ID,
      clientSecret: 'client-secret',
      redirectUri: Uri.parse(
        'https://app.example.com/login/oauth2/code/$registrationId',
      ),
      provider: OAuth2ProviderConfiguration(
        name: 'test',
        authorizationUri: Uri.parse('$_ISSUER/authorize'),
        tokenUri: Uri.parse('$_ISSUER/token'),
        issuerUri: _ISSUER,
      ),
      scopes: scopes,
    );

/// A locally signed ID token, so no key material leaves the test.
String _signedIdToken({
  String? nonce,
  String subject = 'user-1',
  String audience = _CLIENT_ID,
  Duration expiresIn = const Duration(minutes: 5),
}) {
  final encoder = DartJwtEncoder(
    signingKey: _signingKey,
    algorithm: JwsAlgorithms.HS256,
    issuer: _ISSUER,
  );
  return encoder.encode(
    JwtClaimsSet({
      'sub': subject,
      'aud': audience,
      'iss': _ISSUER,
      'nonce': ?nonce,
      'name': 'Alice',
      'email': 'alice@example.com',
      'email_verified': true,
    }),
    expiresIn: expiresIn,
  );
}

OAuth2IdTokenValidator _idTokenValidator(OAuth2ClientRegistration registration) =>
    DefaultOAuth2IdTokenValidator.forRegistration(
      registration,
      jwtDecoder: DartJwtDecoder.withKey(_signingKey),
    );

final class _TokenRequest {
  final OAuth2ClientRegistration registration;
  final String code;
  final String? codeVerifier;
  final Uri? redirectUri;
  final String? expectedNonce;
  final String? expectedAuthorizedParty;

  const _TokenRequest(
    this.registration,
    this.code,
    this.codeVerifier,
    this.redirectUri,
    this.expectedNonce,
    this.expectedAuthorizedParty,
  );
}

final class _FakeTokenResponseClient implements OAuth2AccessTokenResponseClient {
  final OAuth2TokenResponse Function() respond;
  final List<_TokenRequest> requests = [];

  _FakeTokenResponseClient(this.respond);

  @override
  Future<OAuth2TokenResponse> exchangeAuthorizationCode({
    required OAuth2ClientRegistration registration,
    required String code,
    String? codeVerifier,
    Uri? redirectUri,
    String? expectedNonce,
    String? expectedAuthorizedParty,
    Map<String, String> additionalParameters = const {},
  }) async {
    requests.add(_TokenRequest(
      registration,
      code,
      codeVerifier,
      redirectUri,
      expectedNonce,
      expectedAuthorizedParty,
    ));
    return respond();
  }

  @override
  Future<OAuth2TokenResponse> refreshAccessToken({
    required OAuth2ClientRegistration registration,
    required String refreshToken,
    Set<String>? scopes,
    String? expectedNonce,
    String? expectedAuthorizedParty,
    Map<String, String> additionalParameters = const {},
  }) =>
      throw UnsupportedOperationException('refresh is not part of the login flow');
}

final class _RecordingSuccessHandler implements AuthenticationSuccessHandler {
  Authentication? authentication;

  @override
  Future<void> onAuthenticationSuccess(
    ServerHttpRequest request,
    ServerHttpResponse response,
    Authentication authentication,
  ) async {
    this.authentication = authentication;
  }
}

final class _RecordingFailureHandler implements AuthenticationFailureHandler {
  AuthenticationException? exception;

  @override
  Future<void> onAuthenticationFailure(
    ServerHttpRequest request,
    ServerHttpResponse response,
    AuthenticationException exception,
  ) async {
    this.exception = exception;
  }
}

final class _RecordingSessionStrategy implements SessionAuthenticationStrategy {
  Authentication? authentication;

  @override
  Future<void> onAuthentication(
    Authentication authentication,
    ServerHttpRequest request,
    ServerHttpResponse response,
  ) async {
    this.authentication = authentication;
  }
}

ParameterRequest _authorizationRequest(HttpSession session, String registrationId) =>
    ParameterRequest(
      method: HttpMethod.GET,
      path: '/oauth2/authorization/$registrationId',
      session: session,
    );

ParameterRequest _callbackRequest(
  HttpSession session, {
  required String code,
  required String state,
}) =>
    ParameterRequest(
      method: HttpMethod.GET,
      path: '/login/oauth2/code/test',
      session: session,
      parameters: {
        'code': [code],
        'state': [state],
      },
    );

Future<Uri> _beginAuthorization({
  required HttpSession session,
  required OAuth2ClientRegistration registration,
  OAuth2AuthorizationRequestRepository? repository,
  bool usePkce = true,
  Set<String>? scopes,
}) async {
  final response = RedirectingResponse();
  final filter = OAuth2AuthorizationRequestRedirectFilter(
    clientRegistrationRepository:
        InMemoryOAuth2ClientRegistrationRepository([registration]),
    authorizationRequestRepository:
        repository ?? HttpSessionOAuth2AuthorizationRequestRepository(),
    usePkce: usePkce,
    scopes: scopes,
  );
  await filter.doFilter(
    _authorizationRequest(session, registration.registrationId),
    response,
    RecordingFilterChain(),
  );
  return Uri.parse(response.redirectedTo!);
}

void main() {
  group('OAuth2AuthorizationRequestRedirectFilter', () {
    test('redirects with state, PKCE and nonce and stores the pending request',
        () async {
      final session = HttpSession.create();
      final registration = _registration();
      final repository = HttpSessionOAuth2AuthorizationRequestRepository();

      final authorization = await _beginAuthorization(
        session: session,
        registration: registration,
        repository: repository,
      );

      expect(authorization.host, 'issuer.example.com');
      expect(authorization.path, '/authorize');
      expect(authorization.queryParameters['client_id'], _CLIENT_ID);
      expect(authorization.queryParameters['response_type'], 'code');
      expect(authorization.queryParameters['redirect_uri'],
          registration.redirectUri.toString());
      expect(authorization.queryParameters['scope'], 'openid profile email');
      expect(authorization.queryParameters['state'], isNotEmpty);
      expect(authorization.queryParameters['code_challenge'], isNotEmpty);
      expect(authorization.queryParameters['code_challenge_method'], 'S256');
      expect(authorization.queryParameters['nonce'], isNotEmpty);

      final state = authorization.queryParameters['state']!;
      final pending = await repository.load(state, _authorizationRequest(session, 'test'));
      expect(pending, isNotNull);
      expect(pending!.state, state);

      final stored =
          await HttpSessionOAuth2AuthorizationStateStore(_authorizationRequest(session, 'test'))
              .consume(state);
      expect(stored, isNotNull);
      expect(stored!.codeVerifier, isNotEmpty);
      expect(stored.nonce, authorization.queryParameters['nonce']);
    });

    test('pkce can be disabled', () async {
      final session = HttpSession.create();
      final authorization = await _beginAuthorization(
        session: session,
        registration: _registration(),
        usePkce: false,
      );

      expect(authorization.queryParameters.containsKey('code_challenge'), isFalse);
      expect(authorization.queryParameters.containsKey('code_challenge_method'), isFalse);
    });

    test('configured scopes replace the registration scopes', () async {
      final authorization = await _beginAuthorization(
        session: HttpSession.create(),
        registration: _registration(),
        scopes: const {'openid'},
      );

      expect(authorization.queryParameters['scope'], 'openid');
    });

    test('an unknown registration writes a 400 without touching the chain',
        () async {
      final response = RedirectingResponse();
      final chain = RecordingFilterChain();
      final filter = OAuth2AuthorizationRequestRedirectFilter(
        clientRegistrationRepository:
            InMemoryOAuth2ClientRegistrationRepository([_registration()]),
        authorizationRequestRepository:
            HttpSessionOAuth2AuthorizationRequestRepository(),
      );

      await filter.doFilter(
        _authorizationRequest(HttpSession.create(), 'missing'),
        response,
        chain,
      );

      expect(response.status, HttpStatus.BAD_REQUEST);
      expect(response.obtainBodyAsString(), contains('Unknown OAuth2 registration id'));
      expect(chain.called, isFalse);
    });

    test('the bare base URI uses the default registration id', () async {
      final response = RedirectingResponse();
      final filter = OAuth2AuthorizationRequestRedirectFilter(
        clientRegistrationRepository:
            InMemoryOAuth2ClientRegistrationRepository([_registration()]),
        authorizationRequestRepository:
            HttpSessionOAuth2AuthorizationRequestRepository(),
        defaultRegistrationId: 'test',
      );

      await filter.doFilter(
        ParameterRequest(
          method: HttpMethod.GET,
          path: '/oauth2/authorization',
          session: HttpSession.create(),
        ),
        response,
        RecordingFilterChain(),
      );

      expect(response.redirectedTo, contains('https://issuer.example.com/authorize'));
    });

    test('the bare base URI without a registration writes a 400', () async {
      final response = RedirectingResponse();
      final chain = RecordingFilterChain();
      final filter = OAuth2AuthorizationRequestRedirectFilter(
        clientRegistrationRepository:
            InMemoryOAuth2ClientRegistrationRepository([_registration()]),
        authorizationRequestRepository:
            HttpSessionOAuth2AuthorizationRequestRepository(),
      );

      await filter.doFilter(
        ParameterRequest(
          method: HttpMethod.GET,
          path: '/oauth2/authorization',
          session: HttpSession.create(),
        ),
        response,
        chain,
      );

      expect(response.status, HttpStatus.BAD_REQUEST);
      expect(chain.called, isFalse);
    });

    test('a non-GET request continues down the chain', () async {
      final chain = RecordingFilterChain();
      final filter = OAuth2AuthorizationRequestRedirectFilter(
        clientRegistrationRepository:
            InMemoryOAuth2ClientRegistrationRepository([_registration()]),
        authorizationRequestRepository:
            HttpSessionOAuth2AuthorizationRequestRepository(),
      );

      await filter.doFilter(
        ParameterRequest(
          method: HttpMethod.POST,
          path: '/oauth2/authorization/test',
          session: HttpSession.create(),
        ),
        RedirectingResponse(),
        chain,
      );

      expect(chain.called, isTrue);
    });
  });

  group('HttpSessionOAuth2AuthorizationRequestRepository', () {
    test('save, load and remove are keyed by state and remove is one-time',
        () async {
      final session = HttpSession.create();
      final request = _authorizationRequest(session, 'test');
      final repository = HttpSessionOAuth2AuthorizationRequestRepository();
      final pending = OAuth2AuthorizationRequest(
        authorizationUri: Uri.parse('https://issuer.example.com/authorize?state=s1'),
        registrationId: 'test',
        state: 's1',
      );

      await repository.save(pending, request);
      expect((await repository.load('s1', request))?.state, 's1');
      expect((await repository.remove('s1', request))?.state, 's1');
      expect(await repository.load('s1', request), isNull);
      expect(await repository.remove('s1', request), isNull);
    });
  });

  group('HttpSessionOAuth2AuthorizedClientRepository', () {
    test('save, load and remove are keyed by registration and principal',
        () async {
      final session = HttpSession.create();
      final request = _authorizationRequest(session, 'test');
      final repository = HttpSessionOAuth2AuthorizedClientRepository(request);
      final client = OAuth2AuthorizedClient(
        registration: _registration(),
        principalName: 'alice',
        accessToken: OAuth2AccessToken(tokenValue: 'access-1'),
      );

      await repository.save(client);
      expect(
        (await repository.load('test', 'alice'))?.accessToken.tokenValue,
        'access-1',
      );
      await repository.remove('test', 'alice');
      expect(await repository.load('test', 'alice'), isNull);
    });
  });

  group('OAuth2LoginAuthenticationFilter', () {
    late HttpSession session;
    late OAuth2ClientRegistration registration;
    late OAuth2AuthorizationRequestRepository requestRepository;
    late _RecordingSuccessHandler success;
    late _RecordingFailureHandler failure;
    late OAuth2AuthorizedClientRepository authorizedClients;

    setUp(() {
      session = HttpSession.create();
      registration = _registration();
      requestRepository = HttpSessionOAuth2AuthorizationRequestRepository();
      success = _RecordingSuccessHandler();
      failure = _RecordingFailureHandler();
      authorizedClients = InMemoryOAuth2AuthorizedClientRepository();
    });

    OAuth2LoginAuthenticationFilter build(
      _FakeTokenResponseClient tokenClient, {
      OAuth2UserAuthoritiesMapper? authoritiesMapper,
      SessionAuthenticationStrategy? sessionStrategy,
    }) =>
        OAuth2LoginAuthenticationFilter(
          clientRegistrationRepository:
              InMemoryOAuth2ClientRegistrationRepository([registration]),
          authorizationRequestRepository: requestRepository,
          accessTokenResponseClient: tokenClient,
          idTokenValidator: _idTokenValidator(registration),
          authorizedClientRepository: authorizedClients,
          authoritiesMapper: authoritiesMapper,
          successHandler: success,
          failureHandler: failure,
          sessionAuthenticationStrategy: sessionStrategy,
        );

    test('a successful callback authenticates and binds to the session',
        () async {
      final sessionStrategy = _RecordingSessionStrategy();
      final authorization = await _beginAuthorization(
        session: session,
        registration: registration,
        repository: requestRepository,
      );
      final nonce = authorization.queryParameters['nonce'];
      final state = authorization.queryParameters['state']!;
      final tokenClient = _FakeTokenResponseClient(
        () => OAuth2TokenResponse(
          accessToken: 'access-1',
          refreshToken: 'refresh-1',
          expiresIn: const Duration(minutes: 5),
          scopes: const {'openid', 'profile'},
          idToken: _signedIdToken(nonce: nonce),
        ),
      );
      final filter = build(tokenClient, sessionStrategy: sessionStrategy);
      final request = _callbackRequest(session, code: 'code-1', state: state);

      await SecurityContextHolder.runWithContext(() async {
        await filter.doFilter(
          request,
          RedirectingResponse(),
          RecordingFilterChain(),
        );
        expect(
          SecurityContextHolder.obtainContext().authentication,
          isA<OAuth2AuthenticationToken>(),
        );
      });

      expect(failure.exception, isNull);
      expect(success.authentication, isA<OAuth2AuthenticationToken>());
      expect(
        sessionStrategy.authentication,
        isA<OAuth2AuthenticationToken>(),
      );

      final saved = await authorizedClients.load('test', 'Alice');
      expect(saved, isNotNull);
      expect(saved!.accessToken.tokenValue, 'access-1');
      expect(saved.refreshToken?.tokenValue, 'refresh-1');

      final exchange = tokenClient.requests.single;
      expect(exchange.code, 'code-1');
      expect(exchange.codeVerifier, isNotEmpty);
      expect(exchange.expectedNonce, nonce);
      expect(exchange.expectedAuthorizedParty, _CLIENT_ID);
      expect(exchange.redirectUri, registration.redirectUri);
    });

    test('the callback consumes the state once and rejects a replay', () async {
      final authorization = await _beginAuthorization(
        session: session,
        registration: registration,
        repository: requestRepository,
      );
      final state = authorization.queryParameters['state']!;
      final tokenClient = _FakeTokenResponseClient(
        () => OAuth2TokenResponse(
          accessToken: 'access-1',
          idToken: _signedIdToken(nonce: authorization.queryParameters['nonce']),
        ),
      );
      final filter = build(tokenClient);
      final request = _callbackRequest(session, code: 'code-1', state: state);

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(request, RedirectingResponse(), RecordingFilterChain()),
      );
      expect(success.authentication, isNotNull);
      expect(failure.exception, isNull);

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(request, RedirectingResponse(), RecordingFilterChain()),
      );
      expect(failure.exception, isA<OAuth2AuthorizationException>());
      expect(tokenClient.requests, hasLength(1));
    });

    test('a forged state fails without redeeming the code', () async {
      await _beginAuthorization(
        session: session,
        registration: registration,
        repository: requestRepository,
      );
      final tokenClient = _FakeTokenResponseClient(
        () => OAuth2TokenResponse(accessToken: 'access-1'),
      );
      final filter = build(tokenClient);

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(
          _callbackRequest(session, code: 'code-1', state: 'forged'),
          RedirectingResponse(),
          RecordingFilterChain(),
        ),
      );

      expect(failure.exception, isA<OAuth2AuthorizationException>());
      expect(success.authentication, isNull);
      expect(tokenClient.requests, isEmpty);
    });

    test('an invalid ID token fails through the failure handler', () async {
      final authorization = await _beginAuthorization(
        session: session,
        registration: registration,
        repository: requestRepository,
      );
      final state = authorization.queryParameters['state']!;
      final tokenClient = _FakeTokenResponseClient(
        () => OAuth2TokenResponse(
          accessToken: 'access-1',
          idToken: _signedIdToken(nonce: 'not-the-stored-nonce'),
        ),
      );
      final filter = build(tokenClient);

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(
          _callbackRequest(session, code: 'code-1', state: state),
          RedirectingResponse(),
          RecordingFilterChain(),
        ),
      );

      expect(failure.exception, isA<OAuth2AuthorizationException>());
      expect(
        (failure.exception as OAuth2AuthorizationException).errorCode,
        'invalid_token',
      );
      expect(success.authentication, isNull);
    });

    test('authorities map scopes through the injectable mapper', () async {
      final authorization = await _beginAuthorization(
        session: session,
        registration: registration,
        repository: requestRepository,
      );
      final state = authorization.queryParameters['state']!;
      final tokenClient = _FakeTokenResponseClient(
        () => OAuth2TokenResponse(
          accessToken: 'access-1',
          scopes: const {'openid', 'profile'},
          idToken: _signedIdToken(nonce: authorization.queryParameters['nonce']),
        ),
      );
      final filter = build(
        tokenClient,
        authoritiesMapper: SimpleOAuth2UserAuthoritiesMapper(
          additionalAuthorities: {const SimpleGrantedAuthority('ROLE_ADMIN')},
        ),
      );

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(
          _callbackRequest(session, code: 'code-1', state: state),
          RedirectingResponse(),
          RecordingFilterChain(),
        ),
      );

      final auth = success.authentication!;
      final authorities =
          auth.obtainAuthorities().map((a) => a.obtainAuthority()).toSet();
      expect(authorities, containsAll(<String>['SCOPE_openid', 'SCOPE_profile', 'ROLE_ADMIN']));
    });

    test('a provider error callback goes to the failure handler', () async {
      final filter = build(
        _FakeTokenResponseClient(
          () => OAuth2TokenResponse(accessToken: 'access-1'),
        ),
      );
      final request = ParameterRequest(
        method: HttpMethod.GET,
        path: '/login/oauth2/code/test',
        session: session,
        parameters: {
          'error': ['access_denied'],
          'error_description': ['The user denied access'],
        },
      );

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(request, RedirectingResponse(), RecordingFilterChain()),
      );

      expect(failure.exception, isA<OAuth2AuthorizationException>());
      expect(
        (failure.exception as OAuth2AuthorizationException).errorCode,
        'access_denied',
      );
      expect(success.authentication, isNull);
    });

    test('a non-callback request continues down the chain', () async {
      final chain = RecordingFilterChain();
      final filter = build(
        _FakeTokenResponseClient(
          () => OAuth2TokenResponse(accessToken: 'access-1'),
        ),
      );

      await filter.doFilter(
        ParameterRequest(
          method: HttpMethod.GET,
          path: '/orders',
          session: session,
        ),
        RedirectingResponse(),
        chain,
      );

      expect(chain.called, isTrue);
    });
  });
}
