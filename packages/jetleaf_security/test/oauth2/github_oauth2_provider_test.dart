import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/oauth2.dart';
import 'package:test/test.dart';

void main() {
  const accessToken = 'gh-token';

  GitHubOAuth2Provider provider(
    http.Response response, {
    Set<String> requiredScopes = const {},
    GitHubUserInfoValidator? validator,
  }) =>
      GitHubOAuth2Provider(
        httpClient: MockClient((request) async {
          expect(request.headers['Authorization'], 'Bearer $accessToken');
          return response;
        }),
        requiredScopes: requiredScopes,
        userInfoValidator: validator,
      );

  group('GitHubOAuth2Provider', () {
    test('a 200 userinfo response builds a principal', () async {
      final authentication = await provider(
        http.Response('{"id": 7, "login": "alice", "email": "alice@example.com"}', 200),
      ).authenticateAccessToken(accessToken);

      expect(authentication.obtainName(), 'alice');
      expect(authentication.user.email, 'alice@example.com');
      expect(authentication.user.emailVerified, isFalse);
    });

    test('a token missing a required scope is rejected', () async {
      await expectLater(
        provider(
          http.Response('{"id": 7, "login": "alice"}', 200, headers: {
            'x-oauth-scopes': 'read:user',
          }),
          requiredScopes: {'read:user', 'user:email'},
        ).authenticateAccessToken(accessToken),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('a missing scope header cannot satisfy a requirement', () async {
      await expectLater(
        provider(
          http.Response('{"id": 7, "login": "alice"}', 200),
          requiredScopes: {'read:user'},
        ).authenticateAccessToken(accessToken),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('granted scopes satisfy the requirement', () async {
      final authentication = await provider(
        http.Response('{"id": 7, "login": "alice"}', 200, headers: {
          'x-oauth-scopes': 'repo, read:user',
        }),
        requiredScopes: {'read:user'},
      ).authenticateAccessToken(accessToken);

      expect(authentication.obtainName(), 'alice');
    });

    test('a non-string email is rejected without a cast error', () async {
      await expectLater(
        provider(http.Response('{"id": 7, "login": "alice", "email": 42}', 200))
            .authenticateAccessToken(accessToken),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('malformed JSON is reported as bad credentials', () async {
      await expectLater(
        provider(http.Response('not-json', 200)).authenticateAccessToken(accessToken),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('a non-object payload is rejected', () async {
      await expectLater(
        provider(http.Response('[1, 2, 3]', 200)).authenticateAccessToken(accessToken),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('a non-200 response is rejected', () async {
      await expectLater(
        provider(http.Response('{"id": 7}', 401)).authenticateAccessToken(accessToken),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('an empty access token is rejected before any request', () async {
      final providerWithClient = GitHubOAuth2Provider(
        httpClient: MockClient((request) async => fail('no request expected')),
      );

      await expectLater(
        providerWithClient.authenticateAccessToken(''),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('a custom validator is consulted and can reject', () async {
      var called = false;
      final rejecting = _RejectingValidator(() => called = true);

      await expectLater(
        provider(
          http.Response('{"id": 7, "login": "alice"}', 200),
          validator: rejecting,
        ).authenticateAccessToken(accessToken),
        throwsA(isA<AuthenticationException>()),
      );
      expect(called, isTrue);
    });
  });
}

final class _RejectingValidator implements GitHubUserInfoValidator {
  final void Function() onValidate;

  _RejectingValidator(this.onValidate);

  @override
  void validate(http.Response response) {
    onValidate();
    throw BadCredentialsException('rejected by the test validator');
  }
}
