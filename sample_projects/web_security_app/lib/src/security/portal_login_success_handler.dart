import 'package:jetleaf_web/jetleaf_web.dart' hide CsrfTokenRepository;
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web_security/filter.dart';

/// Sends the session cookie and the pending security headers before a login
/// redirect, then replays the saved request when there is one.
///
/// Two transport details motivate this handler:
/// - Rotating the session id at login creates a new session, but `dart:io`
///   does not emit its `Set-Cookie` once a redirect has been written. Without
///   the cookie the client keeps the invalidated identifier and loses the
///   login on the next request.
/// - Local response headers (the session cookie, the remember-me cookie) are
///   only propagated to the underlying response when the body stream is
///   created. A bare redirect skips that step, so the cookies would be
///   silently dropped.
///
/// Writing the status, the `Location` header and an empty body explicitly
/// flushes every pending header exactly once.
final class PortalLoginSuccessHandler implements AuthenticationSuccessHandler {
  /// Target used when no request was saved.
  final String defaultTargetUrl;

  /// Cache that stores the interrupted request, or null to keep the snapshot.
  final RequestCache? requestCache;

  /// Repository whose token is rotated after a successful login.
  final CsrfTokenRepository? csrfTokenRepository;

  /// Creates the handler.
  const PortalLoginSuccessHandler({
    this.defaultTargetUrl = '/',
    this.requestCache,
    this.csrfTokenRepository,
  });

  @override
  Future<void> onAuthenticationSuccess(
    ServerHttpRequest request,
    ServerHttpResponse response,
    Authentication authentication,
  ) async {
    final session = request.getSession(true);
    if (session != null && session.isValid()) {
      final id = session.getId();
      final alreadySent = request.getCookies().getAll().any(
        (cookie) => cookie.getName() == HttpSession.DARTSESSID && cookie.getValue() == id,
      );
      if (!alreadySent) {
        response.getHeaders().add(
          HttpHeaders.SET_COOKIE,
          '${HttpSession.DARTSESSID}=$id; Path=/; HttpOnly',
        );
      }
    }

    final saved = request.getAttribute(RequestCache.SAVED_REQUEST_ATTRIBUTE);
    var target = defaultTargetUrl;
    if (saved is SavedRequest) {
      request.removeAttribute(RequestCache.SAVED_REQUEST_ATTRIBUTE);
      await requestCache?.removeRequest(request);
      target = saved.obtainRedirectUrl();
    }

    // A token obtained before the login must not survive it.
    await csrfTokenRepository?.rotateToken(request, response);

    final encoded = await response.encodeRedirectUrl(target);
    response.setStatus(HttpStatus.FOUND);
    response.getHeaders().set(HttpHeaders.LOCATION, encoded);
    await response.getBody().close();
  }
}
