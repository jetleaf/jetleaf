import '../../core/shared/typedefs.dart';
import './authorization_decision.dart';
import './authorization_manager.dart';

/// {@template authorization_managers}
/// Factory helpers for composing [AuthorizationManager] instances.
///
/// The helpers in this class combine managers with boolean logic:
/// [anyOf] grants when at least one delegate grants, and [allOf] grants only
/// when every delegate grants. Both short-circuit, so later delegates are not
/// consulted once the outcome is decided.
///
/// ### Contract and invariants
/// - Returned managers consult their delegates in the order supplied.
/// - [anyOf] stops at the first granted decision; [allOf] stops at the first
///   denial.
/// - Abstention is propagated: when no delegate grants or denies, [anyOf]
///   abstains if any delegate abstained and denies otherwise; [allOf] abstains
///   if any delegate abstained and grants otherwise.
/// - An empty delegate list makes [anyOf] deny and [allOf] grant.
/// - Delegate lists are copied into an unmodifiable list, so later mutation of
///   the caller's list does not affect the manager.
///
/// ### Example
/// ```dart
/// final manager = AuthorizationManagers.allOf<String>([
///   AuthenticatedAuthorizationManager<String>(),
///   HasAuthorityManager<String>('ROLE_ADMIN'),
/// ]);
///
/// final decision = manager.check(() => currentAuthentication(), 'resource');
/// ```
///
/// ### See also
/// - [AuthorizationManager]
/// - [AuthorizationDecision]
/// {@endtemplate}
abstract final class AuthorizationManagers {
  /// {@template authorization_managers._constructor}
  /// Private constructor preventing instantiation of this utility class.
  /// {@endtemplate}
  /// {@macro authorization_managers}
  const AuthorizationManagers._();

  /// Creates a manager that grants when any [delegates] grants.
  ///
  /// Delegates are evaluated in order and evaluation stops at the first
  /// granted decision.
  ///
  /// ### Parameters
  /// - [delegates] — the managers to combine; an empty list always denies.
  /// - [predicate] — optional filter; only delegates for which it returns
  ///   `true` take part. This is the Dart form of the predicate overload: pass
  ///   it as the second positional argument, for example
  ///   `AuthorizationManagers.anyOf(delegates, (m) => m is AuthorityAuthorizationManager)`.
  ///
  /// ### Returns
  /// An [AuthorizationManager] implementing the "any of" rule.
  static AuthorizationManager<T> anyOf<T>(
    List<AuthorizationManager<T>> delegates, [
    bool Function(AuthorizationManager<T> manager)? predicate,
  ]) {
    final selected = predicate == null
        ? List<AuthorizationManager<T>>.unmodifiable(delegates)
        : List<AuthorizationManager<T>>.unmodifiable(delegates.where(predicate));
    return _AnyOfAuthorizationManager(selected);
  }

  /// Creates a manager that grants only when every [delegates] grants.
  ///
  /// Delegates are evaluated in order and evaluation stops at the first
  /// denial.
  ///
  /// ### Parameters
  /// - [delegates] — the managers to combine; an empty list always grants.
  ///
  /// ### Returns
  /// An [AuthorizationManager] implementing the "all of" rule.
  static AuthorizationManager<T> allOf<T>(List<AuthorizationManager<T>> delegates) =>
      _AllOfAuthorizationManager(List<AuthorizationManager<T>>.unmodifiable(delegates));
}

/// {@template permit_all_authorization_manager}
/// An [AuthorizationManager] that always grants access.
///
/// Because it never reads the authentication callback, it is the cheapest rule
/// for public endpoints.
///
/// ### Contract and invariants
/// - [check] always returns [AuthorizationDecision.GRANTED].
/// - The class is stateless and has a `const` constructor.
///
/// ### Example
/// ```dart
/// const manager = PermitAllAuthorizationManager<RequestAuthorizationContext>();
/// assert(manager.check(() => null, context).isGranted());
/// ```
///
/// ### See also
/// - [DenyAllAuthorizationManager]
/// - [AuthorizationManagers]
/// {@endtemplate}
final class PermitAllAuthorizationManager<T> implements AuthorizationManager<T> {
  /// {@macro permit_all_authorization_manager}
  const PermitAllAuthorizationManager();

  /// Returns [AuthorizationDecision.GRANTED] without consulting its arguments.
  ///
  /// ### Parameters
  /// - [authentication] — ignored.
  /// - [context] — ignored.
  ///
  /// ### Returns
  /// [AuthorizationDecision.GRANTED].
  @override
  AuthorizationDecision check(AuthenticationSupplier authentication, T context) => AuthorizationDecision.GRANTED;
}

/// {@template deny_all_authorization_manager}
/// An [AuthorizationManager] that always denies access.
///
/// It is useful for endpoints that are permanently disabled or for building
/// composed rules with an explicit deny fallback.
///
/// ### Contract and invariants
/// - [check] always returns [AuthorizationDecision.DENIED].
/// - The class is stateless and has a `const` constructor.
///
/// ### Example
/// ```dart
/// const manager = DenyAllAuthorizationManager<RequestAuthorizationContext>();
/// assert(!manager.check(() => null, context).isGranted());
/// ```
///
/// ### See also
/// - [PermitAllAuthorizationManager]
/// - [AuthorizationManagers]
/// {@endtemplate}
final class DenyAllAuthorizationManager<T> implements AuthorizationManager<T> {
  /// {@macro deny_all_authorization_manager}
  const DenyAllAuthorizationManager();

  /// Returns [AuthorizationDecision.DENIED] without consulting its arguments.
  ///
  /// ### Parameters
  /// - [authentication] — ignored.
  /// - [context] — ignored.
  ///
  /// ### Returns
  /// [AuthorizationDecision.DENIED].
  @override
  AuthorizationDecision check(AuthenticationSupplier authentication, T context) => AuthorizationDecision.DENIED;
}

/// {@template authorization_managers._any_of_authorization_manager}
/// Internal manager implementing the "any delegate grants" rule.
///
/// ### Contract and invariants
/// - Created only by [AuthorizationManagers.anyOf].
/// - Stops at the first granted decision.
/// - Otherwise denies when any delegate denied, and abstains only when no
///   delegate granted or denied but at least one abstained.
/// {@endtemplate}
final class _AnyOfAuthorizationManager<T> implements AuthorizationManager<T> {
  /// Delegates consulted in order.
  final List<AuthorizationManager<T>> delegates;

  /// {@macro authorization_managers._any_of_authorization_manager}
  const _AnyOfAuthorizationManager(this.delegates);

  /// Returns the first granted decision, otherwise the combined fallback.
  ///
  /// ### Parameters
  /// - [authentication] — authentication callback forwarded to each delegate.
  /// - [context] — context forwarded to each delegate.
  ///
  /// ### Returns
  /// [AuthorizationDecision.GRANTED] on the first grant;
  /// [AuthorizationDecision.ABSTAINED] when no delegate granted but one
  /// abstained; [AuthorizationDecision.DENIED] otherwise.
  @override
  AuthorizationDecision check(AuthenticationSupplier authentication, T context) {
    var sawAbstention = false;
    var sawDenial = false;
    for (final delegate in delegates) {
      final decision = delegate.check(authentication, context);
      if (decision.isGranted()) {
        return AuthorizationDecision.GRANTED;
      }
      if (decision.isDenied()) {
        sawDenial = true;
      } else {
        sawAbstention = true;
      }
    }

    if (sawDenial) return AuthorizationDecision.DENIED;
    return sawAbstention ? AuthorizationDecision.ABSTAINED : AuthorizationDecision.DENIED;
  }
}

/// {@template authorization_managers._all_of_authorization_manager}
/// Internal manager implementing the "every delegate grants" rule.
///
/// ### Contract and invariants
/// - Created only by [AuthorizationManagers.allOf].
/// - Stops at the first denial.
/// - Otherwise abstains when at least one delegate abstained, and grants when
///   every delegate granted.
/// {@endtemplate}
final class _AllOfAuthorizationManager<T> implements AuthorizationManager<T> {
  /// Delegates consulted in order.
  final List<AuthorizationManager<T>> delegates;

  /// {@macro authorization_managers._all_of_authorization_manager}
  const _AllOfAuthorizationManager(this.delegates);

  /// Returns the first denial, otherwise the combined fallback.
  ///
  /// ### Parameters
  /// - [authentication] — authentication callback forwarded to each delegate.
  /// - [context] — context forwarded to each delegate.
  ///
  /// ### Returns
  /// [AuthorizationDecision.DENIED] on the first denial;
  /// [AuthorizationDecision.ABSTAINED] when none denied but one abstained;
  /// [AuthorizationDecision.GRANTED] otherwise.
  @override
  AuthorizationDecision check(AuthenticationSupplier authentication, T context) {
    var sawAbstention = false;
    for (final delegate in delegates) {
      final decision = delegate.check(authentication, context);
      if (decision.isDenied()) {
        return AuthorizationDecision.DENIED;
      }
      if (decision.isAbstained()) {
        sawAbstention = true;
      }
    }
    return sawAbstention ? AuthorizationDecision.ABSTAINED : AuthorizationDecision.GRANTED;
  }
}