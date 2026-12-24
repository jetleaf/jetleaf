import 'package:jetleaf_core/lang.dart';
import 'package:meta/meta_meta.dart';

/// {@template pre_authorize}
/// Declares a security expression that must evaluate to `true` before the
/// annotated method is invoked.
///
/// The expression is evaluated against the current authentication and can
/// reference method arguments. A failed evaluation prevents invocation and
/// raises an access-denied error.
///
/// - Targets methods and classes; on a class it applies to every method.
/// - Equality and [toString] are based on [value].
///
/// ### Example
/// ```dart
/// @PreAuthorize("hasRole('ADMIN') or #userId == authentication.name")
/// void updateAccount(String userId) { ... }
/// ```
///
/// ### See also
/// - [PostAuthorize] — checks an expression after invocation.
/// {@endtemplate}
@Target({TargetKind.method, TargetKind.classType})
final class PreAuthorize extends ReflectableAnnotation with EqualsAndHashCode {
  /// The security expression to evaluate before method execution.
  final String value;

  /// {@macro pre_authorize}
  const PreAuthorize(this.value);

  @override
  Type get annotationType => PreAuthorize;

  @override
  List<Object?> equalizedProperties() => [runtimeType, value];

  @override
  String toString() => 'PreAuthorize($value)';
}

/// {@template post_authorize}
/// Declares a security expression that must evaluate to `true` after the
/// annotated method returns.
///
/// The expression may reference `returnObject`, allowing authorization to be
/// based on the value produced by the invocation. A failed evaluation raises an
/// access-denied error after the method body has already run.
///
/// - Targets methods and classes.
/// - Equality and [toString] are based on [value].
///
/// ### Example
/// ```dart
/// @PostAuthorize("returnObject.owner == authentication.name")
/// Document loadDocument(String id) => repository.find(id);
/// ```
///
/// ### See also
/// - [PreAuthorize] — checks an expression before invocation.
/// {@endtemplate}
@Target({TargetKind.method, TargetKind.classType})
final class PostAuthorize extends ReflectableAnnotation with EqualsAndHashCode {
  /// The security expression to evaluate after method execution.
  final String value;

  /// {@macro post_authorize}
  const PostAuthorize(this.value);

  @override
  Type get annotationType => PostAuthorize;

  @override
  List<Object?> equalizedProperties() => [runtimeType, value];

  @override
  String toString() => 'PostAuthorize($value)';
}

/// {@template pre_filter}
/// Declares a security expression that decides which elements of a collection
/// argument may reach the annotated method.
///
/// The expression is evaluated once per element with `filterObject` bound to
/// that element, in addition to the method arguments and the current
/// authentication. Elements for which the expression is `false` are not
/// authorized.
///
/// - Targets methods and classes.
/// - [filterTarget] names the parameter to filter; when omitted, every
///   collection argument is filtered.
/// - In the interceptor pipeline the invocation arguments are immutable, so a
///   rejected element denies the whole call instead of being silently dropped.
///   Callers that own the argument map can drop the rejected elements before
///   invoking.
/// - Equality and [toString] are based on [value] and [filterTarget].
///
/// ### Example
/// ```dart
/// @PreFilter("filterObject.owner == authentication.name")
/// void deleteAll(List<Document> documents) { ... }
/// ```
///
/// ### See also
/// - [PostFilter] — filters the returned collection instead.
/// {@endtemplate}
@Target({TargetKind.method, TargetKind.classType})
final class PreFilter extends ReflectableAnnotation with EqualsAndHashCode {
  /// Per-element security expression; `filterObject` is the current element.
  final String value;

  /// Name of the parameter to filter, or `null` for every collection argument.
  final String? filterTarget;

  /// {@macro pre_filter}
  const PreFilter(this.value, {this.filterTarget});

  @override
  Type get annotationType => PreFilter;

  @override
  List<Object?> equalizedProperties() => [runtimeType, value, filterTarget];

  @override
  String toString() => 'PreFilter($value${filterTarget == null ? '' : ', target: $filterTarget'})';
}

/// {@template post_filter}
/// Declares a security expression that decides which elements of the returned
/// collection remain visible to the caller.
///
/// The expression is evaluated once per element with `filterObject` bound to
/// that element and `returnObject` bound to the whole result.
///
/// - Targets methods and classes.
/// - Mutable `List`, `Set` and `Map` results are filtered in place; other
///   collections are replaced through [MethodInvocation.hijack] when the
///   filtered value is assignable to the declared return type.
/// - Equality and [toString] are based on [value].
///
/// ### Example
/// ```dart
/// @PostFilter("filterObject.owner == authentication.name")
/// List<Document> findAll() => repository.findAll();
/// ```
///
/// ### See also
/// - [PreFilter] — filters the arguments before invocation.
/// {@endtemplate}
@Target({TargetKind.method, TargetKind.classType})
final class PostFilter extends ReflectableAnnotation with EqualsAndHashCode {
  /// Per-element security expression; `filterObject` is the current element.
  final String value;

  /// {@macro post_filter}
  const PostFilter(this.value);

  @override
  Type get annotationType => PostFilter;

  @override
  List<Object?> equalizedProperties() => [runtimeType, value];

  @override
  String toString() => 'PostFilter($value)';
}

/// {@template secured}
/// Declares the authorities required to invoke the annotated method or class.
///
/// At least one entry in [value] must be present on the current authentication.
/// Values are compared verbatim, so callers control whether names use a role
/// prefix or another convention.
///
/// - Targets methods and classes.
/// - An empty list grants access to nobody.
/// - Equality and [toString] are based on [value].
///
/// ### Example
/// ```dart
/// @Secured(['ROLE_ADMIN', 'users:write'])
/// void saveUser(User user) { ... }
/// ```
///
/// ### See also
/// - [RolesAllowed] — the role-oriented alternative.
/// {@endtemplate}
@Target({TargetKind.method, TargetKind.classType})
final class Secured extends ReflectableAnnotation with EqualsAndHashCode {
  /// Required authorities; any match grants access.
  final List<String> value;

  /// {@macro secured}
  const Secured(this.value);

  @override
  Type get annotationType => Secured;

  @override
  List<Object?> equalizedProperties() => [runtimeType, value];

  @override
  String toString() => 'Secured($value)';
}

/// {@template roles_allowed}
/// Declares the roles permitted to invoke the annotated method or class.
///
/// Role names are normalized with a `ROLE_` prefix before comparison when the
/// prefix is not already present, so callers may write either `ADMIN` or
/// `ROLE_ADMIN`.
///
/// - Targets methods and classes.
/// - At least one listed role must be granted.
/// - Equality and [toString] are based on [value].
///
/// ### Example
/// ```dart
/// @RolesAllowed(['ADMIN', 'AUDITOR'])
/// Report buildReport() => ...;
/// ```
///
/// ### See also
/// - [Secured] — the authority-oriented alternative.
/// {@endtemplate}
@Target({TargetKind.method, TargetKind.classType})
final class RolesAllowed extends ReflectableAnnotation with EqualsAndHashCode {
  /// Allowed role names, normalized with `ROLE_` when the prefix is absent.
  final List<String> value;

  /// {@macro roles_allowed}
  const RolesAllowed(this.value);

  @override
  Type get annotationType => RolesAllowed;

  @override
  List<Object?> equalizedProperties() => [runtimeType, value];

  @override
  String toString() => 'RolesAllowed($value)';
}

/// {@template security_parameter}
/// Renames a method parameter for the security expression language.
///
/// Parameter names are already bound as `#name`; this annotation exists for
/// callers that want a different, expression-friendly name, for example to
/// avoid a collision with a root variable.
///
/// - Targets parameters only.
/// - When [value] is `null` the source parameter name is used unchanged.
/// - Equality and [toString] are based on [value].
///
/// ### Example
/// ```dart
/// void transfer(
///   @SecurityParameter('source') Account from,
///   @SecurityParameter('destination') Account to,
/// ) { ... }
/// // expression: #source.id != #destination.id
/// ```
///
/// ### See also
/// - [AuthenticationPrincipal] — binds the authenticated principal.
/// - [CurrentSecurityContext] — binds the current security context.
/// {@endtemplate}
@Target({TargetKind.parameter})
final class SecurityParameter extends ReflectableAnnotation
    with EqualsAndHashCode {
  /// Expression name for the parameter, or `null` to keep the source name.
  final String? value;

  /// {@macro security_parameter}
  const SecurityParameter([this.value]);

  @override
  Type get annotationType => SecurityParameter;

  @override
  List<Object?> equalizedProperties() => [runtimeType, value];

  @override
  String toString() => 'SecurityParameter($value)';
}

/// {@template authentication_principal}
/// Binds the authenticated principal to a method parameter for expressions
/// and for the intercepted invocation.
///
/// When the parameter type is [Authentication] or one of its subtypes the
/// current authentication token is bound instead of its principal.
///
/// - Targets parameters only.
/// - [expression] is an optional property path resolved against the principal,
///   such as `organization.id`; an unresolvable segment is an error rather than
///   a silent `null`.
/// - Equality and [toString] are based on [expression].
///
/// ### Example
/// ```dart
/// void audit(
///   @AuthenticationPrincipal User user,
///   @SecurityParameter('docId') String id,
/// ) { ... }
/// ```
///
/// ### See also
/// - [CurrentSecurityContext] — binds the whole context.
/// - [SecurityParameter] — renames a parameter.
/// {@endtemplate}
@Target({TargetKind.parameter})
final class AuthenticationPrincipal extends ReflectableAnnotation with EqualsAndHashCode {
  /// Optional property path resolved against the principal.
  final String? expression;

  /// {@macro authentication_principal}
  const AuthenticationPrincipal({this.expression});

  @override
  Type get annotationType => AuthenticationPrincipal;

  @override
  List<Object?> equalizedProperties() => [runtimeType, expression];

  @override
  String toString() => 'AuthenticationPrincipal($expression)';
}

/// {@template current_security_context}
/// Binds the [SecurityContext] of the current zone to a method parameter.
///
/// - Targets parameters only.
/// - [expression] is an optional property path resolved against the context,
///   such as `authentication` or `authentication.principal`; an unresolvable
///   segment is an error rather than a silent `null`.
/// - Equality and [toString] are based on [expression].
///
/// ### Example
/// ```dart
/// void audit(@CurrentSecurityContext(expression: 'authentication') Authentication auth) { ... }
/// ```
///
/// ### See also
/// - [AuthenticationPrincipal] — binds only the principal.
/// {@endtemplate}
@Target({TargetKind.parameter})
final class CurrentSecurityContext extends ReflectableAnnotation with EqualsAndHashCode {
  /// Optional property path resolved against the current context.
  final String? expression;

  /// {@macro current_security_context}
  const CurrentSecurityContext({this.expression});

  @override
  Type get annotationType => CurrentSecurityContext;

  @override
  List<Object?> equalizedProperties() => [runtimeType, expression];

  @override
  String toString() => 'CurrentSecurityContext($expression)';
}

/// {@template authorize_return_object}
/// Declares a security expression that must hold for the object returned by
/// the annotated method.
///
/// The expression is evaluated after a successful invocation with
/// `returnObject` bound to the result. It is a check, not a proxy: the returned
/// object is not wrapped, so later calls on it are not intercepted. Generating
/// an authorized wrapper requires proxy generation for the returned type.
///
/// - Targets methods and classes.
/// - Equality and [toString] are based on [value].
///
/// ### Example
/// ```dart
/// @AuthorizeReturnObject('returnObject.owner == authentication.name')
/// Document loadDocument(String id) => repository.find(id);
/// ```
///
/// ### See also
/// - [PostAuthorize] — the general post-invocation expression check.
/// {@endtemplate}
@Target({TargetKind.method, TargetKind.classType})
final class AuthorizeReturnObject extends ReflectableAnnotation with EqualsAndHashCode {
  /// Expression evaluated against the returned object.
  final String value;

  /// {@macro authorize_return_object}
  const AuthorizeReturnObject(this.value);

  @override
  Type get annotationType => AuthorizeReturnObject;

  @override
  List<Object?> equalizedProperties() => [runtimeType, value];

  @override
  String toString() => 'AuthorizeReturnObject($value)';
}
