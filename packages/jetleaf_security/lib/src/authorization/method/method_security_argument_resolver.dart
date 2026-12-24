import 'package:jetleaf_core/intercept.dart';
import 'package:jetleaf_core/lang.dart';

import '../../annotation/security_annotations.dart';
import '../../core/identity/authentication.dart';
import '../../core/identity/security_context.dart';
import '../../core/identity/security_context_holder.dart';
import '../expression/property_resolver.dart';

/// {@template method_security_argument_resolver}
/// Turns a reflective [MethodInvocation] into the named values exposed to
/// method-security expressions.
///
/// It is the extension seam for argument binding: applications replace the
/// default with their own resolver when they bind extra values, read a custom
/// parameter annotation, or map arguments differently.
///
/// ### Contract
/// - Return a non-null map; use an empty map when the invocation has no
///   arguments.
/// - Keys are expression names, not necessarily source parameter names.
/// - Implementations must be side-effect free and safe for concurrent use.
/// {@endtemplate}
abstract interface class MethodSecurityArgumentResolver {
  /// Resolves the expression arguments for [invocation].
  Map<String, Object?> resolveArguments(MethodInvocation invocation);
}

/// {@template default_method_security_argument_resolver}
/// The default [MethodSecurityArgumentResolver].
///
/// It pairs [Method.getParameters] with the invocation's
/// [MethodInvocation], binds positional values by position and named values
/// by name, and honours the parameter annotations [SecurityParameter],
/// [AuthenticationPrincipal] and [CurrentSecurityContext].
///
/// ### Behavior
/// - Unsupplied optional positional parameters are bound to their default value,
///   or `null` when they have none.
/// - Named arguments that do not correspond to a declared parameter are
///   ignored instead of being merged blindly.
/// - `@SecurityParameter` renames the expression variable.
/// - `@AuthenticationPrincipal` binds the principal (or the authentication
///   itself when the parameter type is an [Authentication]).
/// - `@CurrentSecurityContext` binds the zone-bound `SecurityContext`.
/// - An annotation `expression` is a dotted property path; an unresolvable
///   segment throws [IllegalArgumentException] instead of yielding `null`.
/// {@endtemplate}
final class DefaultMethodSecurityArgumentResolver
    implements MethodSecurityArgumentResolver {
  /// {@macro default_method_security_argument_resolver}
  const DefaultMethodSecurityArgumentResolver();

  @override
  Map<String, Object?> resolveArguments(MethodInvocation invocation) {
    final bound = <String, Object?>{};
    final arguments = invocation.getArgument();
    if (arguments == null) return bound;

    final positional = arguments.getPositionalArguments();
    final named = arguments.getNamedArguments();
    final parameters = invocation.getMethod().getParameters().toList();

    var positionalIndex = 0;
    for (final parameter in parameters) {
      final name = parameter.getName();
      final isNamed = parameter.isNamed();

      final Object? supplied;
      final bool hasSupplied;
      if (isNamed) {
        hasSupplied = named.containsKey(name);
        supplied = named[name];
      } else {
        hasSupplied = positionalIndex < positional.length;
        supplied = hasSupplied ? positional[positionalIndex] : null;
        positionalIndex++;
      }

      final rename = parameter.getDirectAnnotation<SecurityParameter>();
      final expressionName = rename?.value ?? name;

      final principal = parameter.getDirectAnnotation<AuthenticationPrincipal>();
      final securityContext = parameter.getDirectAnnotation<CurrentSecurityContext>();

      if (principal != null) {
        final authentication = SecurityContextHolder.obtainContext().authentication;
        final parameterClass = parameter.getReturnClass();
        final declaredType = parameter.getLinkDeclaration().getPointerType();
        final preferAuthentication = declaredType == Authentication ||
            (authentication != null &&
                parameterClass.isInstance(authentication) &&
                !parameterClass.isInstance(authentication.obtainPrincipal()));
        Object? value = preferAuthentication
            ? authentication
            : authentication?.obtainPrincipal();
        if (principal.expression case final path?) {
          value = _resolvePath(value, path, 'AuthenticationPrincipal');
        }
        bound[expressionName] = value;
      } else if (securityContext != null) {
        Object? value = SecurityContextHolder.obtainContext();
        if (securityContext.expression case final path?) {
          value = _resolvePath(value, path, 'CurrentSecurityContext');
        }
        bound[expressionName] = value;
      } else if (hasSupplied) {
        bound[expressionName] = supplied;
      } else if (!isNamed && parameter.isOptional()) {
        bound[expressionName] =
            parameter.hasDefaultValue() ? parameter.getDefaultValue() : null;
      }
    }

    return bound;
  }

  /// Walks a dotted [path] from [root], translating an unknown segment into an
  /// [IllegalArgumentException] naming the annotation.
  Object? _resolvePath(Object? root, String path, String annotation) {
    var current = root;
    final segments = path.split('.');
    for (var i = 0; i < segments.length; i++) {
      final segment = segments[i];
      if (current == null) {
        throw IllegalArgumentException(
          '@$annotation could not resolve "$segment" in "$path" because the value is null',
        );
      }
      current = _resolveSegment(current, segment, path, annotation);
    }
    return current;
  }

  /// Resolves one [segment] on [current], covering the security types whose
  /// state is exposed through getters.
  Object? _resolveSegment(
    Object current,
    String segment,
    String path,
    String annotation,
  ) {
    if (current is SecurityContext && segment == 'authentication') {
      return current.authentication;
    }
    if (current is Authentication) {
      switch (segment) {
        case 'name':
          return current.obtainName();
        case 'principal':
          return current.obtainPrincipal();
        case 'credentials':
          return current.obtainCredentials();
        case 'details':
          return current.obtainDetails();
        case 'authorities':
          return current.obtainAuthorities();
        case 'isAuthenticated':
        case 'authenticated':
          return current.isAuthenticated();
      }
    }

    final resolved = SecurityExpressionPropertyResolvers.resolve(current, segment);
    if (identical(resolved, SecurityExpressionPropertyResolvers.NOT_RESOLVED)) {
      throw IllegalArgumentException(
        '@$annotation could not resolve "$segment" in "$path"',
      );
    }
    return resolved;
  }
}
