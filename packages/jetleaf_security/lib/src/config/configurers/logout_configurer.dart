import '../../authentication/remember_me/remember_me_services.dart';
import '../../filter/authentication/logout_filter.dart';
import '../../filter/chain/security_filter_chain.dart';
import './authentication_configurer_orders.dart';
import '../core/security_configurer.dart';
import '../core/security_filter_chain_builder.dart';
import '../core/shared_objects.dart';

/// Configures logout for the chain.
///
/// The configurer contributes a [LogoutFilter] with a default set of handlers:
/// it invalidates the session, clears the security context, expires the CSRF
/// cookie and any configured cookies, and clears remember-me state when those
/// services are published. Additional handlers can be appended or the whole
/// success handler replaced.
///
/// ### Contract and invariants
/// - The logout URL is matched as [httpMethod] (default `POST`), so a
///   cross-site link cannot log a user out.
/// - The logout filter runs before authorization, so the endpoint needs no
///   authorization rule of its own.
/// - Handlers run in order and all receive the authentication captured before
///   the first one cleared it.
///
/// ### Example
/// ```dart
/// HttpSecurity()
///   ..logout((logout) {
///     logout.logoutUrl('/signout');
///     logout.logoutSuccessUrl('/signin?logout');
///     logout.deleteCookies(['APP_SESSION']);
///   });
/// ```
///
/// ### See also
/// - [LogoutFilter]
/// - [LogoutHandler]
/// - [LogoutSuccessHandler]
class LogoutConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  bool _enabled = true;
  String _logoutUrl = '/logout';
  String _logoutSuccessUrl = '/login?logout';
  String _httpMethod = 'POST';
  bool _invalidateHttpSession = true;
  bool _clearAuthentication = true;
  bool _clearCsrf = true;
  final List<String> _deleteCookies = [];
  final List<LogoutHandler> _extraHandlers = [];
  LogoutSuccessHandler? _successHandler;
  RememberMeServices? _rememberMeServices;

  @override
  int get order => AuthenticationConfigurerOrders.logout;

  @override
  void init(SharedObjects sharedObjects) {
    _rememberMeServices = sharedObjects.get<RememberMeServices>();
  }

  @override
  void configure(SecurityFilterChainBuilder object) {
    if (!_enabled) return;

    final handlers = <LogoutHandler>[
      SecurityContextLogoutHandler(
        invalidateHttpSession: _invalidateHttpSession,
        clearAuthentication: _clearAuthentication,
      ),
      if (_clearCsrf) CsrfLogoutHandler(),
      if (_deleteCookies.isNotEmpty) CookieClearingLogoutHandler(_deleteCookies),
      if (_rememberMeServices != null) RememberMeLogoutHandler(_rememberMeServices!),
      ..._extraHandlers,
    ];

    object.contributeFilter(LogoutFilter, () => LogoutFilter(
          logoutRequestMatcher: PathPatternMatcher(_logoutUrl, method: _httpMethod),
          logoutHandlers: handlers,
          logoutSuccessHandler: _successHandler ?? SimpleUrlLogoutSuccessHandler(_logoutSuccessUrl),
        ));
  }

  /// Returns the configured logout URL.
  ///
  /// Read by `HttpSecurity.logout` to exempt the endpoint from CSRF validation.
  String get configuredLogoutUrl => _logoutUrl;

  /// Disables logout for the chain.
  void disable() {
    _enabled = false;
  }

  /// Sets the URL that performs logout.
  ///
  /// ### Parameters
  /// - [logoutUrl]: the endpoint path.
  void logoutUrl(String logoutUrl) {
    _logoutUrl = logoutUrl;
  }

  /// Sets the redirect target after logout.
  ///
  /// ### Parameters
  /// - [logoutSuccessUrl]: where the client is sent.
  void logoutSuccessUrl(String logoutSuccessUrl) {
    _logoutSuccessUrl = logoutSuccessUrl;
  }

  /// Sets the HTTP method that triggers logout.
  ///
  /// ### Parameters
  /// - [httpMethod]: the method name, default `POST`.
  void httpMethod(String httpMethod) {
    _httpMethod = httpMethod;
  }

  /// Controls session invalidation.
  ///
  /// ### Parameters
  /// - [invalidate]: whether to invalidate the session; default `true`.
  void invalidateHttpSession([bool invalidate = true]) {
    _invalidateHttpSession = invalidate;
  }

  /// Controls whether the security context is cleared.
  ///
  /// ### Parameters
  /// - [clear]: whether to clear the context; default `true`.
  void clearAuthentication([bool clear = true]) {
    _clearAuthentication = clear;
  }

  /// Controls whether the CSRF cookie is expired.
  ///
  /// ### Parameters
  /// - [clear]: whether to expire the CSRF cookie; default `true`.
  void clearCsrf([bool clear = true]) {
    _clearCsrf = clear;
  }

  /// Adds cookies to expire on logout.
  ///
  /// ### Parameters
  /// - [cookieNames]: cookie names to expire.
  void deleteCookies(List<String> cookieNames) {
    _deleteCookies.addAll(cookieNames);
  }

  /// Appends a custom cleanup step.
  ///
  /// ### Parameters
  /// - [handler]: the handler to run after the built-in ones.
  void addLogoutHandler(LogoutHandler handler) {
    _extraHandlers.add(handler);
  }

  /// Replaces the success handler.
  ///
  /// ### Parameters
  /// - [handler]: writes the final logout response.
  void logoutSuccessHandler(LogoutSuccessHandler handler) {
    _successHandler = handler;
  }
}
