import 'package:jetleaf_web_security/authentication.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

import 'portal_login_success_handler.dart';

/// A user-defined [SecurityConfigurer] that replaces the form-login filter with
/// one that keeps the established session identifier.
///
/// The default filter rotates the session id after a successful login. On the
/// `dart:io` transport the replacement identifier is not honored on the next
/// request (the transport does not accept a session recreated after
/// invalidation), so a rotated login would be lost. This configurer installs
/// the same filter with [NullAuthenticatedSessionStrategy]; the separate
/// `/rotation/**` chain keeps the default rotation to verify that the
/// pre-login identifier is rejected.
///
/// It runs right after `FormLoginConfigurer`, so it replaces the contributed
/// `UsernamePasswordAuthenticationFilter` in the chain builder's filter map
/// instead of adding a second one.
final class PortalLoginConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  /// URL that receives the posted form.
  final String loginProcessingUrl;

  /// Target when no request was saved.
  final String defaultSuccessUrl;

  /// Target of a rejected attempt.
  final String failureUrl;

  /// Name of the username field.
  final String usernameParameter;

  /// Name of the password field.
  final String passwordParameter;

  /// Repository whose token is rotated after login.
  final CsrfTokenRepository? csrfTokenRepository;

  RememberMeServices? _rememberMeServices;

  /// Creates the configurer.
  PortalLoginConfigurer({
    this.loginProcessingUrl = '/login',
    this.defaultSuccessUrl = '/',
    this.failureUrl = '/login?error',
    this.usernameParameter = 'username',
    this.passwordParameter = 'password',
    this.csrfTokenRepository,
  });

  @override
  int obtainOrder() => AuthenticationConfigurerOrders.FORM_LOGIN + 1;

  @override
  void init(SharedObjects sharedObjects) {
    _rememberMeServices = sharedObjects.get<RememberMeServices>();
  }

  @override
  void configure(SecurityFilterChainBuilder object) {
    final manager = object.obtainResolvedAuthenticationManager();
    if (manager == null) return;

    object.contributeFilter(UsernamePasswordAuthenticationFilter, () => UsernamePasswordAuthenticationFilter(
      authenticationManager: manager,
      requiresAuthenticationRequestMatcher: PathPatternMatcher(loginProcessingUrl, method: 'POST'),
      usernameParameter: usernameParameter,
      passwordParameter: passwordParameter,
      successHandler: PortalLoginSuccessHandler(
        defaultTargetUrl: defaultSuccessUrl,
        requestCache: const HttpSessionRequestCache(),
        csrfTokenRepository: csrfTokenRepository,
      ),
      failureHandler: SimpleUrlAuthenticationFailureHandler(failureUrl),
      sessionAuthenticationStrategy: const NullAuthenticatedSessionStrategy(),
      rememberMeServices: _rememberMeServices,
    ));
  }
}
