import '../../core/shared/exceptions.dart';
import '../managers/authorization_decision.dart';
import './acl_permission_evaluator.dart';

/// {@template acl_authorization_check}
/// Turns a permission check into a [AuthorizationDecision] or a Jetleaf
/// [AccessDeniedException].
///
/// The evaluator answers a boolean, but callers often need either a tri-state
/// decision (for combinators) or an exception (for a boundary that must abort).
/// This helper centralizes the translation so every ACL-protected call site
/// denies with the same exception type and a consistent message.
///
/// ### Contract and invariants
/// - [decide] never throws; it maps the boolean to a granted or denied
///   decision (never abstained).
/// - [denial] returns `null` when access is granted and an exception otherwise.
/// - [enforce] throws exactly the exception [denial] would return.
/// - The wrapped evaluator is responsible for failing closed.
///
/// ### Example
/// ```dart
/// final check = AclAuthorizationCheck(evaluator);
/// check.enforce(authentication, invoice, 'approve');
/// ```
///
/// ### See Also
/// - [AuthorizationDecision]
/// - [AccessDeniedException]
/// {@endtemplate}
final class AclAuthorizationCheck {
  /// The evaluator consulted for each check.
  final AclPermissionEvaluator evaluator;

  /// {@macro acl_authorization_check}
  ///
  /// ### Parameters
  /// - [evaluator]: the ACL-backed evaluator to wrap.
  const AclAuthorizationCheck(this.evaluator);

  /// Converts a permission check into a decision.
  ///
  /// ### Parameters
  /// - [authentication]: the current authentication, or `null`.
  /// - [target]: the domain object or `ObjectIdentity`.
  /// - [permission]: the requested permission name.
  ///
  /// ### Returns
  /// [AuthorizationDecision.granted] or [AuthorizationDecision.denied].
  AuthorizationDecision decide(
    Object? authentication,
    Object? target,
    String permission,
  ) =>
      AuthorizationDecision(
        evaluator.hasPermission(authentication, target, permission),
      );

  /// Returns the denial for a failed check, or `null` when granted.
  ///
  /// ### Parameters
  /// - [authentication]: the current authentication, or `null`.
  /// - [target]: the domain object or `ObjectIdentity`.
  /// - [permission]: the requested permission name.
  /// - [message]: optional message for the exception.
  ///
  /// ### Returns
  /// `null` when the evaluator grants access; otherwise an
  /// [AccessDeniedException].
  AccessDeniedException? denial(
    Object? authentication,
    Object? target,
    String permission, {
    String? message,
  }) {
    if (evaluator.hasPermission(authentication, target, permission)) {
      return null;
    }
    return AccessDeniedException(
      message ?? "Access denied: missing '$permission' permission.",
    );
  }

  /// Throws an [AccessDeniedException] when the check fails.
  ///
  /// ### Parameters
  /// - [authentication]: the current authentication, or `null`.
  /// - [target]: the domain object or `ObjectIdentity`.
  /// - [permission]: the requested permission name.
  /// - [message]: optional message for the exception.
  ///
  /// ### Throws
  /// [AccessDeniedException] when [denial] is non-null.
  void enforce(
    Object? authentication,
    Object? target,
    String permission, {
    String? message,
  }) {
    final exception = denial(
      authentication,
      target,
      permission,
      message: message,
    );
    if (exception != null) throw exception;
  }
}
