import 'package:jetleaf_security/src/oauth2/client/oauth2_authorized_client.dart';
import 'package:test/test.dart';

import './test_support.dart';

void main() {
  final registration = testRegistration();
  final issuedAt = DateTime.utc(2026, 1, 1, 12);

  group('OAuth2AccessToken', () {
    test('is expired at or after its expiry', () {
      final token = OAuth2AccessToken(
        tokenValue: 'token',
        issuedAt: issuedAt,
        expiresAt: issuedAt.add(const Duration(minutes: 5)),
      );

      expect(token.isExpired(now: issuedAt.add(const Duration(minutes: 4))),
          isFalse);
      expect(token.isExpired(now: issuedAt.add(const Duration(minutes: 5))),
          isTrue);
      expect(token.isValid(now: issuedAt), isTrue);
    });

    test('honours clock skew', () {
      final token = OAuth2AccessToken(
        tokenValue: 'token',
        issuedAt: issuedAt,
        expiresAt: issuedAt.add(const Duration(minutes: 5)),
      );

      expect(
        token.isExpired(
          now: issuedAt.add(const Duration(minutes: 5, seconds: 10)),
          clockSkew: const Duration(seconds: 30),
        ),
        isFalse,
      );
    });

    test('a token without expiry is never expired', () {
      final token = OAuth2AccessToken(tokenValue: 'token', issuedAt: issuedAt);

      expect(token.isExpired(now: DateTime.utc(2100)), isFalse);
    });

    test('equality excludes the token value', () {
      final first = OAuth2AccessToken(
        tokenValue: 'a',
        issuedAt: issuedAt,
        scopes: const {'read'},
      );
      final second = OAuth2AccessToken(
        tokenValue: 'b',
        issuedAt: issuedAt,
        scopes: const {'read'},
      );

      expect(first, second);
      expect(first.hashCode, second.hashCode);
    });
  });

  group('OAuth2AuthorizedClient', () {
    final accessToken = OAuth2AccessToken(tokenValue: 'access', issuedAt: issuedAt);
    final refreshToken =
        OAuth2RefreshToken(tokenValue: 'refresh', issuedAt: issuedAt);

    test('withTokens replaces the access token and keeps the refresh token',
        () {
      final client = OAuth2AuthorizedClient(
        registration: registration,
        principalName: 'alice',
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
      final renewed = OAuth2AccessToken(tokenValue: 'new', issuedAt: issuedAt);

      final updated = client.withTokens(accessToken: renewed);

      expect(updated.accessToken, renewed);
      expect(updated.refreshToken, refreshToken);
      expect(updated.principalName, 'alice');
    });

    test('withTokens accepts a rotated refresh token', () {
      final client = OAuth2AuthorizedClient(
        registration: registration,
        principalName: 'alice',
        accessToken: accessToken,
      );
      final rotated =
          OAuth2RefreshToken(tokenValue: 'rotated', issuedAt: issuedAt);

      expect(client.withTokens(accessToken: accessToken, refreshToken: rotated)
          .refreshToken, rotated);
    });
  });

  group('InMemoryOAuth2AuthorizedClientRepository', () {
    test('saves, loads and removes by registration and principal', () async {
      final repository = InMemoryOAuth2AuthorizedClientRepository();
      final client = OAuth2AuthorizedClient(
        registration: registration,
        principalName: 'alice',
        accessToken: OAuth2AccessToken(tokenValue: 'access', issuedAt: issuedAt),
      );

      await repository.save(client);
      expect(await repository.load('test', 'alice'), client);
      expect(await repository.load('test', 'bob'), isNull);

      await repository.remove('test', 'alice');
      expect(await repository.load('test', 'alice'), isNull);
    });

    test('saving again replaces the previous entry', () async {
      final repository = InMemoryOAuth2AuthorizedClientRepository();
      final first = OAuth2AuthorizedClient(
        registration: registration,
        principalName: 'alice',
        accessToken: OAuth2AccessToken(tokenValue: 'one', issuedAt: issuedAt),
      );
      final second = OAuth2AuthorizedClient(
        registration: registration,
        principalName: 'alice',
        accessToken: OAuth2AccessToken(tokenValue: 'two', issuedAt: issuedAt),
      );

      await repository.save(first);
      await repository.save(second);

      expect(await repository.load('test', 'alice'), second);
    });

    test('removing an unknown entry is a no-op', () async {
      final repository = InMemoryOAuth2AuthorizedClientRepository();

      await repository.remove('none', 'nobody');
    });
  });
}
