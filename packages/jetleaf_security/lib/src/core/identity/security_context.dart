import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import './authentication.dart';

/// {@template security_context}
/// Holds the [Authentication] associated with the current execution context.
///
/// A context is a small mutable carrier for a single request: once bound to a
/// zone it is shared only by code running in that zone, so concurrent requests
/// on one isolate never observe each other's identity. A context with a `null`
/// authentication represents an unauthenticated request.
///
/// Value equality compares the authentication by reference, so two contexts
/// holding the same token instance are equal and mutating that token (for
/// example revoking its trust) never changes the context's hash.
///
/// ### Example
/// ```dart
/// final context = SecurityContext(token);
/// context.authentication = null; // clear after logout
/// context.updateAuthentication(token); // equivalent method form
/// ```
///
/// ### See also
/// - [Authentication] — the token carried by the context.
/// {@endtemplate}
class SecurityContext with EqualsAndHashCode {
  /// The currently authenticated principal, or `null` if unauthenticated.
  Authentication? authentication;

  /// {@macro security_context}
  ///
  /// Omitting [authentication] creates an empty, unauthenticated context.
  SecurityContext([this.authentication]);

  /// Sets the authentication carried by this context.
  ///
  /// Equivalent to assigning [authentication] directly. Provided for callers
  /// that prefer an explicit method, including fluent configuration code.
  ///
  /// ### Parameters
  /// - [authentication]: the trusted token to store, or `null` to clear it.
  void updateAuthentication(Authentication? authentication) {
    this.authentication = authentication;
  }

  @override
  String toString() => 'SecurityContext(authentication: $authentication)';

  /// Contributes the runtime type and the identity of [authentication] to
  /// equality and hashing.
  ///
  /// [identityHashCode] is used instead of the token's value equality because
  /// tokens are mutable: revoking trust or erasing credentials would otherwise
  /// change the context's hash after it was stored in a set or map.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [runtimeType, identityHashCode(authentication)];
}