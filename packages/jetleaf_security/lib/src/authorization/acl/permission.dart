import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

/// {@template acl_permission}
/// A permission that can be granted or denied on a domain object.
///
/// Permissions are named capabilities such as `read`, `write` or `approve`.
/// The ACL layer never interprets the name; it only asks one permission whether
/// it [includes] another. That indirection is what makes cumulative
/// permissions work: an entry stored as `read-write` can satisfy a check for
/// `read` without duplicating entries.
///
/// ### Contract and invariants
/// - Implementations must be immutable and value-comparable.
/// - [includes] must be reflexive: a permission includes itself.
/// - [includes] must be transitive: if `a` includes `b` and `b` includes `c`,
///   then `a` includes `c`.
///
/// ### Example
/// ```dart
/// const read = BasicPermission('read');
/// print(read.includes(const BasicPermission('read'))); // true
/// print(read.includes(const BasicPermission('write'))); // false
/// ```
///
/// ### See Also
/// - [BasicPermission]
/// - [CumulativePermission]
/// {@endtemplate}
abstract interface class Permission {
  /// The permission name used in checks, audit records and diagnostics.
  String obtainName();

  /// Whether holding this permission also satisfies [other].
  ///
  /// ### Parameters
  /// - [other]: the permission being requested.
  ///
  /// ### Returns
  /// `true` when this permission grants [other].
  bool includes(Permission other);
}

/// {@template basic_permission}
/// [Permission] that grants exactly one named capability.
///
/// It includes another permission only when the names are equal, so it is the
/// atom from which cumulative permissions are built.
///
/// ### Example
/// ```dart
/// const approve = BasicPermission('approve');
/// ```
///
/// ### See Also
/// - [CumulativePermission]
/// {@endtemplate}
final class BasicPermission with EqualsAndHashCode implements Permission {
  final String name;
  @override
  String obtainName() => name;

  /// {@macro basic_permission}
  ///
  /// ### Parameters
  /// - [name]: the capability name; an empty name is allowed but matches only
  ///   another empty name.
  const BasicPermission(this.name);

  @override
  bool includes(Permission other) => other.obtainName() == name;

  @override
  List<Object?> equalizedProperties() => [runtimeType, name];
}

/// {@template cumulative_permission}
/// [Permission] that bundles several permissions under one name.
///
/// A cumulative permission is stored as a single ACL entry but satisfies a
/// check for any permission it contains, directly or through another
/// cumulative member. For example `READ_WRITE` built from `read` and `write`
/// satisfies both `read` and `write` checks.
///
/// ### Contract and invariants
/// - [permissions] is an unmodifiable snapshot taken at construction.
/// - [includes] is reflexive on [name] and recursive through [permissions].
///
/// ### Example
/// ```dart
/// final readWrite = CumulativePermission('READ_WRITE', [
///   const BasicPermission('read'),
///   const BasicPermission('write'),
/// ]);
/// print(readWrite.includes(const BasicPermission('write'))); // true
/// ```
///
/// ### See Also
/// - [BasicPermission]
/// {@endtemplate}
final class CumulativePermission with EqualsAndHashCode implements Permission {
  final String name;
  @override
  String obtainName() => name;

  /// The permissions this bundle grants, in declaration order.
  final List<Permission> permissions;

  /// {@macro cumulative_permission}
  ///
  /// ### Parameters
  /// - [name]: the bundle name used in checks and diagnostics.
  /// - [permissions]: the granted permissions; copied into an unmodifiable
  ///   list.
  CumulativePermission(this.name, Iterable<Permission> permissions)
      : permissions = List.unmodifiable(permissions);

  @override
  bool includes(Permission other) {
    if (other.obtainName() == name) return true;
    return permissions.any((permission) => permission.includes(other));
  }

  @override
  List<Object?> equalizedProperties() => [runtimeType, name, permissions];
}
