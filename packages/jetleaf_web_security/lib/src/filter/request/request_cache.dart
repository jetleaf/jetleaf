import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;
import 'package:jetleaf_web/jetleaf_web.dart';

/// Snapshot of a request that was interrupted by an authentication challenge.
///
/// When an `AuthenticationEntryPoint` starts a login flow it saves the request
/// the user originally wanted, so the flow can send them back after a
/// successful login. The snapshot keeps the method, the request URI and the
/// parsed parameters; it deliberately does not keep the body, which may already
/// have been consumed and may contain secrets.
///
/// ### Contract and invariants
/// - [requestUri] is the path plus query string as reported by
///   [ServerHttpRequest.getRequestURI].
/// - [parameters] is a deep, unmodifiable copy of
///   [ServerHttpRequest.getParameterMap].
/// - Value equality compares the method, URI and parameters, so two snapshots
///   of the same request are interchangeable.
///
/// ### Example
/// ```dart
/// final cache = HttpSessionRequestCache();
/// await cache.saveRequest(request, response);
/// final saved = await cache.obtainRequest(request);
/// print(saved?.obtainRedirectUrl()); // /orders?page=2
/// ```
///
/// ### See also
/// - [RequestCache]
/// - `RequestCacheAwareFilter`
class SavedRequest with EqualsAndHashCode {
  /// HTTP method of the saved request, such as `GET` or `POST`.
  final String method;

  /// Path and query string of the saved request.
  final String requestUri;

  /// Parameters of the saved request, copied and made unmodifiable.
  final Map<String, List<String>> parameters;

  /// Creates a snapshot from the supplied request parts.
  ///
  /// ### Parameters
  /// - [method]: the HTTP method name.
  /// - [requestUri]: the path and query string.
  /// - [parameters]: the parsed parameters; each value list is copied and made
  ///   unmodifiable.
  SavedRequest({
    required this.method,
    required this.requestUri,
    Map<String, List<String>> parameters = const {},
  }) : parameters = Map.unmodifiable({
    for (final entry in parameters.entries)
      entry.key: List<String>.unmodifiable(entry.value),
  });

  /// Returns every value recorded for the parameter [name].
  ///
  /// ### Parameters
  /// - [name]: the parameter to look up.
  ///
  /// ### Returns
  /// The recorded values, or an empty list when the parameter was absent.
  List<String> obtainParameterValues(String name) => parameters[name] ?? const [];

  /// Returns the URL a client should be sent to in order to replay the request.
  ///
  /// ### Returns
  /// [requestUri], which already carries the original query string.
  String obtainRedirectUrl() => requestUri;

  @override
  List<Object?> equalizedProperties() => [runtimeType, method, requestUri, parameters];
}

/// Stores and retrieves the request interrupted by an authentication challenge.
///
/// A cache is the bridge between an entry point that starts a login flow and the
/// component that finishes it. Implementations decide where the snapshot lives:
/// an HTTP session survives a redirect, an in-memory map is suitable for tests,
/// and [NullRequestCache] disables the feature.
///
/// ### Contract
/// - [saveRequest] records the current request; it must not fail when no
///   storage is available, it simply does nothing.
/// - [obtainRequest] returns the snapshot for the current user, or `null`.
/// - [removeRequest] drops the snapshot once it has been replayed.
/// - Implementations must be safe to call for concurrent requests; they key on
///   the request's own session or state, never on shared mutable fields.
///
/// ### Example
/// ```dart
/// final cache = HttpSessionRequestCache();
/// await cache.saveRequest(request, response);
/// ```
///
/// ### See also
/// - [SavedRequest]
/// - [HttpSessionRequestCache]
/// - [NullRequestCache]
abstract interface class RequestCache {
  /// Request attribute under which `RequestCacheAwareFilter` exposes the saved
  /// request to later filters and handlers.
  static const String SAVED_REQUEST_ATTRIBUTE = 'jetleaf.security.requestCache.savedRequest';

  /// Saves the current request for replay after a successful login.
  ///
  /// ### Parameters
  /// - [request]: the request to snapshot.
  /// - [response]: the response that may be used to create storage such as a
  ///   session cookie.
  ///
  /// ### Returns
  /// A future completing when the snapshot has been stored or skipped.
  Future<void> saveRequest(ServerHttpRequest request, ServerHttpResponse response);

  /// Returns the saved request for the current user, if one exists.
  ///
  /// ### Parameters
  /// - [request]: the request whose storage is consulted.
  ///
  /// ### Returns
  /// The saved [SavedRequest], or `null` when nothing was saved.
  Future<SavedRequest?> obtainRequest(ServerHttpRequest request);

  /// Removes the saved request for the current user.
  ///
  /// ### Parameters
  /// - [request]: the request whose storage is cleared.
  ///
  /// ### Returns
  /// A future completing when the snapshot has been removed.
  Future<void> removeRequest(ServerHttpRequest request);
}

/// [RequestCache] that stores nothing.
///
/// Use it for stateless applications or tests where replaying an interrupted
/// request is not wanted. Every operation completes without side effects.
///
/// ### Example
/// ```dart
/// const cache = NullRequestCache();
/// print(await cache.obtainRequest(request)); // null
/// ```
///
/// ### See also
/// - [RequestCache]
final class NullRequestCache implements RequestCache {
  /// Creates the no-op cache.
  const NullRequestCache();

  @override
  Future<void> saveRequest(ServerHttpRequest request, ServerHttpResponse response) async {}

  @override
  Future<SavedRequest?> obtainRequest(ServerHttpRequest request) async => null;

  @override
  Future<void> removeRequest(ServerHttpRequest request) async {}
}

/// [RequestCache] backed by the HTTP session.
///
/// The snapshot is written under [sessionAttributeName] in the request's
/// session and read back on the next request that carries the same session
/// cookie. Saving asks for a session with `create` enabled when
/// [createSession] is `true`; reading and removing never create one.
///
/// ### Contract and invariants
/// - Without an existing session, [obtainRequest] and [removeRequest] return `null`
///   and do nothing.
/// - With [createSession] disabled, [saveRequest] only writes into an existing
///   session.
/// - The stored value is a [SavedRequest]; any other value is ignored.
///
/// ### Example
/// ```dart
/// final cache = HttpSessionRequestCache(createSession: false);
/// await cache.saveRequest(request, response);
/// ```
///
/// ### See also
/// - [RequestCache]
/// - [SavedRequest]
final class HttpSessionRequestCache implements RequestCache {
  /// Session attribute used to store the snapshot.
  final String sessionAttributeName;

  /// Whether [saveRequest] may create a session.
  final bool createSession;

  /// Creates the session-backed cache.
  ///
  /// ### Parameters
  /// - [sessionAttributeName]: the attribute key; defaults to
  ///   `JETLEAF_SAVED_REQUEST`.
  /// - [createSession]: whether saving may create a session; defaults to
  ///   `true`.
  const HttpSessionRequestCache({
    this.sessionAttributeName = 'JETLEAF_SAVED_REQUEST',
    this.createSession = true,
  });

  @override
  Future<void> saveRequest(ServerHttpRequest request, ServerHttpResponse response) async {
    final session = request.getSession(createSession);
    if (session == null) return;

    session.setAttribute(
      sessionAttributeName,
      SavedRequest(
        method: request.getMethod().toString(),
        requestUri: request.getRequestURI().toString(),
        parameters: request.getParameterMap(),
      ),
    );
  }

  @override
  Future<SavedRequest?> obtainRequest(ServerHttpRequest request) async {
    final session = request.getSession(false);
    final stored = session?.getAttribute(sessionAttributeName);
    return stored is SavedRequest ? stored : null;
  }

  @override
  Future<void> removeRequest(ServerHttpRequest request) async {
    request.getSession(false)?.removeAttribute(sessionAttributeName);
  }
}
