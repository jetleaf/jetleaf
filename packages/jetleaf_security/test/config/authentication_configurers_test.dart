import 'package:jetleaf_core/lang.dart' show IllegalStateException;
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/config.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/filter.dart';
import 'package:jetleaf_security/src/authentication/remember_me/remember_me_services.dart';
import 'package:jetleaf_security/src/authentication/remember_me/remember_me_token_repository.dart';
import 'package:test/test.dart';

import '../filter/authentication_test_support.dart';
import '../helpers/mock_http.dart';

void main() {
  final users = InMemoryUserDetailsManager([
    SecurityUser(username: 'alice', password: 'hash'),
  ]);

  group('formLogin', () {
    test('installs the login page and, with a manager, the login filter', () {
      final chain = (HttpSecurity()
            ..authenticationManager(AcceptingAuthenticationManager())
            ..formLogin())
          .build();

      expect(chain.filters.whereType<DefaultLoginPageGeneratingFilter>(), hasLength(1));
      expect(chain.filters.whereType<UsernamePasswordAuthenticationFilter>(), hasLength(1));
    });

    test('without a manager it installs only the page', () {
      final chain = (HttpSecurity()..formLogin()).build();

      expect(chain.filters.whereType<DefaultLoginPageGeneratingFilter>(), hasLength(1));
      expect(chain.filters.whereType<UsernamePasswordAuthenticationFilter>(), isEmpty);
    });

    test('the generated page can be turned off for a custom page', () {
      final chain = (HttpSecurity()
            ..formLogin((form) {
              form.loginPage('/signin');
              form.loginPageGenerating(false);
              form.permitAll();
            }))
          .build();

      expect(chain.filters.whereType<DefaultLoginPageGeneratingFilter>(), isEmpty);
    });

    test('custom page and parameters reach the filters', () {      final chain = (HttpSecurity()
            ..formLogin((form) {
              form.loginPage('/signin');
              form.loginProcessingUrl('/signin');
              form.usernameParameter('email');
              form.passwordParameter('pass');
            }))
          .build();

      final page = chain.filters.whereType<DefaultLoginPageGeneratingFilter>().single;
      expect(page.loginPage, '/signin');
      expect(page.usernameParameter, 'email');
      expect(page.passwordParameter, 'pass');
      expect(page.loginProcessingUrl, '/signin');
    });

    test('sets the login entry point when no shared entry point exists', () {
      final chain = (HttpSecurity()..formLogin()).build();
      final translation = chain.filters.whereType<ExceptionTranslationFilter>().single;
      expect(translation.authenticationEntryPoint, isA<LoginUrlAuthenticationEntryPoint>());
    });

    test('a shared entry point wins over the login entry point', () {
      final shared = RecordingEntryPoint();
      final chain = (HttpSecurity()
            ..setSharedObject<AuthenticationEntryPoint>(shared)
            ..formLogin())
          .build();
      final translation = chain.filters.whereType<ExceptionTranslationFilter>().single;
      expect(translation.authenticationEntryPoint, same(shared));
    });
  });

  group('httpBasic', () {
    test('installs the Basic filter when a manager exists', () {
      final chain = (HttpSecurity()
            ..authenticationManager(AcceptingAuthenticationManager())
            ..httpBasic((basic) => basic.realm('Admin')))
          .build();

      final filter = chain.filters.whereType<BasicAuthenticationFilter>().single;
      expect(filter.authenticationEntryPoint, isA<BasicAuthenticationEntryPoint>());
    });

    test('is inert without a manager', () {
      final chain = (HttpSecurity()..httpBasic()).build();
      expect(chain.filters.whereType<BasicAuthenticationFilter>(), isEmpty);
    });

    test('can be disabled', () {
      final chain = (HttpSecurity()
            ..authenticationManager(AcceptingAuthenticationManager())
            ..httpBasic((basic) => basic.disable()))
          .build();
      expect(chain.filters.whereType<BasicAuthenticationFilter>(), isEmpty);
    });
  });

  group('logout', () {
    test('installs a POST logout filter by default', () {
      final chain = (HttpSecurity()..logout()).build();
      final filter = chain.filters.whereType<LogoutFilter>().single;
      expect(filter.logoutRequestMatcher, isA<PathPatternMatcher>());
      expect(filter.logoutHandlers, isNotEmpty);
    });

    test('can be disabled', () {
      final chain = (HttpSecurity()..logout((logout) => logout.disable())).build();
      expect(chain.filters.whereType<LogoutFilter>(), isEmpty);
    });
  });

  group('rememberMe', () {
    test('shares its services with form login', () {
      final chain = (HttpSecurity()
            ..authenticationManager(AcceptingAuthenticationManager())
            ..rememberMe((remember) {
              remember.key('a-long-key');
              remember.userDetailsService(users);
            })
            ..formLogin())
          .build();

      final remember = chain.filters.whereType<RememberMeAuthenticationFilter>().single;
      final form = chain.filters.whereType<UsernamePasswordAuthenticationFilter>().single;
      expect(form.rememberMeServices, same(remember.rememberMeServices));
    });

    test('uses persistent services when a repository is supplied', () {
      final chain = (HttpSecurity()
            ..rememberMe((remember) {
              remember.key('a-long-key');
              remember.userDetailsService(users);
              remember.tokenRepository(InMemoryTokenRepositoryImpl());
            }))
          .build();

      expect(chain.filters.whereType<RememberMeAuthenticationFilter>(), hasLength(1));
    });

    test('fails fast without a key or user store', () {
      expect(
        () => (HttpSecurity()..rememberMe((remember) => remember.key('a-long-key'))).build(),
        throwsA(isA<IllegalStateException>()),
      );
    });

    test('accepts a custom services implementation', () {
      final chain = (HttpSecurity()
            ..rememberMe((remember) {
              remember.rememberMeServices(TokenBasedRememberMeServices('a-long-key', users));
            }))
          .build();

      expect(chain.filters.whereType<RememberMeAuthenticationFilter>(), hasLength(1));
      expect(chain.filters.whereType<UsernamePasswordAuthenticationFilter>(), isEmpty);
    });
  });

  group('requestCache', () {
    test('installs the filter and publishes its cache', () {
      final http = HttpSecurity()..requestCache();
      final chain = http.build();

      expect(chain.filters.whereType<RequestCacheAwareFilter>(), hasLength(1));
      expect(http.getSharedObject<RequestCache>(), isA<HttpSessionRequestCache>());
    });

    test('a supplied cache is used and shared', () {
      final cache = NullRequestCache();
      final http = HttpSecurity()..requestCache((configure) => configure.requestCache(cache));
      final chain = http.build();

      expect(chain.filters.whereType<RequestCacheAwareFilter>().single.requestCache, same(cache));
      expect(http.getSharedObject<RequestCache>(), same(cache));
    });
  });

  group('anonymous', () {
    test('is installed by default', () {
      final chain = HttpSecurity().build();
      expect(chain.filters.whereType<AnonymousAuthenticationFilter>(), hasLength(1));
    });

    test('can be disabled', () {
      final chain = (HttpSecurity()..anonymous((anonymous) => anonymous.disable())).build();
      expect(chain.filters.whereType<AnonymousAuthenticationFilter>(), isEmpty);
    });

    test('accepts a custom principal', () {
      final chain = (HttpSecurity()..anonymous((anonymous) => anonymous.principal('guest'))).build();
      expect(chain.filters.whereType<AnonymousAuthenticationFilter>().single.principal, 'guest');
    });
  });

  group('default auto-configured chain', () {
    test('includes login and logout mechanisms', () {
      final chain = const SecurityAutoConfiguration().securityFilterChain();
      expect(chain.filters.whereType<DefaultLoginPageGeneratingFilter>(), hasLength(1));
      expect(chain.filters.whereType<LogoutFilter>(), hasLength(1));
      expect(chain.filters.whereType<RequestCacheAwareFilter>(), hasLength(1));
    });

    test('the default entry point picks the challenge from the request', () async {
      final entryPoint = const SecurityAutoConfiguration().authenticationEntryPoint();

      final basicResponse = RedirectingResponse();
      await entryPoint.commence(
        MockServerHttpRequest(headers: {'Authorization': 'Basic abc'}),
        basicResponse,
        AuthenticationException('nope'),
      );
      expect(basicResponse.getHeaders().getFirst('WWW-Authenticate'), contains('Basic'));

      final bearerResponse = RedirectingResponse();
      await entryPoint.commence(
        MockServerHttpRequest(),
        bearerResponse,
        AuthenticationException('nope'),
      );
      expect(bearerResponse.getHeaders().getFirst('WWW-Authenticate'), contains('Bearer'));
    });
  });
}
