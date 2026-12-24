import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart' hide CsrfToken, CsrfTokenRepository;
import 'package:jetleaf_web_security/authorization.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

import '../support/portal_constants.dart';

/// Custom CSRF repository.
final class CustomPortalCsrfTokenRepository extends CsrfTokenRepository {
  bool generated = false;
  bool saved = false;
  bool loaded = false;
  CsrfToken? _token;

  @override
  String obtainHeaderName() => PortalConstants.CSRF_HEADER;

  @override
  String obtainParameterName() => '_csrf';

  @override
  Future<CsrfToken?> loadToken(ServerHttpRequest request) async {
    loaded = true;
    return _token;
  }

  @override
  Future<void> saveToken(CsrfToken? token, ServerHttpRequest request, ServerHttpResponse response) async {
    saved = true;
    _token = token;
  }

  @override
  CsrfToken generateToken(ServerHttpRequest request) {
    generated = true;
    _token = super.generateToken(request);
    return _token!;
  }
}

/// Custom rate limit store.
final class CustomPortalRateLimitStore implements RateLimitStore {
  bool used = false;
  final InMemoryRateLimitStore _delegate = InMemoryRateLimitStore();

  @override
  Future<RateLimitDecision> consume({required String key, required RateLimitPolicy policy, required DateTime now}) {
    used = true;
    return _delegate.consume(key: key, policy: policy, now: now);
  }

  @override
  Future<void> clear() => _delegate.clear();

  @override
  Future<int> obtainSize() => _delegate.obtainSize();
}

/// Custom request matcher.
final class CustomPortalRequestMatcher implements RequestMatcher {
  bool used = false;
  @override
  bool matches(ServerHttpRequest request) {
    used = true;
    return request.getRequestURI().path.startsWith('/custom/');
  }
}

/// Custom entry point.
final class CustomPortalAuthenticationEntryPoint implements AuthenticationEntryPoint {
  bool used = false;
  @override
  Future<void> commence(ServerHttpRequest request, ServerHttpResponse response, AuthenticationException? authException) async {
    used = true;
    response.setStatus(HttpStatus.UNAUTHORIZED);
    response.getHeaders().set('X-Custom-Entry', 'yes');
    final out = response.getBody();
    await out.writeString('custom-entry');
    await out.close();
  }
}

/// Custom access denied handler.
final class CustomPortalAccessDeniedHandler implements AccessDeniedHandler {
  bool used = false;
  @override
  Future<void> handle(ServerHttpRequest request, ServerHttpResponse response, AccessDeniedException? accessDeniedException) async {
    used = true;
    response.setStatus(HttpStatus.FORBIDDEN);
    response.getHeaders().set('X-Custom-Denied', 'yes');
    final out = response.getBody();
    await out.writeString('custom-denied');
    await out.close();
  }
}

/// Custom header writer.
final class CustomPortalHeaderWriter implements HeaderWriter {
  bool used = false;
  @override
  void writeHeaders(ServerHttpRequest request, ServerHttpResponse response) {
    used = true;
    response.getHeaders().set('X-Custom-Header', 'applied');
  }
}

/// Custom object post processor.
final class CustomPortalObjectPostProcessor implements ObjectPostProcessor<Object> {
  int count = 0;
  @override
  Object postProcess(Object object) {
    count++;
    return object;
  }
}

/// Custom configurer.
final class CustomPortalSecurityConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  bool initialized = false;
  bool configured = false;
  bool sawAuthenticationManager = false;
  @override
  int obtainOrder() => SecurityConfigurerOrders.AUTHORIZE_REQUESTS + 10;
  @override
  void init(SharedObjects sharedObjects) {
    initialized = true;
    sawAuthenticationManager = sharedObjects.contains<AuthenticationManager>();
  }

  @override
  void configure(SecurityFilterChainBuilder object) {
    configured = true;
  }
}

/// Marker holder for custom components so tests/runner can inspect them.
final class PortalCustomComponents {
  static final CustomPortalCsrfTokenRepository csrfTokenRepository = CustomPortalCsrfTokenRepository();
  static final CustomPortalRateLimitStore rateLimitStore = CustomPortalRateLimitStore();
  static final CustomPortalRequestMatcher requestMatcher = CustomPortalRequestMatcher();
  static final CustomPortalAuthenticationEntryPoint entryPoint = CustomPortalAuthenticationEntryPoint();
  static final CustomPortalAccessDeniedHandler accessDeniedHandler = CustomPortalAccessDeniedHandler();
  static final CustomPortalHeaderWriter headerWriter = CustomPortalHeaderWriter();
  static final CustomPortalObjectPostProcessor objectPostProcessor = CustomPortalObjectPostProcessor();
  static final CustomPortalSecurityConfigurer configurer = CustomPortalSecurityConfigurer();
}

/// Custom profile chain config.
@Configuration()
@Profile(['custom'])
class PortalCustomChainConfig {
  const PortalCustomChainConfig();

  @Pod(value: 'portal.customChain')
  SecurityFilterChain customChain(AuthenticationManager authenticationManager) {
    final security = HttpSecurity(objectPostProcessor: PortalCustomComponents.objectPostProcessor)
      ..securityMatcher(PortalCustomComponents.requestMatcher)
      ..order(1)
      ..csrf((csrf) {
        csrf.tokenRepository(PortalCustomComponents.csrfTokenRepository);
      })
      ..exceptionHandling((ex) {
        ex.authenticationEntryPoint(PortalCustomComponents.entryPoint);
        ex.accessDeniedHandler(PortalCustomComponents.accessDeniedHandler);
      })
      ..headers(const SecurityHeadersConfig(), writers: [PortalCustomComponents.headerWriter])
      ..authenticationManager(authenticationManager)
      ..addConfigurer(PortalCustomComponents.configurer)
      ..addFilterBefore(
        RateLimitingFilter(
          config: const RateLimitConfig(capacity: 100, refillTokens: 100, refillPeriod: Duration(minutes: 1)),
          store: PortalCustomComponents.rateLimitStore,
        ),
        AuthorizationFilter,
      )
      ..authorizeHttpRequests((auth) {
        auth.requestMatcher('/custom/public/**').permitAll();
        auth.requestMatcher('/custom/admin/**').hasRole('ADMIN');
        auth.anyRequest().authenticated();
      });
    return security.build();
  }
}
