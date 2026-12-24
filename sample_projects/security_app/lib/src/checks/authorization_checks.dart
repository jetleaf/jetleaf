import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_core/utils.dart' show ParserException;
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';

import 'check.dart';

/// Manager that always abstains, used to observe combinator behavior.
final class _AbstainingManager implements AuthorizationManager<Object?> {
  const _AbstainingManager();

  @override
  AuthorizationDecision check(AuthenticationSupplier authentication, Object? context) =>
      AuthorizationDecision.ABSTAINED;
}

/// Grants only when the target is the document and the permission is `read`.
final class _ReadDocumentPermissionEvaluator implements PermissionEvaluator {
  const _ReadDocumentPermissionEvaluator();

  @override
  bool hasPermission(Object? authentication, Object? target, String permission) {
    if (authentication == null) return false;
    return target == 'document-1' && permission == 'read';
  }
}

/// Grants when the target is the expected in-memory collection.
final class _CollectionPermissionEvaluator implements PermissionEvaluator {
  const _CollectionPermissionEvaluator();

  @override
  bool hasPermission(Object? authentication, Object? target, String permission) {
    if (authentication == null || target is! List) return false;
    return switch (permission) {
      'two' => target.length == 2,
      'doubled' => target.length == 4 && target.first == 2,
      _ => false,
    };
  }
}

/// Checks the decision managers, the expression engine and the role hierarchy.
class AuthorizationChecks implements CheckGroup {
  @override
  String obtainName() => 'Authorization managers and expressions';

  @override
  Future<void> run(CheckRunner runner) async {
    await _authorityManagers(runner);
    await _authenticatedManagers(runner);
    await _composition(runner);
    await _roleHierarchy(runner);
    await _expressions(runner);
  }

  Authentication _auth(List<String> authorities) => UsernamePasswordAuthenticationToken.authenticated(
        principal: 'alice',
        authorities: {for (final authority in authorities) SimpleGrantedAuthority(authority)},
      );

  Future<void> _authorityManagers(CheckRunner runner) async {
    await runner.check('AuthorityAuthorizationManager.hasRole matches a prefixed role', () {
      final manager = AuthorityAuthorizationManager<Object?>.hasRole('ADMIN');
      runner.ensure(manager.check(() => _auth(['ROLE_ADMIN']), null).isGranted(), 'ROLE_ADMIN grants');
      runner.ensure(manager.check(() => _auth(['ROLE_USER']), null).isDenied(), 'other role denies');
      runner.ensure(manager.check(() => null, null).isDenied(), 'no authentication denies');
    });

    await runner.check('AuthorityAuthorizationManager.hasAnyRole accepts any listed role', () {
      final manager = AuthorityAuthorizationManager<Object?>.hasAnyRole(['ADMIN', 'MOD']);
      runner.ensure(manager.check(() => _auth(['ROLE_MOD']), null).isGranted(), 'second role grants');
      runner.ensure(manager.check(() => _auth(['ROLE_USER']), null).isDenied(), 'unlisted role denies');
      runner.ensure(
        AuthorityAuthorizationManager<Object?>.hasAnyRole([]).check(() => _auth(['ROLE_ADMIN']), null).isDenied(),
        'an empty list grants nothing',
      );
    });

    await runner.check('AuthorityAuthorizationManager.hasAuthority matches verbatim', () {
      final manager = AuthorityAuthorizationManager<Object?>('users:write');
      runner.ensure(manager.check(() => _auth(['users:write']), null).isGranted(), 'exact authority grants');
      runner.ensure(manager.check(() => _auth(['users:read']), null).isDenied(), 'different authority denies');
      runner.ensure(
        AuthorityAuthorizationManager<Object?>.hasAnyAuthority(['a', 'b']).check(() => _auth(['b']), null).isGranted(),
        'hasAnyAuthority grants any match',
      );
    });

    await runner.check('AuthorityAuthorizationManager.withHierarchy expands implications', () {
      final hierarchy = RoleHierarchy('ROLE_ADMIN > ROLE_USER');
      final manager = AuthorityAuthorizationManager<Object?>.hasRole('USER').withHierarchy(hierarchy);
      runner.ensure(manager.check(() => _auth(['ROLE_ADMIN']), null).isGranted(), 'implied role grants');
    });
  }

  Future<void> _authenticatedManagers(CheckRunner runner) async {
    await runner.check('AuthenticatedAuthorizationManager variants classify principals', () {
      final remembered = RememberMeAuthenticationToken.authenticated(key: 'k', principal: 'alice');
      final anonymous = AnonymousAuthenticationToken();
      final full = _auth(['ROLE_USER']);

      final authenticated = AuthenticatedAuthorizationManager<Object?>.authenticated();
      runner.ensure(authenticated.check(() => full, null).isGranted(), 'full principal passes authenticated()');
      runner.ensure(authenticated.check(() => remembered, null).isGranted(), 'remember-me passes authenticated()');
      runner.ensure(authenticated.check(() => anonymous, null).isDenied(), 'anonymous always denies');

      final fully = AuthenticatedAuthorizationManager<Object?>.fullyAuthenticated();
      runner.ensure(fully.check(() => full, null).isGranted(), 'full principal passes fullyAuthenticated()');
      runner.ensure(fully.check(() => remembered, null).isDenied(), 'remember-me fails fullyAuthenticated()');

      final rememberOnly = AuthenticatedAuthorizationManager<Object?>.rememberMe();
      runner.ensure(rememberOnly.check(() => remembered, null).isGranted(), 'remember-me passes rememberMe()');
      runner.ensure(rememberOnly.check(() => full, null).isDenied(), 'full principal fails rememberMe()');
    });
  }

  Future<void> _composition(CheckRunner runner) async {
    await runner.check('AuthorizationManagers composes anyOf and allOf', () {
      final grant = AuthorityAuthorizationManager<Object?>.hasRole('ADMIN');
      final deny = AuthorityAuthorizationManager<Object?>.hasRole('USER');
      Authentication auth() => _auth(['ROLE_ADMIN']);

      runner.ensure(AuthorizationManagers.anyOf<Object?>([deny, grant]).check(auth, null).isGranted(), 'anyOf grants');
      runner.ensure(AuthorizationManagers.allOf<Object?>([deny, grant]).check(auth, null).isDenied(), 'allOf denies');
      runner.ensure(AuthorizationManagers.allOf<Object?>([grant]).check(auth, null).isGranted(), 'allOf grants when all pass');
    });

    await runner.check('permitAll and denyAll are the terminal rules', () {
      const permit = PermitAllAuthorizationManager<Object?>();
      const deny = DenyAllAuthorizationManager<Object?>();
      runner.ensure(permit.check(() => null, null).isGranted(), 'permitAll grants without authentication');
      runner.ensure(deny.check(() => _auth(['ROLE_ADMIN']), null).isDenied(), 'denyAll always denies');
      runner.ensure(AuthorizationManagers.anyOf<Object?>([]).check(() => null, null).isDenied(), 'empty anyOf denies');
      runner.ensure(AuthorizationManagers.allOf<Object?>([]).check(() => null, null).isGranted(), 'empty allOf grants');
    });

    await runner.check('Abstention is propagated by combinators', () {
      const abstain = _AbstainingManager();
      runner.ensure(AuthorizationManagers.anyOf<Object?>([abstain]).check(() => null, null).isAbstained(), 'anyOf abstains');
      runner.ensure(
        AuthorizationManagers.allOf<Object?>([abstain, PermitAllAuthorizationManager<Object?>()])
            .check(() => null, null)
            .isAbstained(),
        'allOf abstains',
      );
      runner.ensure(
        AuthorizationManagers.anyOf<Object?>([abstain, PermitAllAuthorizationManager<Object?>()])
            .check(() => null, null)
            .isGranted(),
        'anyOf grants when a later delegate grants',
      );
    });
  }

  Future<void> _roleHierarchy(CheckRunner runner) async {
    await runner.check('RoleHierarchy expands roles transitively', () {
      final hierarchy = RoleHierarchy('ROLE_ADMIN > ROLE_MODERATOR > ROLE_USER');
      final reachable = hierarchy
          .obtainReachableGrantedAuthorities({const SimpleGrantedAuthority('ROLE_ADMIN')})
          .map((authority) => authority.obtainAuthority())
          .toSet();
      runner.ensure(reachable.containsAll({'ROLE_ADMIN', 'ROLE_MODERATOR', 'ROLE_USER'}), 'all implied roles are reachable');
    });

    await runner.check('RoleHierarchy parses siblings and rejects malformed rules', () {
      final hierarchy = RoleHierarchy('ROLE_ADMIN > ROLE_A ROLE_B');
      final reachable = hierarchy
          .obtainReachableGrantedAuthorities({const SimpleGrantedAuthority('ROLE_ADMIN')})
          .map((authority) => authority.obtainAuthority())
          .toSet();
      runner.ensure(reachable.containsAll({'ROLE_A', 'ROLE_B'}), 'both siblings are implied');
    });

    await runner.expectThrows<IllegalArgumentException>(
      'RoleHierarchy rejects a rule without a child',
      () => RoleHierarchy('ROLE_ADMIN'),
    );
  }

  Future<void> _expressions(CheckRunner runner) async {
    final full = _auth(['ROLE_ADMIN', 'ROLE_USER', 'users:write']);
    final anonymous = AnonymousAuthenticationToken();
    final remembered = RememberMeAuthenticationToken.authenticated(key: 'k', principal: 'alice');
    const parser = SecurityExpressionParser();

    SecurityExpressionContext context({
      Authentication? authentication,
      Map<String, Object?> arguments = const {},
      Object? returnObject,
      Map<String, Object?> pods = const {},
      PermissionEvaluator evaluator = const DenyAllPermissionEvaluator(),
      RoleHierarchy? hierarchy,
    }) =>
        SecurityExpressionContext(
          authentication: authentication ?? full,
          arguments: arguments,
          returnObject: returnObject,
          pods: pods,
          permissionEvaluator: evaluator,
          roleHierarchy: hierarchy,
        );

    await runner.check('expression: role and authority terminals', () {
      runner.ensure(parser.evaluate("hasRole('ADMIN')", context()), 'hasRole true');
      runner.ensure(!parser.evaluate("hasRole('ADMIN')", context(authentication: anonymous)), 'hasRole false without it');
      runner.ensure(parser.evaluate("hasAnyRole(['ADMIN', 'MOD'])", context()), 'hasAnyRole true');
      runner.ensure(parser.evaluate("hasAuthority('users:write')", context()), 'hasAuthority true');
      runner.ensure(parser.evaluate("hasAnyAuthority(['users:read', 'users:write'])", context()), 'hasAnyAuthority true');
      runner.ensure(!parser.evaluate("hasAuthority('users:read')", context()), 'missing authority false');
    });

    await runner.check('expression: authentication-state terminals', () {
      runner.ensure(parser.evaluate('isAuthenticated()', context()), 'full is authenticated');
      runner.ensure(parser.evaluate('isAnonymous()', context(authentication: anonymous)), 'anonymous is anonymous');
      runner.ensure(parser.evaluate('isFullyAuthenticated()', context()), 'full is fully authenticated');
      runner.ensure(!parser.evaluate('isRememberMe()', context()), 'full is not remember-me');
      runner.ensure(parser.evaluate('isRememberMe()', context(authentication: remembered)), 'remember-me is remember-me');
      runner.ensure(!parser.evaluate('isFullyAuthenticated()', context(authentication: remembered)), 'remember-me is not full');
    });

    await runner.check('expression: arguments, properties and pods', () {
      final document = {'owner': 'alice', 'title': 'Plan'};
      runner.ensure(
        parser.evaluate("#document.owner == 'alice'", context(arguments: {'document': document})),
        '#arg.property resolves',
      );
      runner.ensure(
        parser.evaluate('#owner == authentication.name', context(arguments: {'owner': 'alice'})),
        '#arg compares with the authentication name',
      );
      runner.ensure(
        parser.evaluate('@policy.canRead == true', context(pods: {'policy': {'canRead': true}})),
        '@pod resolves',
      );
    });

    await runner.check('expression: type references', () {
      runner.ensure(
        parser.evaluate("T(java.lang.Math).name == 'java.lang.Math'", context()),
        'T(Type) carries the written name',
      );
      runner.ensure(SecurityExpressionType('x') == const SecurityExpressionType('x'), 'type reference equality');
    });

    await runner.check('expression: operators', () {
      runner.ensure(parser.evaluate("'b' in ['a', 'b']", context()), 'in');
      runner.ensure(parser.evaluate("'abc' matches '^a.*'", context()), 'matches');
      runner.ensure(parser.evaluate('5 between [1, 10]', context()), 'between');
      runner.ensure(parser.evaluate('1 + 2 == 3', context()), 'arithmetic');
      runner.ensure(parser.evaluate('2 * 3 == 6', context()), 'multiplication');
      runner.ensure(parser.evaluate('2 < 3', context()), 'relational');
      runner.ensure(parser.evaluate('(1 == 1) ? (2 > 1) : (2 < 1)', context()), 'ternary');
      runner.ensure(parser.evaluate("#present ?: false", context(arguments: {'present': true})), 'elvis keeps a value');
      runner.ensure(parser.evaluate('#absent ?: true', context()), 'elvis falls back');
      runner.ensure(parser.evaluate('!false && (true || false)', context()), 'boolean operators');
    });

    await runner.check('expression: selection and projection', () {
      final numbers = [1, 2, 3, 4];
      const evaluator = _CollectionPermissionEvaluator();
      runner.ensure(
        parser.evaluate(
          "hasPermission(#numbers.?[#this > 2], 'two')",
          context(arguments: {'numbers': numbers}, evaluator: evaluator),
        ),
        'selection keeps matching elements',
      );
      runner.ensure(
        parser.evaluate(
          "hasPermission(#numbers.![#this * 2], 'doubled')",
          context(arguments: {'numbers': numbers}, evaluator: evaluator),
        ),
        'projection maps every element',
      );
    });

    await runner.check('expression: hasPermission uses the supplied evaluator', () {
      final evaluator = const _ReadDocumentPermissionEvaluator();
      runner.ensure(
        parser.evaluate("hasPermission('document-1', 'read')", context(evaluator: evaluator)),
        'custom evaluator grants',
      );
      runner.ensure(
        !parser.evaluate("hasPermission('document-1', 'write')", context(evaluator: evaluator)),
        'custom evaluator denies',
      );
      runner.ensure(
        !parser.evaluate("hasPermission('document-1', 'read')", context()),
        'the deny-all default denies',
      );
    });

    await runner.check('expression: role hierarchy applies to hasRole', () {
      final hierarchy = RoleHierarchy('ROLE_ADMIN > ROLE_USER');
      runner.ensure(
        parser.evaluate("hasRole('USER')", context(hierarchy: hierarchy)),
        'admin implies user',
      );
    });

    await runner.check('expression: fail-closed on an unresolvable value', () {
      runner.ensure(!parser.evaluate('#missing == null', context()), 'unresolved never equals null');
      runner.ensure(!parser.evaluate('#missing != null', context()), 'unresolved never differs either');
      runner.ensure(!parser.evaluate('#missing ?: false', context()), 'elvis of an unresolved value is not a grant');
    });

    await runner.expectThrows<ParserException>(
      'expression: malformed input raises ParserException',
      () => parser.evaluate("hasRole('ADMIN'", context()),
    );
    await runner.expectThrows<ParserException>(
      'expression: unknown function raises ParserException',
      () => parser.evaluate('unknownFunction()', context()),
    );

    await runner.check('SecurityExpressionHandler delegates to its parser', () {
      const handler = SecurityExpressionHandler();
      runner.ensure(handler.evaluate("hasRole('ADMIN')", context()), 'handler evaluates');
    });

    await runner.check('ExpressionAuthorizationManager adapts expressions into decisions', () {
      final manager = ExpressionAuthorizationManager<Object?>(
        "hasRole('ADMIN')",
        contextFactory: (authentication, _) => SecurityExpressionContext(authentication: authentication()),
      );
      runner.ensure(manager.check(() => full, null).isGranted(), 'admin grants');
      runner.ensure(manager.check(() => _auth(['ROLE_USER']), null).isDenied(), 'user denies');
    });

    await runner.check('SecurityExpressionPropertyResolvers consults custom resolvers', () {
      SecurityExpressionPropertyResolvers.clear();
      SecurityExpressionPropertyResolvers.register(const _StaticResolver());
      final value = SecurityExpressionPropertyResolvers.resolve(_ResolvedTarget(), 'label');
      runner.ensure(value == 'custom', 'custom resolver wins');
      SecurityExpressionPropertyResolvers.clear();
      runner.ensure(
        identical(SecurityExpressionPropertyResolvers.resolve(_ResolvedTarget(), 'label'), SecurityExpressionPropertyResolvers.NOT_RESOLVED),
        'unknown property is not resolved',
      );
    });
  }
}

class _ResolvedTarget {}

class _StaticResolver implements SecurityExpressionPropertyResolver {
  const _StaticResolver();

  @override
  Object? resolve(Object target, String property) {
    if (target is _ResolvedTarget && property == 'label') return 'custom';
    return SecurityExpressionPropertyResolvers.NOT_RESOLVED;
  }
}
