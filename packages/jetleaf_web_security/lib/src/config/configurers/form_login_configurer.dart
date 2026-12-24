import 'package:jetleaf_security/authorization.dart';
import 'package:jtl/jtl.dart';

import '../../authentication/remember_me_services.dart';
import '../../authentication/session_authentication_strategy.dart';
import '../../authentication/session_fixation_protection_strategy.dart';
import '../../authorization/entry_point/authentication_entry_point.dart';
import '../../filter/authentication/authentication_handlers.dart';
import '../../filter/chain/authorization_filter.dart';
import '../../filter/authentication/default_login_page_generating_filter.dart';
import '../../filter/request/request_cache.dart';
import '../../filter/chain/security_filter_chain.dart';
import '../../filter/authentication/username_password_authentication_filter.dart';
import './authentication_configurer_orders.dart';
import '../core/security_configurer.dart';
import '../core/security_filter_chain_builder.dart';
import '../policies/session_creation_policy.dart';
import '../core/shared_objects.dart';

/// Configures form-based login for the chain.
///
/// The configurer contributes a [DefaultLoginPageGeneratingFilter] and, when an
/// `AuthenticationManager` is available, a
/// [UsernamePasswordAuthenticationFilter]. It also installs a
/// [LoginUrlAuthenticationEntryPoint] as the chain's fallback entry point and
/// permits the login page and the processing URL by default.
///
/// ### Contract and invariants
/// - The processing URL is matched as `POST`, so a link cannot submit credentials.
/// - The login page and processing URL receive `permitAll` authorization rules
///   only when [permitAll] is requested. The generated login page and the
///   processing filter run before the authorization filter, so they are
///   reachable by default; the rules matter when a custom login page is served
///   by the application's own routes.
/// - Remember-me services published in [SharedObjects] are handed to the
///   authentication filter, so a successful form login can issue the cookie.
/// - The login page is rendered with the [Jtl] engine and [Template]
///   prototype published in [SharedObjects] when present, otherwise with the
///   ones supplied through [updateJtl] and [updateTemplate], falling back to
///   a default `JtlFactory` and `JtlTemplate.create()`.
/// - The session strategy follows the chain's [SessionCreationPolicy]: stateless
///   chains use [NullAuthenticatedSessionStrategy], stateful chains rotate the
///   session id with [ChangeSessionIdAuthenticationStrategy].
///
/// ### Example
/// ```dart
/// HttpSecurity()
///   ..formLogin((form) {
///     form.loginPage('/signin');
///     form.loginProcessingUrl('/signin');
///     form.defaultSuccessUrl('/dashboard');
///   });
/// ```
///
/// ### See also
/// - [UsernamePasswordAuthenticationFilter]
/// - [DefaultLoginPageGeneratingFilter]
/// - `LogoutConfigurer`
class FormLoginConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  bool _enabled = true;
  String _loginPage = '/login';
  String _loginProcessingUrl = '/login';
  String _usernameParameter = 'username';
  String _passwordParameter = 'password';
  String _rememberMeParameter = 'remember-me';
  String _defaultSuccessUrl = '/';
  String _failureUrl = '/login?error';
  bool _permitAll = false;
  bool _generateLoginPage = true;
  AuthenticationSuccessHandler? _successHandler;
  AuthenticationFailureHandler? _failureHandler;
  RequestCache _requestCache = const NullRequestCache();
  RememberMeServices? _rememberMeServices;
  Jtl? _jtl;
  Template? _template;

  @override
  int obtainOrder() => AuthenticationConfigurerOrders.FORM_LOGIN;

  @override
  void init(SharedObjects sharedObjects) {
    _requestCache = sharedObjects.get<RequestCache>() ?? _requestCache;
    _rememberMeServices = sharedObjects.get<RememberMeServices>();
    _jtl = sharedObjects.get<Jtl>() ?? _jtl;
    _template = sharedObjects.get<Template>() ?? _template;
  }

  @override
  void configure(SecurityFilterChainBuilder object) {
    if (!_enabled) return;

    final sessionStrategy = object.obtainSessionCreationPolicy() == SessionCreationPolicy.stateless
        ? const NullAuthenticatedSessionStrategy()
        : const ChangeSessionIdAuthenticationStrategy();

    object.contributeFilter(DefaultLoginPageGeneratingFilter, () => _generateLoginPage
      ? DefaultLoginPageGeneratingFilter(
          jtl: _jtl ?? JtlFactory(),
          template: _template ?? JtlTemplate.create(),
          loginPage: _loginPage,
          loginProcessingUrl: _loginProcessingUrl,
          usernameParameter: _usernameParameter,
          passwordParameter: _passwordParameter,
          includeRememberMe: _rememberMeServices != null,
          rememberMeParameter: _rememberMeParameter,
        )
      : null);

    object.contributeFilter(UsernamePasswordAuthenticationFilter, () {
      final manager = object.obtainResolvedAuthenticationManager();
      if (manager == null) return null;
      return UsernamePasswordAuthenticationFilter(
        authenticationManager: manager,
        requiresAuthenticationRequestMatcher: PathPatternMatcher(_loginProcessingUrl, method: 'POST'),
        usernameParameter: _usernameParameter,
        passwordParameter: _passwordParameter,
        successHandler: _successHandler ?? SavedRequestAwareAuthenticationSuccessHandler(
          defaultTargetUrl: _defaultSuccessUrl,
          requestCache: _requestCache,
        ),
        failureHandler: _failureHandler ?? SimpleUrlAuthenticationFailureHandler(_failureUrl),
        sessionAuthenticationStrategy: sessionStrategy,
        rememberMeServices: _rememberMeServices,
      );
    });

    object.exceptionHandling(
      entryPoint: LoginUrlAuthenticationEntryPoint(_loginPage, requestCache: _requestCache),
    );

    if (_permitAll) {
      object.addAuthorizationRule(AuthorizationRule(
        matcher: PathPatternMatcher(_loginPage),
        manager: const PermitAllAuthorizationManager(),
      ));
      object.addAuthorizationRule(AuthorizationRule(
        matcher: PathPatternMatcher(_loginProcessingUrl, method: 'POST'),
        manager: const PermitAllAuthorizationManager(),
      ));
    }
  }

  /// Returns the URL that receives the login form.
  ///
  /// It is read by `HttpSecurity.formLogin` to exempt the endpoint from CSRF
  /// validation.
  String obtainConfiguredLoginProcessingUrl() => _loginProcessingUrl;

  /// Disables form login for the chain.
  void disable() {
    _enabled = false;
  }

  /// Sets the page that renders the login form.
  ///
  /// When the page is served by the application's own route, also call
  /// [loginPageGenerating] with `false` and [permitAll] so the generated page
  /// does not intercept the request.
  ///
  /// ### Parameters
  /// - [loginPage]: the page path.
  void loginPage(String loginPage) {
    _loginPage = loginPage;
  }

  /// Controls whether a login page is generated.
  ///
  /// ### Parameters
  /// - [generate]: `true` (the default) contributes a
  ///   `DefaultLoginPageGeneratingFilter`; `false` leaves the page to the
  ///   application.
  void loginPageGenerating([bool generate = true]) {
    _generateLoginPage = generate;
  }

  /// Replaces the template engine used to render the generated login page.
  ///
  /// A [Jtl] published in [SharedObjects] takes precedence over the value set
  /// here; when neither is available a default `JtlFactory` is used.
  ///
  /// ### Parameters
  /// - [jtl]: the engine handed to the generated login page filter.
  void updateJtl(Jtl jtl) {
    _jtl = jtl;
  }

  /// Replaces the template prototype used to render the generated login page.
  ///
  /// A [Template] published in [SharedObjects] takes precedence over the value
  /// set here; when neither is available `JtlTemplate.create()` is used.
  ///
  /// ### Parameters
  /// - [template]: the prototype handed to the generated login page filter.
  void updateTemplate(Template template) {
    _template = template;
  }

  /// Sets the URL that processes the submitted form.
  ///
  /// ### Parameters
  /// - [loginProcessingUrl]: the processing path, matched as `POST`.
  void loginProcessingUrl(String loginProcessingUrl) {
    _loginProcessingUrl = loginProcessingUrl;
  }

  /// Sets the username field name.
  ///
  /// ### Parameters
  /// - [usernameParameter]: the form field name.
  void usernameParameter(String usernameParameter) {
    _usernameParameter = usernameParameter;
  }

  /// Sets the password field name.
  ///
  /// ### Parameters
  /// - [passwordParameter]: the form field name.
  void passwordParameter(String passwordParameter) {
    _passwordParameter = passwordParameter;
  }

  /// Sets the remember-me checkbox name.
  ///
  /// Keep it equal to the parameter configured on the remember-me services,
  /// otherwise the checkbox is ignored.
  ///
  /// ### Parameters
  /// - [rememberMeParameter]: the checkbox field name.
  void rememberMeParameter(String rememberMeParameter) {
    _rememberMeParameter = rememberMeParameter;
  }

  /// Sets where a successful login goes when no request was saved.
  ///
  /// ### Parameters
  /// - [defaultSuccessUrl]: the fallback target.
  void defaultSuccessUrl(String defaultSuccessUrl) {
    _defaultSuccessUrl = defaultSuccessUrl;
  }

  /// Sets where a failed login is redirected.
  ///
  /// ### Parameters
  /// - [failureUrl]: the failure target.
  void failureUrl(String failureUrl) {
    _failureUrl = failureUrl;
  }

  /// Replaces the success handler.
  ///
  /// ### Parameters
  /// - [handler]: the handler called after a successful login.
  void successHandler(AuthenticationSuccessHandler handler) {
    _successHandler = handler;
  }

  /// Replaces the failure handler.
  ///
  /// ### Parameters
  /// - [handler]: the handler called after a rejected login.
  void failureHandler(AuthenticationFailureHandler handler) {
    _failureHandler = handler;
  }

  /// Controls whether the login endpoints also receive `permitAll` rules.
  ///
  /// The generated login page and the login filter already run before the
  /// authorization filter, so this is only needed when a custom login page is
  /// handled by an application route.
  ///
  /// ### Parameters
  /// - [permit]: `true` adds `permitAll` rules; `false` (the default) adds none.
  void permitAll([bool permit = true]) {
    _permitAll = permit;
  }
}
