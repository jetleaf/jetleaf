import 'package:jetleaf_web/jetleaf_web.dart';

import '../../core/identity/authentication.dart';
import './session_authentication_strategy.dart';

/// {@template change_session_id_authentication_strategy}
/// A [SessionAuthenticationStrategy] that protects against session fixation by
/// moving session state into a session with a new identifier.
///
/// `dart:io` does not expose an API to mint a session identifier and register
/// it with the server, so an identifier cannot be replaced in place. Instead
/// this strategy copies every attribute from the existing session, invalidates
/// it, and asks the request for a session again. For the `dart:io` transport the
/// invalidated native session makes the request mint a fresh identifier, and
/// the transport writes the matching `DARTSESSID` cookie itself. The attributes
/// are then restored on the new session.
///
/// ### Contract and invariants
/// - If the request has no existing session, the strategy does nothing.
/// - All attribute names and values from the previous session are carried over
///   when a new identifier is obtained.
/// - The previous session is invalidated before the new one is requested,
///   preventing a pre-authentication identifier from being reused.
/// - When the transport cannot produce a different identifier, the strategy
///   does not pretend it rotated: it expires [cookieName] so the next request
///   starts without the stale identifier.
///
/// ### Notes
/// - Rotation succeeds only when the transport can hand out a new identifier
///   after invalidation. `dart:io` can, because its request accessor creates a
///   session when the previous one is destroyed.
/// - The fallback cookie uses [cookieName]; configure it for the transport in
///   use (`HttpSession.DARTSESSID` for `dart:io`, `HttpSession.JSESSIONID` for
///   servlet-style transports).
///
/// ### Example
/// ```dart
/// const strategy = ChangeSessionIdAuthenticationStrategy(
///   cookieName: HttpSession.DARTSESSID,
///   path: '/',
/// );
/// await strategy.onAuthentication(result, request, response);
/// ```
///
/// ### See also
/// - [SessionFixationProtectionStrategy]
/// - [SessionAuthenticationStrategy]
/// {@endtemplate}
class ChangeSessionIdAuthenticationStrategy implements SessionAuthenticationStrategy {
  /// Cookie name expired when the transport cannot rotate the identifier.
  final String cookieName;

  /// Cookie path used when expiring [cookieName].
  final String path;

  /// {@macro change_session_id_authentication_strategy}
  const ChangeSessionIdAuthenticationStrategy({
    this.cookieName = HttpSession.JSESSIONID,
    this.path = '/',
  });

  /// Migrates the current session into a new one.
  ///
  /// ### Parameters
  /// - [authentication] — the trusted result; accepted for interface conformance
  ///   but not used by this strategy.
  /// - [request] — the request whose existing session is migrated, if any.
  /// - [response] — the response that receives an expiring cookie when rotation
  ///   is impossible.
  ///
  /// ### Returns
  /// A future completing once the old session is invalidated, the attributes
  /// are restored on the new session, and any fallback cookie is written.
  ///
  /// ### Throws
  /// Propagates errors from the session implementation when attributes cannot
  /// be read or written.
  @override
  Future<void> onAuthentication(Authentication authentication, ServerHttpRequest request, ServerHttpResponse response) async {
    final previous = request.getSession(false);
    if (previous == null) return;

    final previousId = previous.getId();
    final attributes = <String, Object?>{
      for (final name in previous.getAttributeNames()) name: previous.getAttribute(name),
    };

    previous.invalidate();

    final fresh = request.getSession(true);
    if (fresh != null && fresh.isValid() && fresh.getId() != previousId) {
      attributes.forEach(fresh.setAttribute);
      return;
    }

    // The transport reused or refused to replace the identifier. Do not claim
    // rotation happened: expire the cookie so the next request starts clean.
    final cookie = ResponseCookie(
      name: cookieName,
      value: '',
      path: path,
      maxAge: Duration.zero,
      httpOnly: true,
      sameSite: 'Lax',
    );
    response.getHeaders().add(HttpHeaders.SET_COOKIE, cookie.toString());
  }
}

/// {@template session_fixation_protection_strategy}
/// A named [SessionAuthenticationStrategy] for session-fixation protection.
///
/// This type delegates to [ChangeSessionIdAuthenticationStrategy], giving
/// configuration code a descriptive name for the protection policy while
/// keeping the migration behaviour in one place.
///
/// ### Contract and invariants
/// - Delegation is one-to-one: every call is forwarded unchanged.
/// - A custom [delegate] can be supplied to replace the default behaviour.
///
/// ### Example
/// ```dart
/// const strategy = SessionFixationProtectionStrategy();
/// await strategy.onAuthentication(result, request, response);
/// ```
///
/// ### See also
/// - [ChangeSessionIdAuthenticationStrategy]
/// - [SessionAuthenticationStrategy]
/// {@endtemplate}
final class SessionFixationProtectionStrategy implements SessionAuthenticationStrategy {
  /// Delegate performing the actual migration.
  final ChangeSessionIdAuthenticationStrategy delegate;

  /// {@macro session_fixation_protection_strategy}
  const SessionFixationProtectionStrategy([this.delegate = const ChangeSessionIdAuthenticationStrategy()]);

  /// Forwards the call to [delegate].
  ///
  /// ### Parameters
  /// - [authentication] — the trusted authentication result.
  /// - [request] — the current HTTP request.
  /// - [response] — the current HTTP response.
  ///
  /// ### Returns
  /// A future completing when the delegate finishes.
  @override
  Future<void> onAuthentication(Authentication authentication, ServerHttpRequest request, ServerHttpResponse response) => delegate.onAuthentication(authentication, request, response);
}
