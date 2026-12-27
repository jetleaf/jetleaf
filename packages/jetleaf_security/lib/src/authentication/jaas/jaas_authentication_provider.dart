import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;

import '../../core/identity/authentication.dart';
import '../../core/shared/exceptions.dart';
import '../core/authentication_provider.dart';
import './jaas_login_module.dart';

/// {@template jaas_authentication_provider}
/// [AuthenticationProvider] that runs a JAAS-style stack of providers.
///
/// JAAS is a Java API: a `LoginContext` drives ordered `LoginModule`s over a
/// mutable `Subject` with `login`, `commit` and `abort` phases. Dart has no
/// `Subject` and Jetleaf's [AuthenticationProvider] already models the useful
/// part - verify a token, return a trusted token or fail - so a literal JAAS
/// shim would add ceremony without behavior. This adapter keeps the part that
/// does carry over: the control-flag semantics of a module stack.
///
/// ### Contract and invariants
/// - [supports] is true when any module's provider supports the token.
/// - The stack runs in order. A [JaasControlFlag.requisite] failure stops it and
///   throws that failure.
/// - A [JaasControlFlag.required] failure is remembered, later modules still
///   run, and the login fails at the end.
/// - A [JaasControlFlag.sufficient] success supplies the result unless a
///   required or requisite module later fails.
/// - [JaasControlFlag.optional] successes supply a result only when none exists.
/// - When every module declines or fails, the first authentication failure is
///   rethrown, or [BadCredentialsException] when nothing failed explicitly.
/// - An empty module list throws [IllegalArgumentException].
///
/// ### Example
/// ```dart
/// final jaas = JaasAuthenticationProvider([
///   JaasLoginModule(certificateProvider, JaasControlFlag.sufficient),
///   JaasLoginModule(passwordProvider, JaasControlFlag.required),
/// ]);
/// final result = await jaas.authenticate(token);
/// ```
///
/// ### See Also
/// - [JaasLoginModule] and [JaasControlFlag] — the stack model.
/// {@endtemplate}
final class JaasAuthenticationProvider implements AuthenticationProvider {
  /// The ordered module stack.
  final List<JaasLoginModule> loginModules;

  /// {@macro jaas_authentication_provider}
  ///
  /// ### Parameters
  /// - [loginModules] — the ordered stack; copied unmodifiable.
  JaasAuthenticationProvider(Iterable<JaasLoginModule> loginModules)
    : loginModules = List.unmodifiable(loginModules);

  @override
  bool supports(Authentication authentication) =>
      loginModules.any((module) => module.provider.supports(authentication));

  @override
  Future<Authentication?> authenticate(Authentication authentication) async {
    if (loginModules.isEmpty) {
      throw IllegalArgumentException(
        'At least one JAAS login module is required',
      );
    }

    Authentication? result;
    AuthenticationException? firstFailure;
    var requiredFailed = false;

    for (final module in loginModules) {
      Authentication? outcome;
      try {
        outcome = await module.provider.authenticate(authentication);
      } on AuthenticationException catch (error) {
        firstFailure ??= error;
        outcome = null;
      }

      final succeeded = outcome != null;
      switch (module.controlFlag) {
        case JaasControlFlag.required:
          if (succeeded) {
            result ??= outcome;
          } else {
            requiredFailed = true;
          }
          break;
        case JaasControlFlag.requisite:
          if (!succeeded) {
            throw firstFailure ??
                BadCredentialsException('A requisite login module failed');
          }
          result ??= outcome;
          break;
        case JaasControlFlag.sufficient:
          if (succeeded) {
            result ??= outcome;
          }
          break;
        case JaasControlFlag.optional:
          if (succeeded) {
            result ??= outcome;
          }
          break;
      }
    }

    if (requiredFailed) {
      throw firstFailure ??
          BadCredentialsException('A required login module failed');
    }
    final authenticated = result;
    if (authenticated == null) {
      throw firstFailure ??
          BadCredentialsException('No login module accepted the credentials');
    }
    return authenticated;
  }
}
