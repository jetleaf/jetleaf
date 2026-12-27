import 'package:jetleaf_core/intercept.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:test/test.dart';

import './method_security_test_support.dart';

/// Handler that records evaluations and returns a fixed decision.
final class RecordingExpressionHandler implements MethodSecurityExpressionHandler {
  final bool decision;
  final List<String> expressions = [];

  RecordingExpressionHandler(this.decision);

  @override
  SecurityExpressionParser obtainParser() => const SecurityExpressionParser();

  @override
  bool evaluate(String expression, MethodSecurityExpressionContext context) {
    expressions.add(expression);
    return decision;
  }

  @override
  Iterable<Object?> filter(
    String expression,
    MethodSecurityExpressionContext context,
    Iterable<Object?> elements,
  ) => elements.where((element) => evaluate(expression, context.withFilterObject(element)));
}

/// Permission evaluator that grants every request and records its inputs.
final class RecordingPermissionEvaluator implements PermissionEvaluator {
  final List<(Object?, Object?, String)> calls = [];

  @override
  bool hasPermission(Object? authentication, Object? target, String permission) {
    calls.add((authentication, target, permission));
    return true;
  }
}

Authentication userAuthentication([String role = 'ROLE_USER']) =>
    UsernamePasswordAuthenticationToken.authenticated(
      principal: 'alice',
      authorities: {SimpleGrantedAuthority(role)},
    );

R runAs<R>(Authentication authentication, R Function() body) =>
    SecurityContextHolder.runWithContext(body, SecurityContext(authentication));

void main() {
  group('bindMethodArguments', () {
    test('binds positional and named parameters, honouring '
        '@SecurityParameter', () {
      final method = registerSyntheticMethod<SyntheticOwnerA>(
        name: 'transfer',
        parameters: [
          syntheticParameter(
            'from',
            String,
            index: 0,
            annotations: const [SecurityParameter('source')],
          ),
          syntheticParameter('to', String, index: 1),
          syntheticParameter('amount', int, index: 2, isNamed: true),
        ],
      );
      final invocation = FakeMethodInvocation<void>(
        method: method,
        arguments: ExecutableArgument.unmodified({'amount': 5}, ['a', 'b']),
        body: () {},
      );

      expect(
        bindMethodArguments(invocation),
        {'source': 'a', 'to': 'b', 'amount': 5},
      );
    });

    test('ignores named arguments that are not parameters', () {
      final method = registerSyntheticMethod<SyntheticOwnerB>(
        name: 'save',
        parameters: [syntheticParameter('id', String)],
      );
      final invocation = FakeMethodInvocation<void>(
        method: method,
        arguments: ExecutableArgument.unmodified({'ghost': 1}, ['x']),
        body: () {},
      );

      expect(bindMethodArguments(invocation), {'id': 'x'});
    });

    test('binds default values for unsupplied optional positional parameters', () {
      final method = registerSyntheticMethod<SyntheticOwnerC>(
        name: 'page',
        parameters: [
          syntheticParameter('size', int, isOptional: true, hasDefaultValue: true, defaultValue: 10),
        ],
      );
      final invocation = FakeMethodInvocation<void>(
        method: method,
        arguments: ExecutableArgument.none(),
        body: () {},
      );

      expect(bindMethodArguments(invocation), {'size': 10});
    });

    test('binds @AuthenticationPrincipal and @CurrentSecurityContext', () {
      final method = registerSyntheticMethod<SyntheticOwnerD>(
        name: 'audit',
        parameters: [
          syntheticParameter('actor', String, index: 0, annotations: const [AuthenticationPrincipal()]),
          syntheticParameter('context', SecurityContext, index: 1, annotations: const [CurrentSecurityContext()]),
        ],
      );
      final invocation = FakeMethodInvocation<void>(
        method: method,
        arguments: ExecutableArgument.none(),
        body: () {},
      );

      final bound = runAs(userAuthentication(), () => bindMethodArguments(invocation));
      expect(bound['actor'], 'alice');
      expect(bound['context'], isA<SecurityContext>());
      expect((bound['context'] as SecurityContext).authentication?.obtainName(), 'alice');
    });

    test('binds the authentication itself for Authentication-typed parameters', () {
      final method = registerSyntheticMethod<SyntheticOwnerE>(
        name: 'audit',
        parameters: [
          syntheticParameter('authentication', Authentication, annotations: const [AuthenticationPrincipal()]),
        ],
      );
      final invocation = FakeMethodInvocation<void>(
        method: method,
        arguments: ExecutableArgument.none(),
        body: () {},
      );

      final bound = runAs(userAuthentication(), () => bindMethodArguments(invocation));
      expect(bound['authentication'], isA<Authentication>());
    });

    test('resolves an annotation expression path', () {
      final method = registerSyntheticMethod<SyntheticOwnerF>(
        name: 'audit',
        parameters: [
          syntheticParameter(
            'organizationId',
            Object,
            annotations: const [AuthenticationPrincipal(expression: 'organization.id')],
          ),
        ],
      );
      final authentication = UsernamePasswordAuthenticationToken.authenticated(
        principal: {
          'organization': {'id': 42},
        },
        authorities: {const SimpleGrantedAuthority('ROLE_USER')},
      );
      final invocation = FakeMethodInvocation<void>(
        method: method,
        arguments: ExecutableArgument.none(),
        body: () {},
      );

      final bound = runAs(authentication, () => bindMethodArguments(invocation));
      expect(bound['organizationId'], 42);
    });

    test('an unresolvable annotation expression is an IllegalArgumentException', () {
      final method = registerSyntheticMethod<SyntheticOwnerA>(
        name: 'audit',
        parameters: [
          syntheticParameter(
            'missing',
            Object,
            annotations: const [AuthenticationPrincipal(expression: 'does.not.exist')],
          ),
        ],
      );
      final invocation = FakeMethodInvocation<void>(
        method: method,
        arguments: ExecutableArgument.none(),
        body: () {},
      );

      expect(
        () => runAs(userAuthentication(), () => bindMethodArguments(invocation)),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });

  group('AuthorizationManagerBeforeMethodInterceptor', () {
    test('denies when @PreAuthorize fails', () async {
      final method = registerSyntheticMethod<SyntheticOwnerB>(
        name: 'secure',
        methodAnnotations: const [PreAuthorize("hasRole('ADMIN')")],
      );
      final invocation = FakeMethodInvocation<void>(method: method, body: () {});
      const interceptor = AuthorizationManagerBeforeMethodInterceptor();

      await expectLater(
        runAs(userAuthentication(), () => interceptor.beforeInvocation(invocation)),
        throwsA(isA<AccessDeniedException>()),
      );
    });

    test('a custom expression handler is honoured', () async {
      final method = registerSyntheticMethod<SyntheticOwnerC>(
        name: 'secure',
        methodAnnotations: const [PreAuthorize('permitAll()')],
      );
      final invocation = FakeMethodInvocation<void>(method: method, body: () {});
      final handler = RecordingExpressionHandler(false);
      final interceptor = AuthorizationManagerBeforeMethodInterceptor(expressionHandler: handler);

      await expectLater(
        runAs(userAuthentication(), () => interceptor.beforeInvocation(invocation)),
        throwsA(isA<AccessDeniedException>()),
      );
      expect(handler.expressions, ['permitAll()']);
    });

    test('hasPermission uses the configured PermissionEvaluator', () async {
      final method = registerSyntheticMethod<SyntheticOwnerD>(
        name: 'read',
        methodAnnotations: const [PreAuthorize("hasPermission(#document, 'read')")],
        parameters: [syntheticParameter('document', Object)],
      );
      final invocation = FakeMethodInvocation<void>(
        method: method,
        arguments: ExecutableArgument.positional(['doc-1']),
        body: () {},
      );
      final evaluator = RecordingPermissionEvaluator();
      final interceptor = AuthorizationManagerBeforeMethodInterceptor(permissionEvaluator: evaluator);

      await runAs(userAuthentication(), () => interceptor.beforeInvocation(invocation));
      expect(evaluator.calls, hasLength(1));
      expect(evaluator.calls.single.$2, 'doc-1');
      expect(evaluator.calls.single.$3, 'read');
    });

    test('@PreFilter denies when an element fails the filter expression', () async {
      final method = registerSyntheticMethod<SyntheticOwnerE>(
        name: 'delete',
        methodAnnotations: const [PreFilter("filterObject == 'keep'")],
        parameters: [syntheticParameter('ids', List)],
      );
      final invocation = FakeMethodInvocation<void>(
        method: method,
        arguments: ExecutableArgument.positional([['keep', 'drop']]),
        body: () {},
      );
      const interceptor = AuthorizationManagerBeforeMethodInterceptor();

      await expectLater(
        runAs(userAuthentication(), () => interceptor.beforeInvocation(invocation)),
        throwsA(isA<AccessDeniedException>()),
      );
    });

    test('canIntercept recognises pre-filter attributes', () {
      final method = registerSyntheticMethod<SyntheticOwnerF>(
        name: 'guarded',
        methodAnnotations: const [PreFilter('true')],
      );

      expect(const AuthorizationManagerBeforeMethodInterceptor().canIntercept(method), isTrue);
    });
  });

  group('interceptor pipeline shape', () {
    test('before, invocation and after compose around a real SimpleMethodInvocation', () async {
      final method = registerSyntheticMethod<SyntheticOwnerF>(
        name: 'run',
        methodAnnotations: const [
          PreAuthorize("hasRole('USER')"),
          PostAuthorize('returnObject == "ok"'),
        ],
      );
      final invocation = SimpleMethodInvocation<String>(
        Object(),
        Class<Object>(),
        method,
        ExecutableArgument.none(),
        () async => 'ok',
      );
      const before = AuthorizationManagerBeforeMethodInterceptor();
      const after = AuthorizationManagerAfterMethodInterceptor();

      final result = await runAs(userAuthentication(), () async {
        await before.beforeInvocation(invocation);
        final value = await invocation.proceed();
        await after.afterReturning(invocation, value, Class<String>());
        return value;
      });

      expect(result, 'ok');
    });

    test('a pre-authorization denial prevents the method body from running', () async {
      final method = registerSyntheticMethod<SyntheticOwnerA>(
        name: 'run',
        methodAnnotations: const [PreAuthorize("hasRole('ADMIN')")],
      );
      var bodyRan = false;
      final invocation = SimpleMethodInvocation<String>(
        Object(),
        Class<Object>(),
        method,
        ExecutableArgument.none(),
        () async {
          bodyRan = true;
          return 'ok';
        },
      );
      const before = AuthorizationManagerBeforeMethodInterceptor();

      await expectLater(
        runAs(userAuthentication(), () => before.beforeInvocation(invocation)),
        throwsA(isA<AccessDeniedException>()),
      );
      expect(bodyRan, isFalse);
    });
  });

  group('AuthorizationManagerAfterMethodInterceptor', () {    test('denies when @PostAuthorize fails', () async {
      final method = registerSyntheticMethod<SyntheticOwnerA>(
        name: 'load',
        methodAnnotations: const [PostAuthorize('returnObject == "allowed"')],
      );
      final invocation = FakeMethodInvocation<String>(
        method: method,
        body: () => 'denied',
      );
      const interceptor = AuthorizationManagerAfterMethodInterceptor();

      await expectLater(
        runAs(
          userAuthentication(),
          () => interceptor.afterReturning(invocation, 'denied', Class<String>()),
        ),
        throwsA(isA<AccessDeniedException>()),
      );
    });

    test('@PostFilter removes rejected elements from a mutable list', () async {
      final method = registerSyntheticMethod<SyntheticOwnerB>(
        name: 'loadAll',
        methodAnnotations: const [PostFilter("filterObject == 'keep'")],
      );
      final invocation = FakeMethodInvocation<List<Object?>>(
        method: method,
        body: () => ['keep', 'drop'],
      );
      final result = ['keep', 'drop'];
      const interceptor = AuthorizationManagerAfterMethodInterceptor();

      await runAs(
        userAuthentication(),
        () => interceptor.afterReturning(invocation, result, Class<List>()),
      );
      expect(result, ['keep']);
    });

    test('@PostFilter hijacks an immutable list when the filtered value fits T', () async {
      final method = registerSyntheticMethod<SyntheticOwnerC>(
        name: 'loadAll',
        methodAnnotations: const [PostFilter("filterObject == 'keep'")],
      );
      final invocation = FakeMethodInvocation<List<Object?>>(
        method: method,
        body: () => const ['keep', 'drop'],
      );
      const interceptor = AuthorizationManagerAfterMethodInterceptor();

      await runAs(
        userAuthentication(),
        () => interceptor.afterReturning(invocation, const ['keep', 'drop'], Class<List>()),
      );
      expect(invocation.obtainResult(), ['keep']);
    });

    test('@AuthorizeReturnObject is enforced against the returned object', () async {
      final method = registerSyntheticMethod<SyntheticOwnerD>(
        name: 'load',
        methodAnnotations: const [AuthorizeReturnObject('returnObject == "allowed"')],
      );
      final invocation = FakeMethodInvocation<String>(
        method: method,
        body: () => 'denied',
      );
      const interceptor = AuthorizationManagerAfterMethodInterceptor();

      await expectLater(
        runAs(
          userAuthentication(),
          () => interceptor.afterReturning(invocation, 'denied', Class<String>()),
        ),
        throwsA(isA<AccessDeniedException>()),
      );
    });

    test('canIntercept recognises post-filter attributes', () {
      final method = registerSyntheticMethod<SyntheticOwnerE>(
        name: 'loadAll',
        methodAnnotations: const [PostFilter('true')],
      );

      expect(const AuthorizationManagerAfterMethodInterceptor().canIntercept(method), isTrue);
    });
  });
}
