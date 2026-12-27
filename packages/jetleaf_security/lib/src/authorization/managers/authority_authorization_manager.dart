import '../../core/shared/typedefs.dart';
import '../../core/identity/authentication.dart';
import './authorization_decision.dart';
import './authorization_manager.dart';
import './role_hierarchy.dart';

/// {@template authority_authorization_manager}
/// Checks whether the authenticated principal holds a required authority or role.
///
/// The manager compares [authority] against the granted authorities carried by
/// the current [Authentication]. When several authorities are required, as with
/// [hasAnyRole] and [hasAnyAuthority], holding any one of them is enough. When a
/// [RoleHierarchy] is configured, the principal's authorities are first expanded
/// to everything reachable through the hierarchy, so holding a senior role
/// implies holding its subordinates.
///
/// ### Contract and invariants
/// - A `null` authentication, or one whose `isAuthenticated()` returns `false`, is denied.
/// - The comparison is an exact string match; each required authority is used
///   verbatim, including any `ROLE_` prefix.
/// - [hasRole] normalizes a bare role name by adding the `ROLE_` prefix, while
///   the main constructor does not. [hasAnyRole] normalizes every name the same
///   way.
/// - An empty any-of list matches nothing and therefore always denies.
/// - When [roleHierarchy] is `null`, only the authorities actually granted are
///   considered.
/// - The generic [context] is ignored; the decision depends only on the
///   authentication supplier and the configured authorities.
///
/// ### Example
/// ```dart
/// final byAuthority =
///     AuthorityAuthorizationManager<RequestAuthorizationContext>('users:write');
/// final byRole = AuthorityAuthorizationManager<RequestAuthorizationContext>.hasRole('ADMIN');
/// final byAnyRole =
///     AuthorityAuthorizationManager<RequestAuthorizationContext>.hasAnyRole(['ADMIN', 'STAFF']);
///
/// // Expand ROLE_ADMIN into its implied roles before comparing.
/// final hierarchy = RoleHierarchy('ROLE_ADMIN > ROLE_MODERATOR');
/// final withHierarchy = byRole.withHierarchy(hierarchy);
/// ```
/// {@endtemplate}
final class AuthorityAuthorizationManager<T> implements AuthorizationManager<T> {
  /// Required authority string, including any `ROLE_` prefix.
  ///
  /// For a manager created by [hasAnyRole] or [hasAnyAuthority] this is the
  /// first required value; the complete set is held internally. Use [hasRole]
  /// when a bare role name should be prefixed automatically.
  final String authority;

  /// Optional role hierarchy used to expand granted authorities.
  ///
  /// When set, a principal holding a role also holds every role reachable from
  /// it, as computed by [RoleHierarchy.obtainReachableGrantedAuthorities].
  final RoleHierarchy? roleHierarchy;

  /// {@template authority_authorization_manager._any_authorities}
  /// Complete required set for any-of managers, or `null` for a single match.
  ///
  /// Any one of the values grants access. The set is unmodifiable so a shared
  /// manager cannot be widened after construction.
  /// {@endtemplate}
  final Set<String>? _anyAuthorities;

  /// {@macro authority_authorization_manager}
  ///
  /// Creates a manager requiring exactly [authority].
  ///
  /// ### Parameters
  /// - [authority]: the authority string to match, prefix included.
  /// - [roleHierarchy]: optional expansion rules for implied authorities.
  const AuthorityAuthorizationManager(this.authority, {this.roleHierarchy})
      : _anyAuthorities = null;

  /// Creates an any-of manager from an already normalized set.
  const AuthorityAuthorizationManager._anyOf(
    this.authority,
    Set<String> anyAuthorities, {
    this.roleHierarchy,
  }) : _anyAuthorities = anyAuthorities;

  /// {@template authority_authorization_manager_has_role}
  /// Creates a manager that requires [role], prefixed with `ROLE_` when needed.
  ///
  /// A name that already starts with `ROLE_` is left untouched, so callers may
  /// pass either `ADMIN` or `ROLE_ADMIN` interchangeably.
  ///
  /// ### Parameters
  /// - [role]: the role name to require.
  /// - [roleHierarchy]: optional expansion rules for implied authorities.
  ///
  /// ### Returns
  /// An [AuthorityAuthorizationManager] whose [authority] is the normalized
  /// role name.
  /// {@endtemplate}
  /// {@macro authority_authorization_manager}
  factory AuthorityAuthorizationManager.hasRole(String role, {
    RoleHierarchy? roleHierarchy,
  }) {
    final normalized = role.startsWith('ROLE_') ? role : 'ROLE_$role';
    return AuthorityAuthorizationManager<T>(
      normalized,
      roleHierarchy: roleHierarchy,
    );
  }

  /// {@template authority_authorization_manager_has_any_role}
  /// Creates a manager that requires at least one of [roles].
  ///
  /// Every name is normalized with the `ROLE_` prefix when it is not already
  /// present, exactly like [hasRole]. An empty [roles] list grants nothing.
  ///
  /// ### Parameters
  /// - [roles]: the role names to accept; any one suffices.
  /// - [roleHierarchy]: optional expansion rules for implied authorities.
  ///
  /// ### Returns
  /// An [AuthorityAuthorizationManager] that matches any normalized role.
  /// {@endtemplate}
  /// {@macro authority_authorization_manager}
  factory AuthorityAuthorizationManager.hasAnyRole(List<String> roles, {
    RoleHierarchy? roleHierarchy,
  }) {
    final normalized = <String>{
      for (final role in roles) role.startsWith('ROLE_') ? role : 'ROLE_$role',
    };
    return AuthorityAuthorizationManager<T>._anyOf(
      normalized.isEmpty ? '' : normalized.first,
      Set<String>.unmodifiable(normalized),
      roleHierarchy: roleHierarchy,
    );
  }

  /// {@template authority_authorization_manager_has_any_authority}
  /// Creates a manager that requires at least one of [authorities].
  ///
  /// Names are matched verbatim, without adding a prefix. An empty
  /// [authorities] list grants nothing.
  ///
  /// ### Parameters
  /// - [authorities]: the authority strings to accept; any one suffices.
  /// - [roleHierarchy]: optional expansion rules for implied authorities.
  ///
  /// ### Returns
  /// An [AuthorityAuthorizationManager] that matches any listed authority.
  /// {@endtemplate}
  /// {@macro authority_authorization_manager}
  factory AuthorityAuthorizationManager.hasAnyAuthority(List<String> authorities, {
    RoleHierarchy? roleHierarchy,
  }) {
    final unique = Set<String>.unmodifiable(authorities);
    return AuthorityAuthorizationManager<T>._anyOf(
      unique.isEmpty ? '' : unique.first,
      unique,
      roleHierarchy: roleHierarchy,
    );
  }

  /// {@template authority_authorization_manager_with_hierarchy}
  /// Returns a copy of this manager that expands roles through [hierarchy].
  ///
  /// The original manager is left unchanged; the returned instance keeps the
  /// same required authorities and adds the supplied hierarchy.
  ///
  /// ### Parameters
  /// - [hierarchy]: the reachability rules applied before matching.
  ///
  /// ### Returns
  /// A new [AuthorityAuthorizationManager] using [hierarchy].
  /// {@endtemplate}
  AuthorityAuthorizationManager<T> withHierarchy(RoleHierarchy hierarchy) {
    final anyAuthorities = _anyAuthorities;
    return anyAuthorities == null
        ? AuthorityAuthorizationManager<T>(authority, roleHierarchy: hierarchy)
        : AuthorityAuthorizationManager<T>._anyOf(
            authority,
            anyAuthorities,
            roleHierarchy: hierarchy,
          );
  }

  /// {@template authority_authorization_manager_check}
  /// Decides whether the current authentication grants a required authority.
  ///
  /// The authentication is resolved lazily through [authentication]. When a
  /// hierarchy is configured, the principal's authorities are expanded before
  /// the exact-match comparison. A manager created by [hasAnyRole] or
  /// [hasAnyAuthority] grants as soon as one of its values matches. The
  /// [context] value is ignored.
  ///
  /// ### Parameters
  /// - [authentication]: supplier for the current [Authentication], or `null`
  ///   when no authentication is present.
  /// - [context]: the caller's context; ignored by this manager.
  ///
  /// ### Returns
  /// A granted [AuthorizationDecision] as soon as a matching authority is
  /// found, otherwise a denied decision.
  ///
  /// ### Example
  /// ```dart
  /// final decision = manager.check(() => currentAuthentication, context);
  /// print(decision.isGranted()); // true when ROLE_ADMIN is granted
  /// ```
  /// {@endtemplate}
  @override
  AuthorizationDecision check(AuthenticationSupplier authentication, T context) {
    final auth = authentication();
    if (auth == null || !auth.isAuthenticated()) {
      return AuthorizationDecision.DENIED;
    }

    final effective = roleHierarchy?.obtainReachableGrantedAuthorities(auth.obtainAuthorities()) ?? auth.obtainAuthorities();
    final anyAuthorities = _anyAuthorities;
    for (final granted in effective) {
      final matches = anyAuthorities == null
          ? granted.obtainAuthority() == authority
          : anyAuthorities.contains(granted.obtainAuthority());
      if (matches) {
        return AuthorizationDecision.GRANTED;
      }
    }
    return AuthorizationDecision.DENIED;
  }
}