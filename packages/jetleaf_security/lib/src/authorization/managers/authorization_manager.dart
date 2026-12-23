import '../../core/shared/typedefs.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

import '../../core/identity/authentication.dart';
import '../../core/shared/security_request.dart';
import './authorization_decision.dart';

/// {@template request_authorization_context}
/// The context supplied to request-level authorization managers.
///
/// It bundles the incoming [ServerHttpRequest] with any URI template variables
/// extracted during path matching, giving rules access to both the request and
/// the route parameters that led to it.
///
/// The class is the web adapter of [SecurityRequestContext]: [request] exposes
/// the incoming request through the transport-neutral [SecurityRequest], while
/// the original [ServerHttpRequest] stays available to web-specific code
/// through the constructor.
///
/// ### Contract and invariants
/// - [request] is the request being authorized, adapted to [SecurityRequest],
///   and is never `null`.
/// - [variables] is always an unmodifiable map.
/// - When no variables are supplied explicitly, [variables] resolves them from
///   [SecurityRequest.getPathVariables], which the router fills in from the
///   matched route template.
/// - A supplied map is copied into an unmodifiable view, so later mutation of
///   the caller's map does not change the context.
/// - Instances are safe to pass to several managers in sequence; request
///   variables are resolved on each access rather than cached.
///
/// ### Example
/// ```dart
/// final context = RequestAuthorizationContext(request);
/// final decision = manager.check(() => currentAuthentication(), context);
/// print(context.variables); // e.g. {"id": "42"}
/// ```
///
/// ### See also
/// - [AuthorizationManager]
/// {@endtemplate}
final class RequestAuthorizationContext implements SecurityRequestContext {
  /// The web request being authorized.
  ///
  /// It is kept so web-specific callers can still reach the full request. Use
  /// [request] for the neutral view that authorization rules consume.
  final ServerHttpRequest _request;

  @override
  SecurityRequest get request => ServerHttpSecurityRequest(_request);

  /// {@template request_authorization_context._variables}
  /// Explicit URI template variables supplied at construction, if any.
  ///
  /// When this is `null`, [variables] falls back to the request's path
  /// variables. The map is unmodifiable so callers cannot change it after
  /// construction.
  /// {@endtemplate}
  final Map<String, String>? _variables;

  @override
  Map<String, String> get variables {
    final explicit = _variables;
    if (explicit != null) return explicit;
    try {
      return Map<String, String>.unmodifiable(_request.getPathVariables());
    } on NoSuchMethodError {
      // Not every ServerHttpRequest implementation is backed by a router (test
      // doubles, for example). Authorization still works without variables.
      return const {};
    }
  }

  /// {@macro request_authorization_context}
  ///
  /// ### Parameters
  /// - [request]: the web request being authorized; it is exposed to rules
  ///   through [SecurityRequest].
  /// - [variables]: optional explicit URI template variables; when omitted they
  ///   are read from the request.
  RequestAuthorizationContext(ServerHttpRequest request, {Map<String, String>? variables})
      : _request = request,
        _variables =
            variables == null ? null : Map<String, String>.unmodifiable(variables);
}

/// {@template server_http_security_request}
/// Adapts a [ServerHttpRequest] to the transport-neutral [SecurityRequest].
///
/// Each member forwards to the matching accessor of the wrapped web request,
/// and the web-specific method type is rendered as its string form so the
/// expression engine can compare it without importing `jetleaf_web`.
///
/// ### Notes
/// The adapter lives here only until the neutral request types move to their
/// final module. Its members are direct forwarders; it adds no policy.
///
/// ### See Also
/// - [SecurityRequest]
/// - [RequestAuthorizationContext]
/// {@endtemplate}
final class ServerHttpSecurityRequest implements SecurityRequest {
  /// The web request this adapter reads.
  final ServerHttpRequest _request;

  /// {@macro server_http_security_request}
  const ServerHttpSecurityRequest(this._request);

  @override
  String getMethod() => _request.getMethod().toString();

  @override
  Uri getRequestURI() => _request.getRequestURI();

  @override
  String getOrigin() => _request.getOrigin();

  @override
  String getContextPath() => _request.getContextPath();

  @override
  String? getQueryString() => _request.getQueryString();

  @override
  Map<String, List<String>> getParameterMap() => _request.getParameterMap();

  @override
  Map<String, Object> getAttributes() => _request.getAttributes();

  @override
  Map<String, String> getPathVariables() => _request.getPathVariables();

  @override
  int getContentLength() => _request.getContentLength();
}

/// {@template authorization_manager}
/// A typed contract for deciding whether access should be granted.
///
/// An authorization manager evaluates a [context] of type `T` and returns an
/// [AuthorizationDecision]. The current authentication is supplied as a
/// zero-argument callback rather than as a value so it is resolved lazily: a
/// rule such as "permit all" never needs to read the security context.
///
/// ### Contract
/// - [check] must return an [AuthorizationDecision]; it never returns `null`.
/// - The authentication callback may return `null` for anonymous requests, and
///   managers must handle that case explicitly.
/// - Implementations must be deterministic for a given authentication and
///   context and safe to call concurrently.
/// - Implementations should avoid mutating [context] or the supplied
///   authentication object.
///
/// ### Example
/// ```dart
/// final class HasRoleManager
///     implements AuthorizationManager<RequestAuthorizationContext> {
///   const HasRoleManager(this.role);
///
///   final String role;
///
///   @override
///   AuthorizationDecision check(
///     AuthenticationSupplier authentication,
///     RequestAuthorizationContext context,
///   ) {
///     final principal = authentication();
///     if (principal == null) return AuthorizationDecision.denied;
///     final granted = principal.authorities.any((a) => a.authority == role);
///     return granted ? AuthorizationDecision.granted : AuthorizationDecision.denied;
///   }
/// }
/// ```
///
/// ### See also
/// - [AuthorizationDecision]
/// - [RequestAuthorizationContext]
/// - [AuthorizationManagers]
/// {@endtemplate}
abstract interface class AuthorizationManager<T> {
  /// Decides whether access is granted for [context].
  ///
  /// ### Parameters
  /// - [authentication] — a callback returning the current [Authentication], or
  ///   `null` for an anonymous request. It is invoked only when the rule needs
  ///   the identity.
  /// - [context] — the value being authorized, such as a
  ///   [RequestAuthorizationContext] or a method-invocation descriptor.
  ///
  /// ### Returns
  /// An [AuthorizationDecision] describing whether access is granted.
  ///
  /// ### Example
  /// ```dart
  /// final decision = manager.check(() => securityContext.authentication, context);
  /// if (!decision.isGranted) {
  ///   await entryPoint.commence(request, response, exception);
  /// }
  /// ```
  AuthorizationDecision check(AuthenticationSupplier authentication, T context);
}