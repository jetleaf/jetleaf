import 'package:jetleaf_core/utils.dart' show ParserException;
import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';

class _User {
  const _User(this.name, this.organization);

  final String name;
  final String organization;
}

class _UserResolver implements SecurityExpressionPropertyResolver {
  const _UserResolver();

  @override
  Object? resolve(Object target, String property) {
    if (target is _User) {
      if (property == 'name') return target.name;
      if (property == 'organization') return target.organization;
    }
    return SecurityExpressionPropertyResolvers.notResolved;
  }
}

class _AllowReportsEvaluator implements PermissionEvaluator {
  const _AllowReportsEvaluator();

  @override
  bool hasPermission(Object? authentication, Object? target, String permission) {
    return target is _User && permission == 'read' && authentication is Authentication;
  }
}

/// A [SecurityRequest] backed by plain values, with no `jetleaf_web` request.
class _FakeSecurityRequest implements SecurityRequest {
  _FakeSecurityRequest({
    this.method = 'GET',
    Uri? uri,
    this.origin = '10.1.2.3',
    this.contextPath = '',
    this.queryString,
    this.parameters = const {},
    this.attributes = const {},
    this.pathVariables = const {},
    this.contentLength = -1,
  }) : uri = uri ?? Uri.parse('/');

  final String method;
  final Uri uri;
  final String origin;
  final String contextPath;
  final String? queryString;
  final Map<String, List<String>> parameters;
  final Map<String, Object> attributes;
  final Map<String, String> pathVariables;
  final int contentLength;

  @override
  String getMethod() => method;

  @override
  Uri getRequestURI() => uri;

  @override
  String getOrigin() => origin;

  @override
  String getContextPath() => contextPath;

  @override
  String? getQueryString() => queryString;

  @override
  Map<String, List<String>> getParameterMap() => parameters;

  @override
  Map<String, Object> getAttributes() => attributes;

  @override
  Map<String, String> getPathVariables() => pathVariables;

  @override
  int getContentLength() => contentLength;
}

Authentication authenticated(String name, List<String> authorities) =>
    UsernamePasswordAuthenticationToken.authenticated(
      principal: name,
      authorities: {
        for (final authority in authorities) SimpleGrantedAuthority(authority),
      },
    );

void main() {
  const parser = SecurityExpressionParser();

  setUp(() => SecurityExpressionPropertyResolvers.register(const _UserResolver()));
  tearDown(() => SecurityExpressionPropertyResolvers.clear());

  final alice = SecurityExpressionContext(authentication: authenticated('alice', ['ROLE_USER']));
  final admin = SecurityExpressionContext(authentication: authenticated('admin', ['ROLE_ADMIN']));
  final anonymous = SecurityExpressionContext(authentication: AnonymousAuthenticationToken());

  group('lazy evaluation', () {
    test('or does not evaluate a satisfied right operand', () {
      expect(parser.evaluate('permitAll() or unknownFn()', alice), isTrue);
      expect(parser.evaluate('permitAll or unknownFn', alice), isTrue);
    });

    test('and does not evaluate a falsified right operand', () {
      expect(parser.evaluate('denyAll() and unknownFn()', alice), isFalse);
    });

    test('ternary only evaluates the selected branch', () {
      expect(parser.evaluate('true ? true : unknownFn()', alice), isTrue);
    });

    test('an unsatisfied left operand still surfaces the right error', () {
      expect(() => parser.evaluate('unknownFn() or permitAll()', alice), throwsA(isA<ParserException>()));
    });
  });

  group('fail-closed resolution', () {
    test('two missing operands never grant equality', () {
      const empty = SecurityExpressionContext();
      expect(parser.evaluate('#userId == authentication.name', empty), isFalse);
      expect(parser.evaluate('#userId != authentication.name', empty), isFalse);
    });

    test('missing operands never grant inequality', () {
      expect(parser.evaluate('#missing != authentication.name', alice), isFalse);
      expect(parser.evaluate('#missing == #alsoMissing', alice), isFalse);
    });

    test('resolved null equality still works for explicit values', () {
      const context = SecurityExpressionContext(arguments: {'value': null});
      expect(parser.evaluate('#value == null', context), isTrue);
      expect(parser.evaluate('null == null', context), isTrue);
    });

    test('a property path through null is unresolved rather than null', () {
      const context = SecurityExpressionContext(returnObject: null);
      expect(parser.evaluate('returnObject.ownerId == authentication.name', context), isFalse);
    });

    test('an unauthenticated principal is not resolved as an empty name', () {
      const context = SecurityExpressionContext();
      expect(parser.evaluate('authentication.name == principal.name', context), isFalse);
    });
  });

  group('value paths', () {
    test('nested parameter paths resolve through maps', () {
      const context = SecurityExpressionContext(
        arguments: {
          'user': {'name': 'alice', 'address': {'city': 'Lagos'}},
        },
      );
      expect(parser.evaluate("#user.name == 'alice'", context), isTrue);
      expect(parser.evaluate("#user.address.city == 'Lagos'", context), isTrue);
    });

    test('nested parameter paths resolve through registered resolvers', () {
      const context = SecurityExpressionContext(
        arguments: {'user': _User('alice', 'acme')},
      );
      expect(parser.evaluate("#user.organization == 'acme'", context), isTrue);
    });

    test('unknown bare identifiers are errors, not strings', () {
      expect(() => parser.evaluate("admin == 'admin'", alice), throwsA(isA<ParserException>()));
    });

    test('authentication exposes its full state', () {
      expect(parser.evaluate("'ROLE_USER' in authentication.authorities", alice), isTrue);
      expect(parser.evaluate('authentication.authenticated == true', alice), isTrue);
      expect(parser.evaluate("authentication.principal == 'alice'", alice), isTrue);
      expect(parser.evaluate('authentication.credentials == null', alice), isTrue);
      expect(parser.evaluate('authentication.details == null', alice), isTrue);
    });
  });

  group('function arguments', () {
    test('hasRole evaluates its argument expression', () {
      const context = SecurityExpressionContext(
        authentication: null,
        arguments: {'role': 'ADMIN'},
      );
      final withAdmin = SecurityExpressionContext(
        authentication: authenticated('admin', ['ROLE_ADMIN']),
        arguments: context.arguments,
      );
      expect(parser.evaluate('hasRole(#role)', withAdmin), isTrue);
    });

    test('hasAnyRole evaluates a list-valued argument', () {
      final context = SecurityExpressionContext(
        authentication: authenticated('admin', ['ROLE_ADMIN']),
        arguments: {
          'roles': ['USER', 'ADMIN'],
        },
      );
      expect(parser.evaluate('hasAnyRole(#roles)', context), isTrue);
    });

    test('an unresolved role argument denies instead of matching a placeholder', () {
      expect(parser.evaluate('hasRole(#missing)', admin), isFalse);
    });
  });

  group('precedence and operands', () {
    test('unary not binds tighter than equality', () {
      const context = SecurityExpressionContext(arguments: {'flag': false});
      // (!false) == 0 is false; !(false == 0) would be true.
      expect(parser.evaluate('!#flag == 0', context), isFalse);
    });

    test('comparisons accept general left and right operands', () {
      expect(parser.evaluate("hasRole('ADMIN') == true", admin), isTrue);
      expect(parser.evaluate("hasRole('ADMIN') == hasAuthority('ROLE_ADMIN')", admin), isTrue);
      expect(parser.evaluate('(#a) == #b', const SecurityExpressionContext(arguments: {'a': 1, 'b': 1})), isTrue);
    });
  });

  group('operators', () {
    const context = SecurityExpressionContext(arguments: {'age': 30, 'a': 2, 'b': 3});

    test('relational operators', () {
      expect(parser.evaluate('#age >= 18', context), isTrue);
      expect(parser.evaluate('#age < 18', context), isFalse);
      expect(parser.evaluate("'b' > 'a'", context), isTrue);
    });

    test('in, matches and between', () {
      expect(parser.evaluate("'ADMIN' in ['ADMIN', 'MOD']", context), isTrue);
      expect(parser.evaluate("'abc123' matches '^[a-z]+[0-9]+\$'", context), isTrue);
      expect(parser.evaluate('#age between [18, 65]', context), isTrue);
      expect(parser.evaluate('#age between [40, 65]', context), isFalse);
    });

    test('arithmetic and string concatenation', () {
      expect(parser.evaluate('#a + #b == 5', context), isTrue);
      expect(parser.evaluate('#b - #a == 1', context), isTrue);
      expect(parser.evaluate('#a * #b == 6', context), isTrue);
      expect(parser.evaluate("'ROLE_' + 'ADMIN' == 'ROLE_ADMIN'", context), isTrue);
    });

    test('ternary and Elvis', () {
      expect(parser.evaluate("(#age > 18 ? 'adult' : 'minor') == 'adult'", context), isTrue);
      expect(parser.evaluate("(#missing ?: 'fallback') == 'fallback'", context), isTrue);
    });

    test('division by zero is a Jetleaf error', () {
      expect(() => parser.evaluate('#a / 0 == 0', context), throwsA(isA<ParserException>()));
    });
  });

  group('references and collections', () {
    test('bean references resolve from the context', () {
      const context = SecurityExpressionContext(beans: {'flag': true});
      expect(parser.evaluate('@flag', context), isTrue);
      expect(() => parser.evaluate('@nope', context), throwsA(isA<ParserException>()));
    });

    test('type references carry their qualified name', () {
      expect(parser.evaluate("T(java.lang.Math).name == 'java.lang.Math'", alice), isTrue);
    });

    test('collection selection filters elements with #this', () {
      expect(parser.evaluate('[1, 2, 3].?[#this > 1] == [2, 3]', alice), isTrue);
    });

    test('collection projection maps elements with #this', () {
      expect(parser.evaluate('[1, 2].![#this * 10] == [10, 20]', alice), isTrue);
    });
  });

  group('terminals', () {
    test('isFullyAuthenticated and isRememberMe', () {
      expect(parser.evaluate('isFullyAuthenticated()', alice), isTrue);
      expect(parser.evaluate('isFullyAuthenticated()', anonymous), isFalse);
      expect(parser.evaluate('isRememberMe()', alice), isFalse);
    });

    test('hasPermission uses the configured evaluator and denies by default', () {
      const target = _User('alice', 'acme');
      final allowed = SecurityExpressionContext(
        authentication: authenticated('alice', ['ROLE_USER']),
        arguments: {'target': target},
        permissionEvaluator: const _AllowReportsEvaluator(),
      );
      expect(parser.evaluate("hasPermission(#target, 'read')", allowed), isTrue);
      expect(parser.evaluate("hasPermission(#target, 'write')", allowed), isFalse);
      expect(
        parser.evaluate(
          "hasPermission(#target, 'read')",
          SecurityExpressionContext(
            authentication: authenticated('alice', ['ROLE_USER']),
            arguments: {'target': target},
          ),
        ),
        isFalse,
      );
    });

    test('hasIpAddress matches an exact address and a CIDR block', () {
      final context = SecurityExpressionContext(
        request: _FakeSecurityRequest(origin: '10.1.2.3'),
      );
      expect(parser.evaluate("hasIpAddress('10.1.2.3')", context), isTrue);
      expect(parser.evaluate("hasIpAddress('10.0.0.0/8')", context), isTrue);
      expect(parser.evaluate("hasIpAddress('192.168.0.0/16')", context), isFalse);
    });
  });

  group('neutral request context', () {
    test('request properties resolve from a SecurityRequest alone', () {
      final uri = Uri.parse('/api/users/42?page=2');
      final context = SecurityExpressionContext(
        arguments: {
          'expectedUri': uri,
          'expectedParameters': {
            'page': ['2'],
          },
          'expectedAttributes': {'traceId': 'abc'},
          'expectedPathVariables': {'id': '42'},
        },
        request: _FakeSecurityRequest(
          method: 'POST',
          uri: uri,
          origin: 'https://example.com:8443',
          contextPath: '/api',
          queryString: 'page=2',
          parameters: const {
            'page': ['2'],
          },
          attributes: const {'traceId': 'abc'},
          pathVariables: const {'id': '42'},
          contentLength: 12,
        ),
      );

      expect(parser.evaluate("request.method == 'POST'", context), isTrue);
      expect(parser.evaluate("request.path == '/api/users/42'", context), isTrue);
      expect(parser.evaluate('request.requestURI == #expectedUri', context), isTrue);
      expect(parser.evaluate('request.uri == #expectedUri', context), isTrue);
      expect(parser.evaluate("request.origin == 'https://example.com:8443'", context), isTrue);
      expect(parser.evaluate("request.contextPath == '/api'", context), isTrue);
      expect(parser.evaluate("request.queryString == 'page=2'", context), isTrue);
      expect(parser.evaluate('request.parameterMap == #expectedParameters', context), isTrue);
      expect(parser.evaluate('request.parameters == #expectedParameters', context), isTrue);
      expect(parser.evaluate('request.attributes == #expectedAttributes', context), isTrue);
      expect(parser.evaluate('request.pathVariables == #expectedPathVariables', context), isTrue);
      expect(parser.evaluate('request.contentLength == 12', context), isTrue);
    });

    test('hasIpAddress reads the origin of the neutral request', () {
      final context = SecurityExpressionContext(
        request: _FakeSecurityRequest(origin: '10.1.2.3'),
      );
      expect(parser.evaluate("hasIpAddress('10.1.2.3')", context), isTrue);
      expect(parser.evaluate("hasIpAddress('10.0.0.0/8')", context), isTrue);
      expect(parser.evaluate("hasIpAddress('192.168.0.0/16')", context), isFalse);
    });

    test('hasIpAddress denies when there is no request', () {
      const context = SecurityExpressionContext();
      expect(parser.evaluate("hasIpAddress('10.0.0.0/8')", context), isFalse);
    });

    test('RequestAuthorizationContext exposes the neutral contracts', () {
      final context = RequestAuthorizationContext(
        MockServerHttpRequest(path: '/api/users'),
        variables: {'id': '42'},
      );

      expect(context, isA<SecurityRequestContext>());
      expect(context.request, isA<SecurityRequest>());
      expect(context.request.getRequestURI().path, '/api/users');
      expect(context.variables, {'id': '42'});
    });
  });

  group('parse errors', () {
    test('malformed expressions raise ParserException', () {
      expect(() => parser.evaluate('(', alice), throwsA(isA<ParserException>()));
      expect(() => parser.evaluate('hasAnyRole([\'A\', \'B\')', alice), throwsA(isA<ParserException>()));
      expect(() => parser.evaluate("unknownFn()", alice), throwsA(isA<ParserException>()));
      expect(() => parser.evaluate('hasRole()', alice), throwsA(isA<ParserException>()));
      expect(() => parser.evaluate('true false', alice), throwsA(isA<ParserException>()));
    });
  });

  group('ExpressionAuthorizationManager', () {
    test('a context factory does not drop the manager role hierarchy', () {
      final manager = ExpressionAuthorizationManager<RequestAuthorizationContext>(
        "hasRole('USER')",
        roleHierarchy: RoleHierarchy('ROLE_ADMIN > ROLE_USER'),
        contextFactory: (authentication, context) => SecurityExpressionContext(
          authentication: authentication(),
        ),
      );

      final decision = manager.check(
        () => authenticated('admin', ['ROLE_ADMIN']),
        RequestAuthorizationContext(MockServerHttpRequest()),
      );
      expect(decision.isGranted, isTrue);
    });

    test('a context factory hierarchy wins over the manager hierarchy', () {
      final manager = ExpressionAuthorizationManager<RequestAuthorizationContext>(
        "hasRole('USER')",
        roleHierarchy: RoleHierarchy('ROLE_ADMIN > ROLE_USER'),
        contextFactory: (authentication, context) => SecurityExpressionContext(
          authentication: authentication(),
          roleHierarchy: RoleHierarchy('ROLE_OTHER > ROLE_USER'),
        ),
      );

      final decision = manager.check(
        () => authenticated('admin', ['ROLE_ADMIN']),
        RequestAuthorizationContext(MockServerHttpRequest()),
      );
      expect(decision.isGranted, isFalse);
    });

    test('URL rules expose request data', () {
      final manager = ExpressionAuthorizationManager<RequestAuthorizationContext>(
        "request.method == 'GET' and request.path == '/api/users'",
      );

      final decision = manager.check(
        () => authenticated('alice', ['ROLE_USER']),
        RequestAuthorizationContext(MockServerHttpRequest(path: '/api/users')),
      );
      expect(decision.isGranted, isTrue);
    });

    test('URL rules expose URI template variables as arguments', () {
      final manager = ExpressionAuthorizationManager<RequestAuthorizationContext>(
        "#id == '42'",
      );

      final decision = manager.check(
        () => authenticated('alice', ['ROLE_USER']),
        RequestAuthorizationContext(
          MockServerHttpRequest(path: '/api/users/42'),
          variables: {'id': '42'},
        ),
      );
      expect(decision.isGranted, isTrue);
    });
  });
}
