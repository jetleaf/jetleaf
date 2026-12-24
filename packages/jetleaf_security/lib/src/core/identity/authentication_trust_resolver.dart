import '../../authentication/core/anonymous_authentication_token.dart';
import './authentication.dart';

/// {@template remember_me_authentication}
/// Marker contract for an [Authentication] produced by a remember-me mechanism.
///
/// A remember-me token is authenticated but is not equivalent to a full
/// interactive login, so [AuthenticationTrustResolver.isFullyAuthenticated]
/// treats it as untrusted for sensitive operations. Token types opt in by
/// implementing this interface, which lets the resolver recognize subclasses
/// with an `is` check instead of comparing exact runtime types.
///
/// ### Contract
/// - Implementations are still [Authentication]s and must satisfy that contract.
/// - The marker carries no members; it exists only for classification.
///
/// ### See also
/// - [AuthenticationTrustResolver] — the classifier that consumes it.
/// {@endtemplate}
abstract interface class RememberMeAuthentication implements Authentication {}

/// {@template authentication_trust_resolver}
/// Distinguishes anonymous, remembered, and fully authenticated principals.
///
/// Trust classification matters at the HTTP boundary: an anonymous token
/// reports `isAuthenticated() == true` so that requests can progress through the
/// filter chain, but it must never be mistaken for a fully authenticated user
/// when deciding between an authentication challenge and an access-denied
/// response.
///
/// Implementations are stateless classifiers and may be shared across
/// concurrent requests.
///
/// ### Example
/// ```dart
/// final resolver = AuthenticationTrustResolverImpl();
/// if (resolver.isAnonymous(authentication)) {
///   entryPoint.commence(request, response);
/// }
/// ```
///
/// ### See also
/// - [Authentication] — the token being classified.
/// - [AuthenticationTrustResolverImpl] — the default implementation.
/// {@endtemplate}
abstract interface class AuthenticationTrustResolver {
  /// Whether [authentication] is anonymous, including when it is `null`.
  ///
  /// ### Parameters
  /// - [authentication]: the token to classify; `null` is treated as anonymous.
  ///
  /// ### Returns
  /// `true` when no real identity has been established.
  bool isAnonymous(Authentication? authentication);

  /// Whether [authentication] represents a remembered principal.
  ///
  /// ### Parameters
  /// - [authentication]: the token to classify; `null` is never remembered.
  ///
  /// ### Returns
  /// `true` when the token was issued by a remember-me mechanism.
  bool isRememberMe(Authentication? authentication);

  /// Whether [authentication] is trusted and carries a real identity.
  ///
  /// ### Parameters
  /// - [authentication]: the token to classify; `null` is never fully trusted.
  ///
  /// ### Returns
  /// `true` only when the token is authenticated, non-anonymous, and not a
  /// remember-me token.
  bool isFullyAuthenticated(Authentication? authentication);
}

/// {@template authentication_trust_resolver_impl}
/// Default [AuthenticationTrustResolver] implementation.
///
/// Anonymous tokens are recognized with an `is` check against
/// [AnonymousAuthenticationToken], so subclasses are classified correctly.
/// Remember-me tokens are recognized in three ways, in order:
/// the [RememberMeAuthentication] marker, registered
/// [rememberMeTokenMatchers] predicates, and finally exact
/// [rememberMeTokenTypes].
///
/// Exact type matching cannot see subclasses, because Dart's [Type] object
/// offers no supertype test outside reflection. Prefer the marker or a
/// predicate when the remember-me token may be subclassed.
///
/// The registered lists are treated as immutable after construction; the
/// resolver itself holds no request state and is safe to reuse.
///
/// ### Example
/// ```dart
/// final resolver = AuthenticationTrustResolverImpl(
///   rememberMeTokenMatchers: [(token) => token is RememberMeAuthentication],
/// );
/// ```
/// {@endtemplate}
final class AuthenticationTrustResolverImpl implements AuthenticationTrustResolver {
  /// Concrete token types that are treated as remember-me tokens.
  ///
  /// Matching is exact: a subclass of a registered type is not recognized.
  /// Use [rememberMeTokenMatchers] or [RememberMeAuthentication] for
  /// hierarchies.
  final List<Type> rememberMeTokenTypes;

  /// Predicates that classify a token as remember-me.
  ///
  /// Each predicate receives the non-null authentication and returns `true`
  /// when it should be treated as remembered. They run before the exact
  /// [rememberMeTokenTypes] check and can use `is` to match subclasses.
  final List<bool Function(Authentication)> rememberMeTokenMatchers;

  /// {@macro authentication_trust_resolver_impl}
  const AuthenticationTrustResolverImpl({
    this.rememberMeTokenTypes = const [],
    this.rememberMeTokenMatchers = const [],
  });

  @override
  bool isAnonymous(Authentication? authentication) => authentication == null || authentication is AnonymousAuthenticationToken;

  @override
  bool isRememberMe(Authentication? authentication) {
    if (authentication == null) return false;
    if (authentication is RememberMeAuthentication) return true;
    for (final matcher in rememberMeTokenMatchers) {
      if (matcher(authentication)) return true;
    }
    for (final type in rememberMeTokenTypes) {
      if (authentication.runtimeType == type) return true;
    }
    return false;
  }

  @override
  bool isFullyAuthenticated(Authentication? authentication) => authentication != null &&
    authentication.isAuthenticated() &&
    !isAnonymous(authentication) &&
    !isRememberMe(authentication);
}