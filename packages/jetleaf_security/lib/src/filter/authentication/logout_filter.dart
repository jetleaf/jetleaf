import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;
import 'package:jetleaf_web/jetleaf_web.dart';

import '../../authentication/remember_me/remember_me_services.dart';
import '../../core/identity/authentication.dart';
import '../../core/identity/security_context_holder.dart';
import './authentication_filter_orders.dart';
import '../chain/security_filter.dart';
import '../chain/security_filter_chain.dart';

/// One step of a logout: invalidate state, clear a cookie or delete a record.
///
/// Handlers run in the order they are registered by [LogoutFilter], before the
/// success handler writes the response. Splitting them keeps each cleanup
/// concern independent and lets an application add its own step (revoke a
/// token, audit the event) without editing the filter.
///
/// ### Contract
/// - [logout] receives the authentication captured before any handler ran, so
///   a later handler still knows the identity after an earlier one cleared it.
/// - A handler must not write the final logout response; that is the success
///   handler's job.
/// - Errors propagate and stop the remaining handlers.
///
/// ### Example
/// ```dart
/// final handler = SecurityContextLogoutHandler(invalidateHttpSession: true);
/// await handler.logout(request, response, authentication);
/// ```
///
/// ### See also
/// - [SecurityContextLogoutHandler]
/// - [CookieClearingLogoutHandler]
/// - [LogoutSuccessHandler]
abstract interface class LogoutHandler {
  /// Performs one cleanup step.
  ///
  /// ### Parameters
  /// - [request]: the logout request.
  /// - [response]: the response that may receive expiring cookies.
  /// - [authentication]: the identity captured before cleanup, or `null`.
  ///
  /// ### Returns
  /// A future completing when the step finishes.
  Future<void> logout(ServerHttpRequest request, ServerHttpResponse response, Authentication? authentication);
}

/// Writes the response after every [LogoutHandler] has run.
///
/// ### Contract
/// - [onLogoutSuccess] writes a complete response, usually a redirect or a
///   `204 No Content`.
/// - It runs once per logout request.
///
/// ### Example
/// ```dart
/// final handler = SimpleUrlLogoutSuccessHandler('/login?logout');
/// await handler.onLogoutSuccess(request, response, authentication);
/// ```
///
/// ### See also
/// - [LogoutHandler]
abstract interface class LogoutSuccessHandler {
  /// Writes the logout response.
  ///
  /// ### Parameters
  /// - [request]: the logout request.
  /// - [response]: the response to write.
  /// - [authentication]: the identity that was logged out, or `null`.
  ///
  /// ### Returns
  /// A future completing when the response has been written.
  Future<void> onLogoutSuccess(ServerHttpRequest request, ServerHttpResponse response, Authentication? authentication);
}

/// Invalidates the HTTP session and clears the security context.
///
/// ### Contract and invariants
/// - [invalidateHttpSession] destroys an existing session; it never creates one.
/// - [clearAuthentication] clears the context bound to the current zone.
/// - Invalidation runs before clearing, so a failing invalidation still leaves
///   the context cleared only if it does not throw. Both steps are independent.
///
/// ### Example
/// ```dart
/// final handler = SecurityContextLogoutHandler(invalidateHttpSession: false);
/// ```
///
/// ### See also
/// - [LogoutHandler]
final class SecurityContextLogoutHandler implements LogoutHandler {
  /// Whether an existing session is invalidated.
  final bool invalidateHttpSession;

  /// Whether the security context is cleared.
  final bool clearAuthentication;

  /// Creates the handler.
  ///
  /// ### Parameters
  /// - [invalidateHttpSession]: invalidate the session; defaults to `true`.
  /// - [clearAuthentication]: clear the context; defaults to `true`.
  const SecurityContextLogoutHandler({
    this.invalidateHttpSession = true,
    this.clearAuthentication = true,
  });

  @override
  Future<void> logout(ServerHttpRequest request, ServerHttpResponse response, Authentication? authentication) async {
    if (invalidateHttpSession) {
      request.getSession(false)?.invalidate();
    }
    if (clearAuthentication) {
      SecurityContextHolder.clearContext();
    }
  }
}

/// Expires the named cookies.
///
/// Use it to clear session or application cookies that the transport does not
/// invalidate together with the session.
///
/// ### Contract and invariants
/// - Each name produces one `Set-Cookie` header with an empty value and
///   `Max-Age=0`.
/// - The attribute path defaults to `/` so the browser matches the original
///   cookie.
///
/// ### Example
/// ```dart
/// final handler = CookieClearingLogoutHandler(['SESSION', 'remember-me']);
/// ```
///
/// ### See also
/// - [CsrfLogoutHandler]
final class CookieClearingLogoutHandler implements LogoutHandler {
  /// Cookie names to expire.
  final List<String> cookieNames;

  /// Path attribute written on the expiring cookies.
  final String cookiePath;

  /// Creates the handler.
  ///
  /// ### Parameters
  /// - [cookieNames]: the cookies to expire.
  /// - [cookiePath]: the path attribute; defaults to `/`.
  CookieClearingLogoutHandler(this.cookieNames, {this.cookiePath = '/'});

  @override
  Future<void> logout(ServerHttpRequest request, ServerHttpResponse response, Authentication? authentication) async {
    for (final name in cookieNames) {
      final cookie = ResponseCookie(
        name: name,
        value: '',
        maxAge: Duration.zero,
        path: cookiePath,
      );
      response.getHeaders().add(HttpHeaders.SET_COOKIE, cookie.toString());
    }
  }
}

/// Clears the double-submit CSRF cookie.
///
/// The CSRF filter stores its token in a cookie and compares it with a request
/// header, so there is no server-side state to delete. Expiring the cookie is
/// enough to make a later request obtain a fresh token.
///
/// ### Contract and invariants
/// - The named cookie is expired on the response and removed from the request's
///   cookie collection.
/// - It does nothing when the cookie is absent from the request.
///
/// ### Example
/// ```dart
/// final handler = CsrfLogoutHandler(cookieName: 'XSRF-TOKEN');
/// ```
///
/// ### See also
/// - [CookieClearingLogoutHandler]
final class CsrfLogoutHandler implements LogoutHandler {
  /// Name of the CSRF cookie.
  final String cookieName;

  /// Creates the handler.
  ///
  /// ### Parameters
  /// - [cookieName]: the CSRF cookie name; matches the CSRF configuration.
  const CsrfLogoutHandler({this.cookieName = 'XSRF-TOKEN'});

  @override
  Future<void> logout(ServerHttpRequest request, ServerHttpResponse response, Authentication? authentication) async {
    if (request.getCookies().get(cookieName) == null) return;
    request.getCookies().removeCookie(cookieName);
    final cookie = ResponseCookie(
      name: cookieName,
      value: '',
      maxAge: Duration.zero,
      path: '/',
    );
    response.getHeaders().add(HttpHeaders.SET_COOKIE, cookie.toString());
  }
}

/// Clears the remember-me cookie and its server-side record.
///
/// ### Contract and invariants
/// - Delegates to [RememberMeServices.logout], which expires the cookie and
///   removes persistent tokens for the user.
///
/// ### Example
/// ```dart
/// final handler = RememberMeLogoutHandler(services);
/// ```
///
/// ### See also
/// - [RememberMeServices]
final class RememberMeLogoutHandler implements LogoutHandler {
  /// Services that own the cookie and the token records.
  final RememberMeServices rememberMeServices;

  /// Creates the handler.
  ///
  /// ### Parameters
  /// - [rememberMeServices]: the remember-me mechanism to clean up.
  const RememberMeLogoutHandler(this.rememberMeServices);

  @override
  Future<void> logout(ServerHttpRequest request, ServerHttpResponse response, Authentication? authentication) =>
      rememberMeServices.logout(request, response, authentication);
}

/// [LogoutSuccessHandler] that redirects to a URL.
///
/// ### Contract and invariants
/// - The target is encoded with [ServerHttpResponse.encodeRedirectUrl] before
///   [ServerHttpResponse.sendRedirect].
///
/// ### Example
/// ```dart
/// final handler = SimpleUrlLogoutSuccessHandler('/login?logout');
/// ```
///
/// ### See also
/// - [LogoutSuccessHandler]
class SimpleUrlLogoutSuccessHandler with EqualsAndHashCode implements LogoutSuccessHandler {
  /// Redirect target.
  final String logoutSuccessUrl;

  /// Creates the redirecting handler.
  ///
  /// ### Parameters
  /// - [logoutSuccessUrl]: where the client is sent; defaults to
  ///   `/login?logout`.
  SimpleUrlLogoutSuccessHandler([this.logoutSuccessUrl = '/login?logout']);

  @override
  Future<void> onLogoutSuccess(ServerHttpRequest request, ServerHttpResponse response, Authentication? authentication) async {
    final encoded = await response.encodeRedirectUrl(logoutSuccessUrl);
    await response.sendRedirect(encoded);
  }

  @override
  List<Object?> equalizedProperties() => [runtimeType, logoutSuccessUrl];
}

/// Runs logout handlers and writes the success response for a matching request.
///
/// ### Contract and invariants
/// - The request matcher defaults to `POST /logout`, which prevents a
///   cross-site link from logging a user out.
/// - Handlers run in registration order with the authentication captured before
///   the first one runs.
/// - The filter terminates a matching request; it never calls the chain.
/// - It runs at [AuthenticationFilterOrders.logout], immediately after the
///   context is bound and before any authentication filter.
///
/// ### Example
/// ```dart
/// final filter = LogoutFilter(
///   logoutHandlers: [SecurityContextLogoutHandler()],
///   logoutSuccessHandler: SimpleUrlLogoutSuccessHandler('/login?logout'),
/// );
/// ```
///
/// ### See also
/// - [LogoutHandler]
/// - [LogoutSuccessHandler]
class LogoutFilter extends SecurityFilter {
  /// Matcher selecting the logout request.
  final RequestMatcher logoutRequestMatcher;

  /// Cleanup steps run in order.
  final List<LogoutHandler> logoutHandlers;

  /// Writes the final response.
  final LogoutSuccessHandler logoutSuccessHandler;

  /// {@macro logout_filter}
  LogoutFilter({
    RequestMatcher? logoutRequestMatcher,
    List<LogoutHandler> logoutHandlers = const [],
    LogoutSuccessHandler? logoutSuccessHandler,
  })  : logoutRequestMatcher = logoutRequestMatcher ?? PathPatternMatcher('/logout', method: 'POST'),
        logoutHandlers = List.unmodifiable(logoutHandlers),
        logoutSuccessHandler = logoutSuccessHandler ?? SimpleUrlLogoutSuccessHandler();

  @override
  int get order => AuthenticationFilterOrders.logout;

  @override
  Future<void> doFilter(ServerHttpRequest request, ServerHttpResponse response, FilterChain chain) async {
    if (!logoutRequestMatcher.matches(request)) {
      await chain.next(request, response);
      return;
    }

    final authentication = SecurityContextHolder.getContext().authentication;
    for (final handler in logoutHandlers) {
      await handler.logout(request, response, authentication);
    }
    await logoutSuccessHandler.onLogoutSuccess(request, response, authentication);
  }
}
