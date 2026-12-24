import '../chain/filter_orders.dart';

/// Order slots for the OAuth2 login filters.
///
/// The two filters are expressed relative to
/// [SecurityFilterOrders.AUTHENTICATION] so the login family stays grouped
/// around one anchor. They do not collide with the form-login, Basic or
/// remember-me slots: the authorization redirect runs after form login, and the
/// callback runs after Basic.
///
/// ### See also
/// - [SecurityFilterOrders] - the canonical order table.
abstract final class OAuth2FilterOrders {
  /// Redirects a request for a client registration to the provider.
  static const int AUTHORIZATION_REQUEST = SecurityFilterOrders.AUTHENTICATION - 5;

  /// Handles the provider callback and establishes the authenticated user.
  static const int LOGIN = SecurityFilterOrders.AUTHENTICATION - 3;
}
