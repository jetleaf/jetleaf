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
/// The values are expressed relative to [SecurityFilterOrders.AUTHENTICATION]:
/// request caching and the login filters run before it, remember-me after it.
///
/// ### See Also
/// - [SecurityFilterOrders]
abstract final class AuthenticationFilterOrders {
  /// Exposes a previously saved request to the rest of the chain.
  static const int REQUEST_CACHE_AWARE = SecurityFilterOrders.REQUEST_CACHE_AWARE;

  /// Terminates a matching logout request and clears the identity.
  static const int LOGOUT = SecurityFilterOrders.LOGOUT;

  /// Renders the generated login page for a matching GET request.
  static const int LOGIN_PAGE = SecurityFilterOrders.LOGIN_PAGE;

  /// Processes a posted username and password.
  static const int FORM_LOGIN = SecurityFilterOrders.FORM_LOGIN;

  /// Processes an `Authorization: Basic` header.
  static const int BASIC = SecurityFilterOrders.BASIC;

  /// Restores an identity from a remember-me cookie.
  static const int REMEMBER_ME = SecurityFilterOrders.REMEMBER_ME;
}
