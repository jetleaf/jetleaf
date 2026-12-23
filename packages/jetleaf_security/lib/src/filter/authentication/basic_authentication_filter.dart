import 'dart:convert';

import 'package:jetleaf_web/jetleaf_web.dart';

import '../../authentication/core/authentication_manager.dart';
import '../../authentication/remember_me/remember_me_services.dart';
import '../../authentication/session/session_authentication_strategy.dart';
import '../../authentication/core/username_password_authentication_token.dart';
import '../../authorization/entry_point/authentication_entry_point.dart';
import '../../core/shared/exceptions.dart';
import '../../core/identity/security_context_holder.dart';
import './authentication_filter_orders.dart';
import '../chain/security_filter.dart';

/// Authenticates requests carrying an `Authorization: Basic` header.
///
/// The header is decoded into a username and password, verified through
/// [authenticationManager], and the result is stored in the security context.
/// A rejected or malformed header is answered by [authenticationEntryPoint]
/// with a Basic challenge instead of an exception, so the client learns which
/// scheme to use.
///
/// ### Contract and invariants
/// - Requests without a Basic header pass through untouched.
/// - An already authenticated context is never replaced.
/// - A successfully authenticated request continues the chain; a failed one
///   is terminated with a 401 challenge.
/// - Base64 and UTF-8 decoding failures are reported as
///   [AuthenticationException], never as a Dart core exception.
/// - The header scheme is matched case-insensitively, as required by RFC 7235.
/// - It runs at [AuthenticationFilterOrders.basic], after the context is bound
///   and before the generic authentication filter.
///
/// ### Example
/// ```dart
/// final filter = BasicAuthenticationFilter(
///   authenticationManager: manager,
///   authenticationEntryPoint: const BasicAuthenticationEntryPoint(realm: 'Admin'),
/// );
/// ```
///
/// ### See also
/// - [BasicAuthenticationEntryPoint]
/// - `AuthenticationFilter`
class BasicAuthenticationFilter extends SecurityFilter {
  /// Manager that verifies the decoded credentials.
  final AuthenticationManager authenticationManager;

  /// Challenge written when credentials are missing or rejected.
  final AuthenticationEntryPoint authenticationEntryPoint;

  /// Session policy applied after a successful authentication.
  final SessionAuthenticationStrategy sessionAuthenticationStrategy;

  /// Optional remember-me services notified of success and failure.
  final RememberMeServices? rememberMeServices;

  /// Charset used to decode the credential bytes.
  final Encoding credentialsCharset;

  /// {@macro basic_authentication_filter}
  BasicAuthenticationFilter({
    required this.authenticationManager,
    AuthenticationEntryPoint? authenticationEntryPoint,
    SessionAuthenticationStrategy? sessionAuthenticationStrategy,
    this.rememberMeServices,
    this.credentialsCharset = utf8,
  })  : authenticationEntryPoint = authenticationEntryPoint ?? const BasicAuthenticationEntryPoint(),
        sessionAuthenticationStrategy = sessionAuthenticationStrategy ?? const NullAuthenticatedSessionStrategy();

  @override
  int get order => AuthenticationFilterOrders.basic;

  @override
  Future<void> doFilter(ServerHttpRequest request, ServerHttpResponse response, FilterChain chain) async {
    final header = request.getHeaders().getFirst(HttpHeaders.AUTHORIZATION);
    if (header == null) {
      await chain.next(request, response);
      return;
    }

    final separator = header.indexOf(RegExp(r'\s'));
    if (separator < 0 || header.substring(0, separator).toLowerCase() != 'basic') {
      await chain.next(request, response);
      return;
    }

    final existing = SecurityContextHolder.getContext().authentication;
    if (existing != null && existing.isAuthenticated) {
      await chain.next(request, response);
      return;
    }

    final encoded = header.substring(separator + 1).trim();
    if (encoded.isEmpty) {
      await authenticationEntryPoint.commence(
        request,
        response,
        AuthenticationException('Empty Basic authentication token'),
      );
      return;
    }

    try {
      final decoded = credentialsCharset.decode(base64Decode(encoded));
      final colonIndex = decoded.indexOf(':');
      if (colonIndex <= 0) {
        throw AuthenticationException('Basic authentication token must contain a username and password');
      }

      final token = UsernamePasswordAuthenticationToken.unauthenticated(
        principal: decoded.substring(0, colonIndex),
        credentials: decoded.substring(colonIndex + 1),
      );
      final authenticated = await authenticationManager.authenticate(token);
      SecurityContextHolder.getContext().authentication = authenticated;
      await sessionAuthenticationStrategy.onAuthentication(authenticated, request, response);
      await rememberMeServices?.loginSuccess(request, response, authenticated);
      await chain.next(request, response);
    } on AuthenticationException catch (exception) {
      SecurityContextHolder.clearContext();
      await rememberMeServices?.loginFail(request, response);
      await authenticationEntryPoint.commence(request, response, exception);
    } on FormatException {
      SecurityContextHolder.clearContext();
      await authenticationEntryPoint.commence(
        request,
        response,
        AuthenticationException('Failed to decode Basic authentication token'),
      );
    }
  }
}
