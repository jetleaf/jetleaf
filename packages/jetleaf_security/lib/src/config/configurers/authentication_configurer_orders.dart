import '../core/security_configurer.dart';

/// Order values for the configurers that add login, logout, remember-me and
/// request-cache filters.
///
/// These values are now folded into [SecurityConfigurerOrders], which owns the
/// canonical table. This class is kept as a source-compatible alias so existing
/// imports keep compiling; new code should read [SecurityConfigurerOrders]
/// directly.
///
/// ### See Also
/// - [SecurityConfigurerOrders]
abstract final class AuthenticationConfigurerOrders {
  /// Request cache; publishes the cache for entry points and handlers.
  static const int requestCache = SecurityConfigurerOrders.requestCache;

  /// Remember-me; publishes its services for the form login configurer.
  static const int rememberMe = SecurityConfigurerOrders.rememberMe;

  /// Anonymous principal; replaces the builder's default contributor.
  static const int anonymous = SecurityConfigurerOrders.anonymous;

  /// Form login; reads the manager and the remember-me services.
  static const int formLogin = SecurityConfigurerOrders.formLogin;

  /// HTTP Basic.
  static const int httpBasic = SecurityConfigurerOrders.httpBasic;

  /// Logout.
  static const int logout = SecurityConfigurerOrders.logout;
}
