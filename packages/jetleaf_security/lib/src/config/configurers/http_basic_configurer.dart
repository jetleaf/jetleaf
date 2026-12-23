import '../../authentication/remember_me/remember_me_services.dart';
import '../../authentication/session/session_authentication_strategy.dart';
import '../../authentication/session/session_fixation_protection_strategy.dart';
import '../../authorization/entry_point/authentication_entry_point.dart';
import '../../filter/authentication/basic_authentication_filter.dart';
import './authentication_configurer_orders.dart';
import '../core/security_configurer.dart';
import '../core/security_filter_chain_builder.dart';
import '../policies/session_creation_policy.dart';
import '../core/shared_objects.dart';

/// Configures HTTP Basic authentication for the chain.
///
/// When enabled and an `AuthenticationManager` is resolvable, the configurer
/// contributes a [BasicAuthenticationFilter]. The filter runs before the
/// generic authentication filter, handles the `Authorization: Basic` header and
/// answers a rejection with a [BasicAuthenticationEntryPoint] challenge.
///
/// ### Contract and invariants
/// - Without an authentication manager no filter is added; the configuration is
///   then inert rather than failing the build.
/// - The realm defaults to `Jetleaf` and is only used by the built-in entry
///   point.
/// - Remember-me services published in [SharedObjects] receive login outcomes.
/// - Stateless chains use [NullAuthenticatedSessionStrategy]; stateful chains
///   rotate the session id with [ChangeSessionIdAuthenticationStrategy].
///
/// ### Example
/// ```dart
/// HttpSecurity()..httpBasic((basic) => basic.realm('Admin'));
/// ```
///
/// ### See also
/// - [BasicAuthenticationFilter]
/// - [BasicAuthenticationEntryPoint]
class HttpBasicConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  bool _enabled = true;
  String _realm = 'Jetleaf';
  AuthenticationEntryPoint? _entryPoint;
  RememberMeServices? _rememberMeServices;

  @override
  int get order => AuthenticationConfigurerOrders.httpBasic;

  @override
  void init(SharedObjects sharedObjects) {
    _rememberMeServices = sharedObjects.get<RememberMeServices>();
  }

  @override
  void configure(SecurityFilterChainBuilder object) {
    if (!_enabled) return;

    object.contributeFilter(BasicAuthenticationFilter, () {
      final manager = object.resolvedAuthenticationManager;
      if (manager == null) return null;
      return BasicAuthenticationFilter(
        authenticationManager: manager,
        authenticationEntryPoint: _entryPoint ?? BasicAuthenticationEntryPoint(realm: _realm),
        sessionAuthenticationStrategy: object.sessionCreationPolicy == SessionCreationPolicy.stateless
            ? const NullAuthenticatedSessionStrategy()
            : const ChangeSessionIdAuthenticationStrategy(),
        rememberMeServices: _rememberMeServices,
      );
    });
  }

  /// Disables HTTP Basic authentication.
  void disable() {
    _enabled = false;
  }

  /// Sets the realm used by the default entry point.
  ///
  /// ### Parameters
  /// - [realm]: the authentication realm shown in the challenge.
  void realm(String realm) {
    _realm = realm;
  }

  /// Replaces the challenge written on authentication failure.
  ///
  /// ### Parameters
  /// - [entryPoint]: the entry point to use instead of the Basic default.
  void authenticationEntryPoint(AuthenticationEntryPoint entryPoint) {
    _entryPoint = entryPoint;
  }
}
