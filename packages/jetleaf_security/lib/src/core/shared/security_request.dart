/// {@template security_request}
/// A transport-neutral view of the HTTP request an authorization rule reads.
///
/// The expression language and request-level authorization managers need a
/// small, stable set of request data: the method, the URI and its path, the
/// origin, the context path, the raw query string, parameters, attributes,
/// path variables and the content length. Depending on `jetleaf_web` directly
/// for that data couples security rules to one HTTP stack, so this contract
/// isolates the data instead.
///
/// ### Contract and invariants
/// - Implementations return the same values on repeated calls for one request.
/// - [obtainRequestURI] is the path-and-query URI the client sent, not the full
///   absolute URI; use [obtainOrigin] for the scheme and authority.
/// - Collections returned by [obtainAttributes], [obtainParameterMap] and
///   [obtainPathVariables] describe the request at call time and may be empty but
///   are never `null`.
///
/// ### Notes
/// `jetleaf_web` supplies an adapter from its `ServerHttpRequest` to this
/// interface. Security code depends on this contract, not on the web package,
/// so a different HTTP stack only needs its own adapter.
///
/// ### See Also
/// - [SecurityRequestContext]
/// {@endtemplate}
abstract interface class SecurityRequest {
  /// Returns the HTTP method of the request, such as `GET` or `POST`.
  String obtainMethod();

  /// Returns the path-and-query URI as sent by the client.
  ///
  /// The URI carries no scheme or authority; [Uri.path] is the request path and
  /// [Uri.query] the raw query without the leading `?`.
  Uri obtainRequestURI();

  /// Returns the origin of the request, typically the scheme, host and port.
  ///
  /// It is the value rules inspect for `hasIpAddress(...)`, which parses the
  /// host out of it and falls back to the raw value when it is not a URI.
  String obtainOrigin();

  /// Returns the context path under which the application is deployed.
  ///
  /// The value is an empty string when the application is mounted at the root.
  String obtainContextPath();

  /// Returns the raw query string, or `null` when the request has none.
  String? obtainQueryString();

  /// Returns all request parameters, each name mapped to every value it had.
  Map<String, List<String>> obtainParameterMap();

  /// Returns the request-scoped attributes set by filters and handlers.
  Map<String, Object> obtainAttributes();

  /// Returns the URI template variables extracted for the matched route.
  ///
  /// The map is empty when the route has no variables or the request was not
  /// routed.
  Map<String, String> obtainPathVariables();

  /// Returns the declared length of the request body in bytes, or a negative
  /// value when the length is unknown.
  int obtainContentLength();
}

/// {@template security_request_context}
/// The minimal context an expression authorization manager reads.
///
/// It exposes the [obtainRequest] being authorized, when the caller has one, and the
/// URI template [obtainVariables] that led to it. Method-security checks usually have
/// no request; URL rules supply one through a request adapter.
///
/// ### Contract and invariants
/// - [obtainRequest] is `null` when the check is not bound to an HTTP request.
/// - [obtainVariables] is never `null`; it is empty when the route has no variables.
/// - Implementations do not mutate the underlying request.
///
/// ### See Also
/// - [SecurityRequest]
/// {@endtemplate}
abstract interface class SecurityRequestContext {
  /// The request being authorized, or `null` for a non-request check.
  SecurityRequest? obtainRequest();

  /// URI template variables for the matched route.
  Map<String, String> obtainVariables();
}
