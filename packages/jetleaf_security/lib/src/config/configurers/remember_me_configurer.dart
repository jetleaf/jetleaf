import 'package:jetleaf_core/lang.dart' show IllegalStateException;

import '../../authentication/remember_me/remember_me_services.dart';
import '../../authentication/remember_me/remember_me_token_repository.dart';
import '../../authentication/session/session_authentication_strategy.dart';
import '../../authentication/session/session_fixation_protection_strategy.dart';
import '../../core/user/user_details_service.dart';
import '../../filter/authentication/remember_me_authentication_filter.dart';
import './authentication_configurer_orders.dart';
import '../core/security_configurer.dart';
import '../core/security_filter_chain_builder.dart';
import '../policies/session_creation_policy.dart';
import '../core/shared_objects.dart';

/// Configures remember-me authentication for the chain.
///
/// The configurer builds a [RememberMeServices] instance from the key, the
/// user-details service and an optional [PersistentTokenRepository], publishes
/// it through [SharedObjects] so form login can issue the cookie, and
/// contributes a [RememberMeAuthenticationFilter].
///
/// ### Contract and invariants
/// - Remember-me is disabled until the DSL enables it; a disabled configurer
///   adds nothing.
/// - [key] is required. Without it, or without a [UserDetailsService], the
///   build fails with [IllegalStateException] instead of silently installing a
///   filter that can never authenticate.
/// - When a [PersistentTokenRepository] is supplied, persistent
///   series/token services are used and cookies are rotated on every use.
///   Otherwise hash-based services sign the cookie with the user's password.
/// - A custom [RememberMeServices] replaces the built-in construction entirely.
///
/// ### Example
/// ```dart
/// HttpSecurity()
///   ..rememberMe((remember) {
///     remember.key('a-long-random-key');
///     remember.userDetailsService(userDetailsService);
///   });
/// ```
///
/// ### See also
/// - [RememberMeAuthenticationFilter]
/// - [TokenBasedRememberMeServices]
/// - [PersistentTokenBasedRememberMeServices]
class RememberMeConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  bool _enabled = false;
  String? _key;
  Duration _tokenValidity = const Duration(days: 14);
  String _parameter = 'remember-me';
  String _cookieName = 'remember-me';
  UserDetailsService? _userDetailsService;
  PersistentTokenRepository? _tokenRepository;
  RememberMeServices? _services;
  RememberMeServices? _resolvedServices;

  @override
  int get order => AuthenticationConfigurerOrders.rememberMe;

  @override
  void init(SharedObjects sharedObjects) {
    if (!_enabled) return;

    _userDetailsService ??= sharedObjects.get<UserDetailsService>();
    _tokenRepository ??= sharedObjects.get<PersistentTokenRepository>();
    _services ??= sharedObjects.get<RememberMeServices>();
    _resolvedServices = _services ?? _buildServices();
    final resolved = _resolvedServices;
    if (resolved != null) {
      sharedObjects.put<RememberMeServices>(resolved);
    }
  }

  @override
  void configure(SecurityFilterChainBuilder object) {
    if (!_enabled) return;

    final services = _resolvedServices;
    if (services == null) {
      throw IllegalStateException(
        'rememberMe requires a key and a UserDetailsService, '
        'or a custom RememberMeServices',
      );
    }

    object.contributeFilter(RememberMeAuthenticationFilter, () => RememberMeAuthenticationFilter(
          rememberMeServices: services,
          sessionAuthenticationStrategy: object.sessionCreationPolicy == SessionCreationPolicy.stateless
              ? const NullAuthenticatedSessionStrategy()
              : const ChangeSessionIdAuthenticationStrategy(),
        ));
  }

  /// Builds services from the configured collaborators, or returns `null`.
  RememberMeServices? _buildServices() {
    final key = _key;
    final userDetailsService = _userDetailsService;
    if (key == null || userDetailsService == null) return null;

    final tokenRepository = _tokenRepository;
    if (tokenRepository != null) {
      return PersistentTokenBasedRememberMeServices(
        key,
        userDetailsService,
        tokenRepository,
        cookieName: _cookieName,
        parameter: _parameter,
        tokenValidity: _tokenValidity,
      );
    }
    return TokenBasedRememberMeServices(
      key,
      userDetailsService,
      cookieName: _cookieName,
      parameter: _parameter,
      tokenValidity: _tokenValidity,
    );
  }

  /// Enables remember-me (it is disabled by default).
  void enable() {
    _enabled = true;
  }

  /// Disables remember-me.
  void disable() {
    _enabled = false;
  }

  /// Sets the signing key.
  ///
  /// ### Parameters
  /// - [key]: a long, random, stable secret.
  void key(String key) {
    _key = key;
  }

  /// Sets the cookie lifetime.
  ///
  /// ### Parameters
  /// - [tokenValidity]: how long a remember-me cookie stays valid.
  void tokenValidity(Duration tokenValidity) {
    _tokenValidity = tokenValidity;
  }

  /// Sets the request parameter that asks to be remembered.
  ///
  /// ### Parameters
  /// - [parameter]: the parameter name.
  void parameter(String parameter) {
    _parameter = parameter;
  }

  /// Sets the remember-me cookie name.
  ///
  /// ### Parameters
  /// - [cookieName]: the cookie name.
  void cookieName(String cookieName) {
    _cookieName = cookieName;
  }

  /// Sets the user store used to reload a remembered identity.
  ///
  /// ### Parameters
  /// - [userDetailsService]: the user store.
  void userDetailsService(UserDetailsService userDetailsService) {
    _userDetailsService = userDetailsService;
  }

  /// Uses persistent server-side tokens instead of signed cookies.
  ///
  /// ### Parameters
  /// - [tokenRepository]: the record store.
  void tokenRepository(PersistentTokenRepository tokenRepository) {
    _tokenRepository = tokenRepository;
  }

  /// Uses a fully custom remember-me mechanism.
  ///
  /// ### Parameters
  /// - [services]: the services to use instead of the built-in ones.
  void rememberMeServices(RememberMeServices services) {
    _services = services;
  }
}
