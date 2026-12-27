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
  static const int REQUEST_CACHE = SecurityConfigurerOrders.REQUEST_CACHE;

  /// Remember-me; publishes its services for the form login configurer.
  static const int REMEMBER_ME = SecurityConfigurerOrders.REMEMBER_ME;

  /// Anonymous principal; replaces the builder's default contributor.
  static const int ANONYMOUS = SecurityConfigurerOrders.ANONYMOUS;

  /// Form login; reads the manager and the remember-me services.
  static const int FORM_LOGIN = SecurityConfigurerOrders.FORM_LOGIN;

  /// HTTP Basic.
  static const int HTTP_BASIC = SecurityConfigurerOrders.HTTP_BASIC;

  /// Logout.
  static const int LOGOUT = SecurityConfigurerOrders.LOGOUT;
}
