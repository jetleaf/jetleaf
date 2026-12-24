import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web_security/filter.dart';

/// Redirects after logout while flushing the cookies written by the logout
/// handlers.
///
/// A plain `sendRedirect` commits the response before the local header copy
/// (the expired remember-me cookie, for example) is propagated to the
/// underlying response. Writing the status, `Location` and an empty body
/// explicitly sends those headers.
final class PortalLogoutSuccessHandler implements LogoutSuccessHandler {
  /// Target of the redirect.
  final String redirectUrl;

  /// Creates the handler.
  const PortalLogoutSuccessHandler(this.redirectUrl);

  @override
  Future<void> onLogoutSuccess(
    ServerHttpRequest request,
    ServerHttpResponse response,
    Authentication? authentication,
  ) async {
    final encoded = await response.encodeRedirectUrl(redirectUrl);
    response.setStatus(HttpStatus.FOUND);
    response.getHeaders().set(HttpHeaders.LOCATION, encoded);
    await response.getBody().close();
  }
}
