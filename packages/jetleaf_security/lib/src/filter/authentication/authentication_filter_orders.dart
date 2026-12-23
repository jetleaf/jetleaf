import '../chain/filter_orders.dart';

/// Order slots for the filters that establish or tear down an identity.
///
/// These values are now folded into [SecurityFilterOrders], which is the single
/// canonical order table and the lookup used by `addFilterBefore` and
/// `addFilterAfter`. This class is kept as a source-compatible alias so existing
/// imports keep compiling; new code should read [SecurityFilterOrders]
/// directly.
///
/// ### Notes
/// The values are expressed relative to [SecurityFilterOrders.authentication]:
/// request caching and the login filters run before it, remember-me after it.
///
/// ### See Also
/// - [SecurityFilterOrders]
abstract final class AuthenticationFilterOrders {
  /// Exposes a previously saved request to the rest of the chain.
  static const int requestCacheAware = SecurityFilterOrders.requestCacheAware;

  /// Terminates a matching logout request and clears the identity.
  static const int logout = SecurityFilterOrders.logout;

  /// Renders the generated login page for a matching GET request.
  static const int loginPage = SecurityFilterOrders.loginPage;

  /// Processes a posted username and password.
  static const int formLogin = SecurityFilterOrders.formLogin;

  /// Processes an `Authorization: Basic` header.
  static const int basic = SecurityFilterOrders.basic;

  /// Restores an identity from a remember-me cookie.
  static const int rememberMe = SecurityFilterOrders.rememberMe;
}
