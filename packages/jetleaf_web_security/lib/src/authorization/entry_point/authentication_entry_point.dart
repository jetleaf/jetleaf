import 'dart:convert';

import 'package:jetleaf_web/jetleaf_web.dart';

import 'package:jetleaf_security/core.dart';
import '../../filter/request/request_cache.dart';

/// {@template authentication_entry_point}
/// Contract for starting an authentication scheme when an unauthenticated
/// request tries to access a protected resource.
///
/// An entry point turns an authentication failure into a response that tells
/// the client how to proceed — for example, by issuing a challenge header or a
/// redirect. It is invoked for requests that have no usable authenticated
/// identity, while an [AccessDeniedHandler] handles requests that are
/// authenticated but insufficiently privileged.
///
/// ### Contract
/// - [commence] must write a complete response, including status and any
///   challenge headers the chosen scheme requires.
/// - Implementations must not attempt to authenticate the request themselves.
/// - Implementations must be safe to call concurrently for different requests.
///
/// ### Example
/// ```dart
/// final class WwwAuthenticateEntryPoint implements AuthenticationEntryPoint {
///   const WwwAuthenticateEntryPoint();
///
///   @override
///   Future<void> commence(ServerHttpRequest request, ServerHttpResponse response, AuthenticationException exception) async {
///     response.setStatus(HttpStatus.UNAUTHORIZED);
///     response.getHeaders().set('WWW-Authenticate', 'Bearer');
///   }
/// }
/// ```
///
/// ### See also
/// - [AccessDeniedHandler]
/// - [BearerAuthenticationEntryPoint]
/// - [AuthenticationException]
/// {@endtemplate}
abstract interface class AuthenticationEntryPoint {
  /// Writes the response that commences authentication.
  ///
  /// ### Parameters
  /// - [request] — the request that could not be authenticated.
  /// - [response] — the response to populate with a status and challenge.
  /// - [exception] — the [AuthenticationException] describing why the request
  ///   was not authenticated.
  ///
  /// ### Returns
  /// A future completing once the response has been written.
  Future<void> commence(ServerHttpRequest request, ServerHttpResponse response, AuthenticationException exception);
}

/// {@template bearer_authentication_entry_point}
/// An [AuthenticationEntryPoint] that writes an HTTP 401 response containing a
/// `WWW-Authenticate` challenge and a JSON error payload.
///
/// ### Contract and invariants
/// - The status is always [HttpStatus.UNAUTHORIZED].
/// - The challenge header has the form `Bearer realm="<realm>"`.
/// - The content type is [MediaType.APPLICATION_JSON] and the body contains
///   `error: unauthorized` plus the exception message.
/// - The class is stateless apart from its [realm] and has a `const` constructor.
///
/// ### Example
/// ```dart
/// const entryPoint = BearerAuthenticationEntryPoint(realm: 'admin');
/// await entryPoint.commence(request, response, exception);
/// ```
///
/// ### See also
/// - [AuthenticationEntryPoint]
/// {@endtemplate}
class BearerAuthenticationEntryPoint implements AuthenticationEntryPoint {
  /// Authentication realm included in the `WWW-Authenticate` header.
  final String realm;

  /// {@macro bearer_authentication_entry_point}
  const BearerAuthenticationEntryPoint({this.realm = 'Jetleaf'});

  @override
  Future<void> commence(ServerHttpRequest request, ServerHttpResponse response, AuthenticationException exception) async {
    response.setStatus(HttpStatus.UNAUTHORIZED);
    response.getHeaders().set('WWW-Authenticate', 'Bearer realm="$realm"');
    response.getHeaders().setContentType(MediaType.APPLICATION_JSON);
    final body = jsonEncode({
      'error': 'unauthorized',
      'message': exception.message,
    });
    final output = response.getBody();
    await output.writeString(body);
    await output.close();
  }
}
/// {@template authentication_entry_point_resolver}
/// Chooses which [AuthenticationEntryPoint] should challenge a request.
///
/// A single chain can expose several authentication schemes (bearer tokens for
/// APIs, HTTP Basic for tooling, a login redirect for browsers). The resolver is
/// the seam that inspects the request and returns the entry point matching the
/// credentials it carried, instead of hard-coding one challenge for the whole
/// chain.
///
/// ### Contract
/// - [resolve] always returns a usable entry point, falling back to a default.
/// - It must not write to the response; the returned entry point does that when
///   [AuthenticationEntryPoint.commence] is called.
/// - Implementations must be safe for concurrent requests.
///
/// ### Example
/// ```dart
/// final resolver = DelegatingAuthenticationEntryPoint(
///   defaultEntryPoint: const BearerAuthenticationEntryPoint(),
///   entryPoints: {
///     (request) => request.getHeaders().getFirst('Authorization')?.toLowerCase().startsWith('basic ') ?? false:
///         const BasicAuthenticationEntryPoint(),
///   },
/// );
/// ```
///
/// ### See also
/// - [AuthenticationEntryPoint]
/// - [DelegatingAuthenticationEntryPoint]
/// {@endtemplate}
abstract interface class AuthenticationEntryPointResolver {
  /// Returns the entry point to use for [request].
  ///
  /// ### Parameters
  /// - [request]: the request that could not be authenticated.
  ///
  /// ### Returns
  /// The first matching entry point, or the resolver's default.
  AuthenticationEntryPoint resolve(ServerHttpRequest request);
}

/// {@template entry_point_matcher}
/// Predicate deciding whether an [AuthenticationEntryPoint] applies to a request.
///
/// Matchers are plain functions so a deployment can key on any request property
/// (authorization scheme, path, `Accept` header) without a new class per rule.
/// {@endtemplate}
typedef EntryPointMatcher = bool Function(ServerHttpRequest request);

/// {@template delegating_authentication_entry_point}
/// An [AuthenticationEntryPoint] that selects a challenge from ordered rules.
///
/// Rules are evaluated in insertion order; the first matcher that returns
/// `true` wins. When none matches, [defaultEntryPoint] is used. It also
/// implements [AuthenticationEntryPointResolver] so a filter can ask for the
/// selection without writing a response.
///
/// ### Contract and invariants
/// - The rule map keeps insertion order and is not modified after construction.
/// - [resolve] never returns `null`.
/// - [commence] delegates to the resolved entry point exactly once.
///
/// ### Example
/// ```dart
/// final entryPoint = DelegatingAuthenticationEntryPoint(
///   defaultEntryPoint: const BearerAuthenticationEntryPoint(),
///   entryPoints: {
///     (request) => request.obtainPathVariables().isNotEmpty: const BasicAuthenticationEntryPoint(),
///   },
/// );
/// ```
///
/// ### See also
/// - [AuthenticationEntryPointResolver]
/// - [BearerAuthenticationEntryPoint]
/// - [BasicAuthenticationEntryPoint]
/// {@endtemplate}
class DelegatingAuthenticationEntryPoint implements AuthenticationEntryPoint, AuthenticationEntryPointResolver {
  /// Ordered rules mapping a request predicate to the entry point it selects.
  final Map<EntryPointMatcher, AuthenticationEntryPoint> entryPoints;

  /// Entry point used when no rule matches.
  final AuthenticationEntryPoint defaultEntryPoint;

  /// {@macro delegating_authentication_entry_point}
  ///
  /// ### Parameters
  /// - [defaultEntryPoint]: challenge used when no rule matches.
  /// - [entryPoints]: ordered rules; the first matching rule wins.
  DelegatingAuthenticationEntryPoint({
    required this.defaultEntryPoint,
    Map<EntryPointMatcher, AuthenticationEntryPoint> entryPoints = const {},
  }) : entryPoints = Map.unmodifiable(entryPoints);

  @override
  AuthenticationEntryPoint resolve(ServerHttpRequest request) {
    for (final rule in entryPoints.entries) {
      if (rule.key(request)) return rule.value;
    }
    return defaultEntryPoint;
  }

  @override
  Future<void> commence(ServerHttpRequest request, ServerHttpResponse response, AuthenticationException exception) =>
      resolve(request).commence(request, response, exception);
}

/// {@template basic_authentication_entry_point}
/// An [AuthenticationEntryPoint] that writes an HTTP Basic challenge.
///
/// The response is a 401 with `WWW-Authenticate: Basic realm="<realm>",
/// charset="UTF-8"` and a JSON error payload, mirroring
/// [BearerAuthenticationEntryPoint] for the Basic scheme.
///
/// ### Contract and invariants
/// - The status is always [HttpStatus.UNAUTHORIZED].
/// - The realm is quoted and the charset is declared so clients know the
///   credential encoding.
/// - The class is stateless apart from [realm] and has a `const` constructor.
///
/// ### Example
/// ```dart
/// const entryPoint = BasicAuthenticationEntryPoint(realm: 'Admin');
/// await entryPoint.commence(request, response, exception);
/// ```
///
/// ### See also
/// - [AuthenticationEntryPoint]
/// - `BasicAuthenticationFilter`
/// {@endtemplate}
class BasicAuthenticationEntryPoint implements AuthenticationEntryPoint {
  /// Authentication realm included in the `WWW-Authenticate` header.
  final String realm;

  /// {@macro basic_authentication_entry_point}
  const BasicAuthenticationEntryPoint({this.realm = 'Jetleaf'});

  @override
  Future<void> commence(ServerHttpRequest request, ServerHttpResponse response, AuthenticationException exception) async {
    response.setStatus(HttpStatus.UNAUTHORIZED);
    response.getHeaders().set(HttpHeaders.WWW_AUTHENTICATE, 'Basic realm="$realm", charset="UTF-8"');
    response.getHeaders().setContentType(MediaType.APPLICATION_JSON);
    final body = jsonEncode({
      'error': 'unauthorized',
      'message': exception.message,
    });
    final output = response.getBody();
    await output.writeString(body);
    await output.close();
  }
}

/// {@template login_url_authentication_entry_point}
/// An [AuthenticationEntryPoint] that redirects to a login page.
///
/// Before redirecting it saves the current request through [requestCache], so
/// the success handler can send the user back to what they originally asked
/// for. The redirect target is encoded with
/// [ServerHttpResponse.encodeRedirectUrl].
///
/// ### Contract and invariants
/// - The response is a redirect to [loginFormUrl], never a 401.
/// - Saving uses the configured [requestCache]; with [NullRequestCache] nothing
///   is stored.
/// - The class is stateless apart from its fields.
///
/// ### Example
/// ```dart
/// final entryPoint = LoginUrlAuthenticationEntryPoint(
///   '/login',
///   requestCache: HttpSessionRequestCache(),
/// );
/// ```
///
/// ### See also
/// - [AuthenticationEntryPoint]
/// - [RequestCache]
/// - `SavedRequestAwareAuthenticationSuccessHandler`
/// {@endtemplate}
class LoginUrlAuthenticationEntryPoint implements AuthenticationEntryPoint {
  /// Login page the client is redirected to.
  final String loginFormUrl;

  /// Cache used to remember the interrupted request.
  final RequestCache requestCache;

  /// {@macro login_url_authentication_entry_point}
  ///
  /// ### Parameters
  /// - [loginFormUrl]: the login page location.
  /// - [requestCache]: storage for the interrupted request; stores nothing by
  ///   default.
  const LoginUrlAuthenticationEntryPoint(
    this.loginFormUrl, {
    this.requestCache = const NullRequestCache(),
  });

  @override
  Future<void> commence(ServerHttpRequest request, ServerHttpResponse response, AuthenticationException exception) async {
    await requestCache.saveRequest(request, response);
    final encoded = await response.encodeRedirectUrl(loginFormUrl);
    await response.sendRedirect(encoded);
  }
}
