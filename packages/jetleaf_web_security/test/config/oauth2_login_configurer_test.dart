import 'package:jetleaf_core/lang.dart' show IllegalStateException;
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/oauth2.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

const String _ISSUER = 'https://issuer.example.com';
const String _CLIENT_ID = 'client-123';

OAuth2ClientRegistration _registration() => OAuth2ClientRegistration(
      registrationId: 'test',
      clientId: _CLIENT_ID,
      clientSecret: 'client-secret',
      redirectUri:
          Uri.parse('https://app.example.com/login/oauth2/code/test'),
      provider: OAuth2ProviderConfiguration(
        name: 'test',
        authorizationUri: Uri.parse('$_ISSUER/authorize'),
        tokenUri: Uri.parse('$_ISSUER/token'),
        issuerUri: _ISSUER,
      ),
      scopes: const {'openid', 'profile'},
    );

void main() {
  group('OAuth2LoginConfigurer DSL', () {
    test('HttpSecurity registers the configurer by default', () {
      expect(
        HttpSecurity().obtainConfigurers().whereType<OAuth2LoginConfigurer>(),
        hasLength(1),
      );
    });

    test('oauth2Login wires both filters and an entry point', () {
      final registrations =
          InMemoryOAuth2ClientRegistrationRepository([_registration()]);
      final chain = (HttpSecurity()
            ..oauth2Login((oauth2) {
              oauth2.clientRegistrationRepository(registrations);
              oauth2.defaultRegistrationId('test');
            }))
          .build();

      final redirect = chain.filters
          .whereType<OAuth2AuthorizationRequestRedirectFilter>()
          .single;
      expect(redirect.clientRegistrationRepository, same(registrations));
      expect(redirect.defaultRegistrationId, 'test');
      expect(redirect.usePkce, isTrue);
      expect(
        redirect.authorizationRequestRepository,
        isA<HttpSessionOAuth2AuthorizationRequestRepository>(),
      );

      final callback =
          chain.filters.whereType<OAuth2LoginAuthenticationFilter>().single;
      expect(callback.clientRegistrationRepository, same(registrations));
      expect(callback.redirectUriTemplate, '/login/oauth2/code/{registrationId}');
      expect(
        callback.sessionAuthenticationStrategy,
        isA<ChangeSessionIdAuthenticationStrategy>(),
      );

      final translation =
          chain.filters.whereType<ExceptionTranslationFilter>().single;
      final entryPoint = translation.authenticationEntryPoint;
      expect(entryPoint, isA<LoginUrlAuthenticationEntryPoint>());
      expect(
        (entryPoint as LoginUrlAuthenticationEntryPoint).loginFormUrl,
        '/oauth2/authorization/test',
      );
    });

    test('every collaborator can be replaced', () {
      final registrations =
          InMemoryOAuth2ClientRegistrationRepository([_registration()]);
      final authorizedClients = InMemoryOAuth2AuthorizedClientRepository();
      final requestRepository =
          HttpSessionOAuth2AuthorizationRequestRepository();
      final stateStore = InMemoryOAuth2AuthorizationStateStore();
      final tokenClient = DefaultOAuth2AccessTokenResponseClient();
      final authoritiesMapper = SimpleOAuth2UserAuthoritiesMapper(
        additionalAuthorities: {const SimpleGrantedAuthority('ROLE_USER')},
      );
      final success = SavedRequestAwareAuthenticationSuccessHandler(
        defaultTargetUrl: '/done',
      );
      final failure = SimpleUrlAuthenticationFailureHandler('/failed');

      final chain = (HttpSecurity()
            ..oauth2Login((oauth2) {
              oauth2.clientRegistrationRepository(registrations);
              oauth2.authorizedClientRepository(authorizedClients);
              oauth2.authorizationRequestRepository(requestRepository);
              oauth2.authorizationStateStore(stateStore);
              oauth2.accessTokenResponseClient(tokenClient);
              oauth2.userAuthoritiesMapper(authoritiesMapper);
              oauth2.successHandler(success);
              oauth2.failureHandler(failure);
              oauth2.authorizationRequestBaseUri('/auth');
              oauth2.redirectionEndpointBaseUri('/cb');
              oauth2.scopes({'openid'});
              oauth2.pkce(false);
              oauth2.loginPage('/signin');
            }))
          .build();

      final redirect = chain.filters
          .whereType<OAuth2AuthorizationRequestRedirectFilter>()
          .single;
      expect(redirect.authorizationRequestBaseUri, '/auth');
      expect(redirect.scopes, {'openid'});
      expect(redirect.usePkce, isFalse);
      expect(redirect.authorizationStateStore, same(stateStore));

      final callback =
          chain.filters.whereType<OAuth2LoginAuthenticationFilter>().single;
      expect(callback.authorizedClientRepository, same(authorizedClients));
      expect(callback.authorizationRequestRepository, same(requestRepository));
      expect(callback.authorizationStateStore, same(stateStore));
      expect(callback.accessTokenResponseClient, same(tokenClient));
      expect(callback.authoritiesMapper, same(authoritiesMapper));
      expect(callback.successHandler, same(success));
      expect(callback.failureHandler, same(failure));
      expect(callback.redirectUriTemplate, '/cb/{registrationId}');

      final translation =
          chain.filters.whereType<ExceptionTranslationFilter>().single;
      expect(
        (translation.authenticationEntryPoint
                as LoginUrlAuthenticationEntryPoint)
            .loginFormUrl,
        '/signin',
      );
    });

    test('stateless chains use the null session strategy', () {
      final chain = (HttpSecurity()
            ..sessionManagement((session) =>
                session.sessionCreationPolicy(SessionCreationPolicy.stateless))
            ..oauth2Login((oauth2) {
              oauth2.clientRegistrationRepository(
                InMemoryOAuth2ClientRegistrationRepository([_registration()]),
              );
            }))
          .build();

      final callback =
          chain.filters.whereType<OAuth2LoginAuthenticationFilter>().single;
      expect(
        callback.sessionAuthenticationStrategy,
        isA<NullAuthenticatedSessionStrategy>(),
      );
    });

    test('the callback path is exempt from CSRF', () {
      final chain = (HttpSecurity()
            ..oauth2Login((oauth2) {
              oauth2.clientRegistrationRepository(
                InMemoryOAuth2ClientRegistrationRepository([_registration()]),
              );
            }))
          .build();

      final csrf = chain.filters.whereType<CsrfFilter>().single;
      expect(
        csrf.configuration.ignoringRequestPaths,
        contains('/login/oauth2/code'),
      );
    });

    test('the OAuth2 endpoints are permitted', () {
      final chain = (HttpSecurity()
            ..oauth2Login((oauth2) {
              oauth2.clientRegistrationRepository(
                InMemoryOAuth2ClientRegistrationRepository([_registration()]),
              );
            })
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();

      final rules = chain.filters.whereType<AuthorizationFilter>().single.rules;
      final authorization = MockServerHttpRequest(
        path: '/oauth2/authorization/test',
      );
      final callback = MockServerHttpRequest(
        path: '/login/oauth2/code/test',
      );
      expect(
        rules.where((rule) => rule.matcher.matches(authorization)),
        isNotEmpty,
      );
      expect(
        rules.where((rule) => rule.matcher.matches(callback)),
        isNotEmpty,
      );
      expect(
        rules
            .firstWhere((rule) => rule.matcher.matches(callback))
            .manager,
        isA<PermitAllAuthorizationManager>(),
      );
    });

    test('a missing registration repository fails with a Jetleaf exception',
        () {
      final http = HttpSecurity()..oauth2Login();

      expect(() => http.build(), throwsA(isA<IllegalStateException>()));
    });
  });
}
