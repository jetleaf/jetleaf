import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;
import 'package:jetleaf_web/jetleaf_web.dart';

import '../../authorization/entry_point/authentication_entry_point.dart';
import '../../core/identity/authentication.dart';
import '../../core/shared/exceptions.dart';
import '../request/request_cache.dart';

/// Callback invoked when an authentication mechanism accepts a request.
///
/// A success handler decides what the client sees next: a redirect to the
/// originally requested page, a JSON body for an API, or a cookie write. The
/// filter that performed the authentication owns the [Authentication] and has
/// already stored it in the security context when the handler runs.
///
/// ### Contract
/// - [onAuthenticationSuccess] runs exactly once for a successful attempt.
/// - It must write a complete response when it does not continue the chain.
/// - Implementations must be safe to call for concurrent requests.
///
/// ### Example
/// ```dart
/// final class JsonSuccessHandler implements AuthenticationSuccessHandler {
///   const JsonSuccessHandler();
///
///   @override
///   Future<void> onAuthenticationSuccess(
///     ServerHttpRequest request,
///     ServerHttpResponse response,
///     Authentication authentication,
///   ) async {
///     response.setStatus(HttpStatus.OK);
///     await response.getBody().writeString('{"user":"${authentication.name}"}');
///   }
/// }
/// ```
///
/// ### See also
/// - [SimpleUrlAuthenticationSuccessHandler]
/// - [SavedRequestAwareAuthenticationSuccessHandler]
abstract interface class AuthenticationSuccessHandler {
  /// Handles a successful authentication.
  ///
  /// ### Parameters
  /// - [request]: the request that was authenticated.
  /// - [response]: the response to write.
  /// - [authentication]: the trusted result.
  ///
  /// ### Returns
  /// A future completing when the response has been written.
  Future<void> onAuthenticationSuccess(ServerHttpRequest request, ServerHttpResponse response, Authentication authentication);
}

/// Callback invoked when an authentication mechanism rejects a request.
///
/// Failure handling is separate from success handling so a deployment can show
/// a login page with an error for browsers and a machine-readable body for API
/// clients. The security context has already been cleared when the handler
/// runs.
///
/// ### Contract
/// - [onAuthenticationFailure] runs exactly once for a failed attempt.
/// - It must not rethrow the [AuthenticationException] unless it also wants the
///   surrounding exception translation to render a response.
/// - Implementations must be safe to call for concurrent requests.
///
/// ### Example
/// ```dart
/// final handler = SimpleUrlAuthenticationFailureHandler('/login?error');
/// await handler.onAuthenticationFailure(request, response, exception);
/// ```
///
/// ### See also
/// - [SimpleUrlAuthenticationFailureHandler]
/// - [AuthenticationEntryPointFailureHandler]
abstract interface class AuthenticationFailureHandler {
  /// Handles a failed authentication.
  ///
  /// ### Parameters
  /// - [request]: the request that failed.
  /// - [response]: the response to write.
  /// - [exception]: why the credentials were rejected.
  ///
  /// ### Returns
  /// A future completing when the response has been written.
  Future<void> onAuthenticationFailure(ServerHttpRequest request, ServerHttpResponse response, AuthenticationException exception);
}

/// [AuthenticationSuccessHandler] that redirects the client to a URL.
///
/// By default the saved request, when present, wins; otherwise
/// [defaultTargetUrl] is used. Set [alwaysUseDefaultTargetUrl] to ignore the
/// saved request.
///
/// ### Contract and invariants
/// - The redirect location is encoded through
///   [ServerHttpResponse.encodeRedirectUrl] before [ServerHttpResponse.sendRedirect].
/// - The stored request is not removed by this handler; use
///   [SavedRequestAwareAuthenticationSuccessHandler] for that.
///
/// ### Example
/// ```dart
/// final handler = SimpleUrlAuthenticationSuccessHandler(defaultTargetUrl: '/home');
/// await handler.onAuthenticationSuccess(request, response, authentication);
/// ```
///
/// ### See also
/// - [AuthenticationSuccessHandler]
class SimpleUrlAuthenticationSuccessHandler with EqualsAndHashCode implements AuthenticationSuccessHandler {
  /// URL used when no saved request should be replayed.
  final String defaultTargetUrl;

  /// Whether [defaultTargetUrl] is used even when a saved request exists.
  final bool alwaysUseDefaultTargetUrl;

  /// Creates the redirecting handler.
  ///
  /// ### Parameters
  /// - [defaultTargetUrl]: fallback location; defaults to `/`.
  /// - [alwaysUseDefaultTargetUrl]: ignore the saved request when `true`.
  SimpleUrlAuthenticationSuccessHandler({
    this.defaultTargetUrl = '/',
    this.alwaysUseDefaultTargetUrl = false,
  });

  @override
  Future<void> onAuthenticationSuccess(ServerHttpRequest request, ServerHttpResponse response, Authentication authentication) async {
    final target = alwaysUseDefaultTargetUrl ? defaultTargetUrl : _savedOrDefault(request);
    final encoded = await response.encodeRedirectUrl(target);
    await response.sendRedirect(encoded);
  }

  /// Resolves the saved request URL, falling back to [defaultTargetUrl].
  ///
  /// ### Parameters
  /// - [request]: the authenticated request.
  ///
  /// ### Returns
  /// The saved redirect URL or [defaultTargetUrl].
  String _savedOrDefault(ServerHttpRequest request) {
    final saved = request.getAttribute(RequestCache.SAVED_REQUEST_ATTRIBUTE);
    return saved is SavedRequest ? saved.getRedirectUrl() : defaultTargetUrl;
  }

  @override
  List<Object?> equalizedProperties() => [runtimeType, defaultTargetUrl, alwaysUseDefaultTargetUrl];
}

/// [AuthenticationSuccessHandler] that replays the request saved before login.
///
/// It reads [RequestCache.SAVED_REQUEST_ATTRIBUTE], redirects to the saved URL
/// when it is present, and removes both the attribute and the cache entry so the
/// request is replayed only once. Without a saved request it redirects to
/// [SimpleUrlAuthenticationSuccessHandler.defaultTargetUrl].
///
/// ### Example
/// ```dart
/// final handler = SavedRequestAwareAuthenticationSuccessHandler(
///   defaultTargetUrl: '/dashboard',
///   requestCache: HttpSessionRequestCache(),
/// );
/// ```
///
/// ### See also
/// - [SimpleUrlAuthenticationSuccessHandler]
/// - [RequestCacheAwareFilter]
class SavedRequestAwareAuthenticationSuccessHandler extends SimpleUrlAuthenticationSuccessHandler {
  /// Cache cleared after the saved request is consumed; `null` clears only the
  /// request attribute.
  final RequestCache? requestCache;

  /// Creates the replaying handler.
  ///
  /// ### Parameters
  /// - [defaultTargetUrl]: fallback location; defaults to `/`.
  /// - [alwaysUseDefaultTargetUrl]: ignore the saved request when `true`.
  /// - [requestCache]: optional cache to remove the consumed snapshot from.
  SavedRequestAwareAuthenticationSuccessHandler({
    super.defaultTargetUrl,
    super.alwaysUseDefaultTargetUrl,
    this.requestCache,
  });

  @override
  Future<void> onAuthenticationSuccess(ServerHttpRequest request, ServerHttpResponse response, Authentication authentication) async {
    final saved = request.getAttribute(RequestCache.SAVED_REQUEST_ATTRIBUTE);
    if (saved is SavedRequest && !alwaysUseDefaultTargetUrl) {
      request.removeAttribute(RequestCache.SAVED_REQUEST_ATTRIBUTE);
      await requestCache?.removeRequest(request);
      final encoded = await response.encodeRedirectUrl(saved.getRedirectUrl());
      await response.sendRedirect(encoded);
      return;
    }
    await super.onAuthenticationSuccess(request, response, authentication);
  }
}

/// [AuthenticationFailureHandler] that redirects to a failure URL.
///
/// When [failureUrl] is `null` the handler writes a bare
/// [HttpStatus.UNAUTHORIZED] response instead, which suits API clients that do
/// not follow redirects.
///
/// ### Example
/// ```dart
/// final handler = SimpleUrlAuthenticationFailureHandler('/login?error');
/// await handler.onAuthenticationFailure(request, response, exception);
/// ```
///
/// ### See also
/// - [AuthenticationFailureHandler]
class SimpleUrlAuthenticationFailureHandler with EqualsAndHashCode implements AuthenticationFailureHandler {
  /// Redirect target, or `null` for a 401 response.
  final String? failureUrl;

  /// Creates the redirecting failure handler.
  ///
  /// ### Parameters
  /// - [failureUrl]: the location to redirect to, or `null` for a 401.
  SimpleUrlAuthenticationFailureHandler([this.failureUrl = '/login?error']);

  @override
  Future<void> onAuthenticationFailure(ServerHttpRequest request, ServerHttpResponse response, AuthenticationException exception) async {
    final url = failureUrl;
    if (url == null) {
      response.setStatus(HttpStatus.UNAUTHORIZED);
      return;
    }
    final encoded = await response.encodeRedirectUrl(url);
    await response.sendRedirect(encoded);
  }

  @override
  List<Object?> equalizedProperties() => [runtimeType, failureUrl];
}

/// [AuthenticationFailureHandler] that delegates to an entry point.
///
/// Use it when a failure should produce the same challenge a protected request
/// would, for example a `WWW-Authenticate: Basic` response.
///
/// ### Example
/// ```dart
/// final handler = AuthenticationEntryPointFailureHandler(
///   const BasicAuthenticationEntryPoint(),
/// );
/// ```
///
/// ### See also
/// - [AuthenticationEntryPoint]
final class AuthenticationEntryPointFailureHandler implements AuthenticationFailureHandler {
  /// Entry point that writes the challenge.
  final AuthenticationEntryPoint entryPoint;

  /// Creates the delegating handler.
  ///
  /// ### Parameters
  /// - [entryPoint]: the challenge writer.
  const AuthenticationEntryPointFailureHandler(this.entryPoint);

  @override
  Future<void> onAuthenticationFailure(ServerHttpRequest request, ServerHttpResponse response, AuthenticationException exception) =>
      entryPoint.commence(request, response, exception);
}
