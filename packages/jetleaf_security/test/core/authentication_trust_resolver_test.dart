import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:test/test.dart';

class _RememberMeToken extends UsernamePasswordAuthenticationToken
    implements RememberMeAuthentication {
  _RememberMeToken() : super.authenticated(principal: 'remembered');
}

class _RememberMeSubclass extends _RememberMeToken {}

class _SubAnonymousToken extends AnonymousAuthenticationToken {
  _SubAnonymousToken() : super();
}

void main() {
  const resolver = AuthenticationTrustResolverImpl();

  group('AuthenticationTrustResolver', () {
    test('null authentication is anonymous', () {
      expect(resolver.isAnonymous(null), isTrue);
      expect(resolver.isRememberMe(null), isFalse);
      expect(resolver.isFullyAuthenticated(null), isFalse);
    });

    test('an anonymous token is not fully authenticated', () {
      final token = AnonymousAuthenticationToken();

      expect(token.isAuthenticated(), isTrue);
      expect(resolver.isAnonymous(token), isTrue);
      expect(resolver.isFullyAuthenticated(token), isFalse);
    });

    test('a real authenticated token is fully authenticated', () {
      final token = UsernamePasswordAuthenticationToken.authenticated(
        principal: 'alice',
      );

      expect(resolver.isAnonymous(token), isFalse);
      expect(resolver.isFullyAuthenticated(token), isTrue);
    });

    test('revoking trust makes a token no longer fully authenticated', () {
      final token = UsernamePasswordAuthenticationToken.authenticated(
        principal: 'alice',
      );
      token.updateAuthenticated(false);

      expect(resolver.isFullyAuthenticated(token), isFalse);
    });

    test('a subclass of an anonymous token is still anonymous', () {
      expect(resolver.isAnonymous(_SubAnonymousToken()), isTrue);
    });

    test('the remember-me marker classifies subclasses', () {
      expect(resolver.isRememberMe(_RememberMeToken()), isTrue);
      expect(resolver.isRememberMe(_RememberMeSubclass()), isTrue);
      expect(resolver.isFullyAuthenticated(_RememberMeSubclass()), isFalse);
    });

    test('a remember-me predicate classifies subclasses', () {
      final matcherResolver = AuthenticationTrustResolverImpl(
        rememberMeTokenMatchers: [(authentication) => authentication is _RememberMeToken],
      );

      expect(matcherResolver.isRememberMe(_RememberMeSubclass()), isTrue);
    });

    test('a registered exact type is still honored', () {
      final typeResolver = AuthenticationTrustResolverImpl(
        rememberMeTokenTypes: [_RememberMeToken],
      );

      expect(typeResolver.isRememberMe(_RememberMeToken()), isTrue);
    });
  });
}
