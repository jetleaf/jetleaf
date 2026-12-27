import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/src/oauth2/client/oauth2_client_registration.dart';
import 'package:jetleaf_security/src/oauth2/providers/apple_oauth2_provider.dart';
import 'package:jetleaf_security/src/oauth2/providers/google_oauth2_provider.dart';
import 'package:test/test.dart';

void main() {
  final redirectUri = Uri.parse('https://app.example.com/callback');

  group('provider presets', () {
    test('Google carries the OIDC issuer and JWKS from the provider', () {
      final provider = OAuth2ProviderConfiguration.google();

      expect(provider.name, 'google');
      expect(provider.issuerUri, GoogleOAuth2Provider.ISSUER);
      expect(provider.jwkSetUri, GoogleOAuth2Provider.DEFAULT_JWKS_URI);
      expect(provider.authorizationUri.toString(),
          'https://accounts.google.com/o/oauth2/v2/auth');
      expect(provider.tokenUri.toString(), 'https://oauth2.googleapis.com/token');
      expect(provider.authorizationRequestParameters['access_type'], 'offline');
    });

    test('Apple carries the OIDC issuer and form_post response mode', () {
      final provider = OAuth2ProviderConfiguration.apple();

      expect(provider.issuerUri, AppleOAuth2Provider.ISSUER);
      expect(provider.jwkSetUri, AppleOAuth2Provider.DEFAULT_JWKS_URI);
      expect(provider.authorizationRequestParameters['response_mode'],
          'form_post');
    });

    test('GitHub is not an OIDC provider', () {
      final provider = OAuth2ProviderConfiguration.github();

      expect(provider.issuerUri, isNull);
      expect(provider.jwkSetUri, isNull);
      expect(provider.userInfoUri.toString(), 'https://api.github.com/user');
    });

    test('registration factories default their scopes and ids', () {
      final google = OAuth2ClientRegistration.google(
        clientId: 'google-client',
        clientSecret: 'google-secret',
        redirectUri: redirectUri,
      );
      final apple = OAuth2ClientRegistration.apple(
        clientId: 'apple-client',
        clientSecret: 'apple-secret',
        redirectUri: redirectUri,
      );
      final github = OAuth2ClientRegistration.github(
        clientId: 'github-client',
        clientSecret: 'github-secret',
        redirectUri: redirectUri,
      );

      expect(google.registrationId, 'google');
      expect(google.scopes, {'openid', 'email', 'profile'});
      expect(apple.registrationId, 'apple');
      expect(apple.clientAuthenticationMethod,
          OAuth2ClientAuthenticationMethod.clientSecretPost);
      expect(github.registrationId, 'github');
      expect(github.scopes, {'read:user'});
      expect(github.provider.issuerUri, isNull);
    });

    test('scopes are unmodifiable', () {
      final registration = OAuth2ClientRegistration.google(
        clientId: 'c',
        clientSecret: 's',
        redirectUri: redirectUri,
      );

      expect(
        () => registration.scopes.add('admin'),
        throwsA(isA<UnsupportedError>()),
      );
    });
  });

  group('InMemoryOAuth2ClientRegistrationRepository', () {
    test('finds a registration by id', () async {
      final registration = OAuth2ClientRegistration.google(
        clientId: 'c',
        clientSecret: 's',
        redirectUri: redirectUri,
      );
      final repository =
          InMemoryOAuth2ClientRegistrationRepository([registration]);

      expect(
        await repository.findByRegistrationId('google'),
        registration,
      );
    });

    test('returns null for an unknown id', () async {
      final repository = InMemoryOAuth2ClientRegistrationRepository(const []);

      expect(await repository.findByRegistrationId('missing'), isNull);
    });

    test('rejects duplicate registration ids', () {
      final first = OAuth2ClientRegistration.github(
        clientId: 'a',
        clientSecret: 's',
        redirectUri: redirectUri,
      );
      final second = OAuth2ClientRegistration.github(
        clientId: 'b',
        clientSecret: 's',
        redirectUri: redirectUri,
      );

      expect(
        () => InMemoryOAuth2ClientRegistrationRepository([first, second]),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });
}
