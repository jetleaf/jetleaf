import 'package:jetleaf_core/lang.dart' show IllegalStateException;
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/config.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/filter.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';

void main() {
  group('HttpSecurity configurers', () {
    test('configurers run init for all before any configure, in order', () {
      final log = <String>[];
      final http = HttpSecurity()
        ..addConfigurer(_RecordingConfigurer('late', 20, log))
        ..addConfigurer(_RecordingConfigurer('early', -20, log));

      http.build();

      final initCount = log.where((entry) => entry.startsWith('init:')).length;
      expect(log.take(initCount), everyElement(startsWith('init:')));
      expect(log.take(initCount), ['init:early', 'init:late']);
      expect(log.skip(initCount), ['configure:early', 'configure:late']);
    });

    test('a custom configurer can contribute a filter', () {
      final http = HttpSecurity()..addConfigurer(_MarkerConfigurer());

      final chain = http.build();

      expect(chain.filters.whereType<_MarkerFilter>(), hasLength(1));
    });

    test('building twice does not duplicate filters or rules', () {
      final http = HttpSecurity()..authorizeHttpRequests((auth) => auth.anyRequest().permitAll());

      final first = http.build();
      final second = http.build();

      expect(second.filters, hasLength(first.filters.length));
      expect(second.filters.whereType<AuthorizationFilter>().single.rules, hasLength(1));
    });

    test('shared objects are visible during init', () {
      final shared = _TestEntryPoint();
      final configurer = _ReadingConfigurer();
      final http = HttpSecurity()
        ..setSharedObject<AuthenticationEntryPoint>(shared)
        ..addConfigurer(configurer);

      http.build();

      expect(configurer.seen, same(shared));
    });

    test('replaceConfigurer swaps a built-in without duplicating it', () {
      final http = HttpSecurity();
      final count = http.configurers.length;

      http.replaceConfigurer(HeadersConfigurer());

      expect(http.configurers, hasLength(count));
      expect(http.configurers.whereType<HeadersConfigurer>(), hasLength(1));
    });

    test('a missing configurer type fails with a Jetleaf exception', () {
      final http = HttpSecurity()..removeConfigurer<ExceptionHandlingConfigurer>();

      expect(
        () => http.exceptionHandling((_) {}),
        throwsA(isA<IllegalStateException>()),
      );
    });
  });

  group('HttpSecurity shared object defaults', () {
    test('a shared entry point and denial handler replace the built-ins', () {
      final entryPoint = _TestEntryPoint();
      final deniedHandler = _TestAccessDeniedHandler();
      final chain = (HttpSecurity()
            ..setSharedObject<AuthenticationEntryPoint>(entryPoint)
            ..setSharedObject<AccessDeniedHandler>(deniedHandler)
            ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
          .build();

      final translation = chain.filters.whereType<ExceptionTranslationFilter>().single;
      expect(translation.authenticationEntryPoint, same(entryPoint));
      expect(translation.accessDeniedHandler, same(deniedHandler));
    });

    test('a shared context repository replaces the policy-derived one', () {
      final repository = HttpSessionSecurityContextRepository(allowSessionCreation: false);
      final chain = (HttpSecurity()
            ..setSharedObject<SecurityContextRepository>(repository)
            ..sessionManagement((session) => session.sessionCreationPolicy(SessionCreationPolicy.ifRequired)))
          .build();

      final holder = chain.filters.whereType<SecurityContextHolderFilter>().single;
      expect(holder.contextRepository, same(repository));
    });

    test('a shared trust resolver reaches the authorization filter', () {
      final trustResolver = _TestTrustResolver();
      final chain = (HttpSecurity()
            ..setSharedObject<AuthenticationTrustResolver>(trustResolver)
            ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
          .build();

      expect(chain.filters.whereType<AuthorizationFilter>().single.trustResolver, same(trustResolver));
    });

    group('session creation policy', () {
      SecurityContextHolderFilter holderFor(SessionCreationPolicy policy) {
        final chain = (HttpSecurity()
              ..sessionManagement((session) => session.sessionCreationPolicy(policy)))
            .build();
        return chain.filters.whereType<SecurityContextHolderFilter>().single;
      }

      test('stateless uses the null repository', () {
        expect(holderFor(SessionCreationPolicy.stateless).contextRepository, isA<NullSecurityContextRepository>());
      });

      test('never uses a session repository that cannot create sessions', () {
        final repository = holderFor(SessionCreationPolicy.never).contextRepository;
        expect(repository, isA<HttpSessionSecurityContextRepository>());
        expect((repository as HttpSessionSecurityContextRepository).allowSessionCreation, isFalse);
      });

      test('always is distinct from ifRequired by an eager session filter', () {
        SecurityFilterChain chainFor(SessionCreationPolicy policy) => (HttpSecurity()
              ..sessionManagement((session) => session.sessionCreationPolicy(policy)))
            .build();

        expect(chainFor(SessionCreationPolicy.always).filters.whereType<SessionCreationFilter>(), hasLength(1));
        expect(chainFor(SessionCreationPolicy.ifRequired).filters.whereType<SessionCreationFilter>(), isEmpty);
        expect(holderFor(SessionCreationPolicy.always).contextRepository, isA<HttpSessionSecurityContextRepository>());
        expect(holderFor(SessionCreationPolicy.ifRequired).contextRepository, isA<HttpSessionSecurityContextRepository>());
      });
    });

    test('a shared authentication manager installs the authentication filter', () {
      final manager = _TestAuthenticationManager();
      final chain = (HttpSecurity()
            ..setSharedObject<AuthenticationManager>(manager)
            ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
          .build();

      expect(chain.filters.whereType<AuthenticationFilter>().single.authenticationManager, same(manager));
    });
  });

  group('default auto-configured chain', () {
    test('permits requests when no authentication manager is available', () async {
      final chain = const SecurityAutoConfiguration().securityFilterChain();
      final next = RecordingFilterChain();

      await FilterChainProxy([chain]).doFilter(
        MockServerHttpRequest(path: '/anything'),
        MockServerHttpResponse(),
        next,
      );

      expect(next.called, isTrue);
    });

    test('requires authentication when a manager is available', () async {
      final chain = const SecurityAutoConfiguration().securityFilterChain(
        authenticationManager: _TestAuthenticationManager(),
      );
      final response = MockServerHttpResponse();
      final next = RecordingFilterChain();

      await FilterChainProxy([chain]).doFilter(
        MockServerHttpRequest(path: '/anything'),
        response,
        next,
      );

      expect(next.called, isFalse);
      expect(response.status, HttpStatus.UNAUTHORIZED);
    });
  });
}

final class _MarkerFilter extends SecurityFilter {
  @override
  int get order => 42;

  @override
  Future<void> doFilter(ServerHttpRequest request, ServerHttpResponse response, FilterChain chain) =>
      chain.next(request, response);
}

final class _MarkerConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  @override
  void configure(SecurityFilterChainBuilder object) {
    object.addFilter(_MarkerFilter());
  }
}

final class _RecordingConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  final String name;
  final List<String> log;

  @override
  final int order;

  _RecordingConfigurer(this.name, this.order, this.log);

  @override
  void init(SharedObjects sharedObjects) {
    log.add('init:$name');
  }

  @override
  void configure(SecurityFilterChainBuilder object) {
    log.add('configure:$name');
  }
}

final class _ReadingConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  AuthenticationEntryPoint? seen;

  @override
  void init(SharedObjects sharedObjects) {
    seen = sharedObjects.get<AuthenticationEntryPoint>();
  }

  @override
  void configure(SecurityFilterChainBuilder object) {}
}

final class _TestEntryPoint implements AuthenticationEntryPoint {
  @override
  Future<void> commence(ServerHttpRequest request, ServerHttpResponse response, AuthenticationException exception) async {}
}

final class _TestAccessDeniedHandler implements AccessDeniedHandler {
  @override
  Future<void> handle(ServerHttpRequest request, ServerHttpResponse response, AccessDeniedException exception) async {}
}

final class _TestTrustResolver implements AuthenticationTrustResolver {
  @override
  bool isAnonymous(Authentication? authentication) => false;

  @override
  bool isFullyAuthenticated(Authentication? authentication) => authentication != null;

  @override
  bool isRememberMe(Authentication? authentication) => false;
}

final class _TestAuthenticationManager implements AuthenticationManager {
  @override
  Future<Authentication> authenticate(Authentication authentication) async => authentication;
}
