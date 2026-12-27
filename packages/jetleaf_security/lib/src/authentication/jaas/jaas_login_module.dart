import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import '../core/authentication_provider.dart';

/// {@template jaas_control_flag}
/// How one module's outcome affects the overall login, following the
/// `LoginModule` control flags of the Java Authentication and Authorization
/// Service.
///
/// The flags compose a stack: [required] and [requisite] modules gate success,
/// [sufficient] can grant it, and [optional] modules never do.
/// {@endtemplate}
enum JaasControlFlag {
  /// Must succeed. A failure fails the whole login but the remaining modules
  /// still run.
  required,

  /// Must succeed. A failure fails the whole login immediately and later
  /// modules do not run.
  requisite,

  /// Grants success when it succeeds, unless a later [required] or
  /// [requisite] module fails. A failure does not fail the login.
  sufficient,

  /// Contributes an identity on success but never affects the overall result.
  optional,
}

/// {@template jaas_login_module}
/// One entry of a JAAS-style module stack.
///
/// In Java a `LoginModule` participates in a two-phase `login`/`commit`/`abort`
/// protocol over a mutable `Subject`. Jetleaf's [AuthenticationProvider] is
/// already that abstraction in a simpler, functional form: it consumes a token
/// and returns a verified token or throws. This value object therefore pairs a
/// provider with a [JaasControlFlag] instead of re-creating the Java lifecycle.
///
/// ### Contract and invariants
/// - [provider] decides whether it supports the offered token.
/// - [controlFlag] decides how its outcome affects the stack.
///
/// ### See Also
/// - [JaasControlFlag] — the flag semantics.
/// - `JaasAuthenticationProvider` in `jaas_authentication_provider.dart` runs
///   the stack.
/// {@endtemplate}
final class JaasLoginModule with EqualsAndHashCode {
  /// The provider that performs the work.
  final AuthenticationProvider provider;

  /// How the outcome is interpreted.
  final JaasControlFlag controlFlag;

  /// {@macro jaas_login_module}
  ///
  /// ### Parameters
  /// - [provider] — the authentication provider.
  /// - [controlFlag] — the stack semantics for this entry.
  const JaasLoginModule(this.provider, this.controlFlag);

  @override
  List<Object?> equalizedProperties() => [runtimeType, provider, controlFlag];
}
