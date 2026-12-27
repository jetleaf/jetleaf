import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

/// {@template authorization_decision}
/// An immutable record describing the outcome of an authorization check.
///
/// The outcome is tri-state: a decision grants access, denies it, or abstains
/// when the manager has no opinion. Abstention exists so combinators can tell
/// "not my concern" apart from an explicit denial: `AuthorizationManagers.anyOf`
/// keeps looking for a grant, while `AuthorizationManagers.allOf` keeps looking
/// for a denial. A boundary that must answer yes or no treats abstention as a
/// denial, so an undecided request never passes.
///
/// ### Contract and invariants
/// - [outcome] is fixed at construction and never changes.
/// - [isGranted] is `true` only for an explicit grant; abstention is not a grant.
/// - [isDenied] is `true` only for an explicit denial.
/// - [isAbstained] is `true` when the manager expressed no opinion.
/// - [GRANTED], [DENIED] and [ABSTAINED] are shared constants for the three
///   outcomes.
///
/// ### Example
/// ```dart
/// AuthorizationDecision decide(bool? allowed) => switch (allowed) {
///   true => AuthorizationDecision.GRANTED,
///   false => AuthorizationDecision.DENIED,
///   null => AuthorizationDecision.ABSTAINED,
/// };
///
/// print(decide(null).isGranted()); // false
/// ```
///
/// ### See also
/// - [AuthorizationManager]
/// {@endtemplate}
final class AuthorizationDecision with EqualsAndHashCode {
  /// The raw tri-state outcome: `true` grants, `false` denies and `null`
  /// abstains.
  ///
  /// Prefer [isGranted], [isDenied] or [isAbstained] when only one question is
  /// being asked; this field is exposed so combinators can forward the exact
  /// outcome without losing the distinction between denial and abstention.
  final bool? outcome;

  /// {@macro authorization_decision}
  ///
  /// Creates a decision from a tri-state outcome.
  ///
  /// ### Parameters
  /// - [isGranted]: `true` to grant access, `false` to deny it, or `null` to
  ///   abstain. Passing `null` is equivalent to [AuthorizationDecision.abstain].
  const AuthorizationDecision(bool? isGranted) : outcome = isGranted;

  /// Creates a decision that expresses no opinion.
  ///
  /// Abstention is neither a grant nor a denial. Combinators propagate it, and
  /// a boundary that requires an answer treats it as a denial.
  const AuthorizationDecision.abstain() : outcome = null;

  /// Whether the decision is an explicit grant.
  ///
  /// ### Returns
  /// `true` only when [outcome] is `true`.
  bool isGranted() => outcome == true;

  /// Whether the decision is an explicit denial.
  ///
  /// ### Returns
  /// `true` only when [outcome] is `false`.
  bool isDenied() => outcome == false;

  /// Whether the decision abstains.
  ///
  /// ### Returns
  /// `true` when [outcome] is `null`.
  bool isAbstained() => outcome == null;

  /// Grants access.
  static const AuthorizationDecision GRANTED = AuthorizationDecision(true);

  /// Denies access.
  static const AuthorizationDecision DENIED = AuthorizationDecision(false);

  /// Abstains from deciding.
  static const AuthorizationDecision ABSTAINED = AuthorizationDecision.abstain();

  @override
  List<Object?> equalizedProperties() => [runtimeType, outcome];
}
