import 'package:jetleaf_core/intercept.dart' show MethodInvocation;
import 'package:jetleaf_core/lang.dart' show Method;
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/config.dart';
import 'package:test/test.dart';

final class _EmptyMetadataSource implements MethodSecurityMetadataSource {
  @override
  List<Object> obtainAttributes(Method method) => const [];
}

final class _MarkerExpressionHandler implements MethodSecurityExpressionHandler {
  final SecurityExpressionParser parser = const SecurityExpressionParser();
  @override
  SecurityExpressionParser obtainParser() => parser;

  @override
  bool evaluate(String expression, MethodSecurityExpressionContext context) => true;

  @override
  Iterable<Object?> filter(
    String expression,
    MethodSecurityExpressionContext context,
    Iterable<Object?> elements,
  ) => elements;
}

final class _AllowPermissionEvaluator implements PermissionEvaluator {
  @override
  bool hasPermission(Object? authentication, Object? target, String permission) => true;
}

final class _MarkerArgumentResolver implements MethodSecurityArgumentResolver {
  @override
  Map<String, Object?> resolveArguments(MethodInvocation invocation) => const {'custom': true};
}

void main() {
  group('MethodSecurityAutoConfiguration strategy wiring', () {
    const configuration = MethodSecurityAutoConfiguration();

    test('the before interceptor uses supplied strategies', () {
      final handler = _MarkerExpressionHandler();
      final evaluator = _AllowPermissionEvaluator();
      final resolver = _MarkerArgumentResolver();

      final interceptor = configuration.methodSecurityBeforeInterceptor(
        _EmptyMetadataSource(),
        RoleHierarchy(),
        expressionHandler: handler,
        permissionEvaluator: evaluator,
        argumentResolver: resolver,
      ) as AuthorizationManagerBeforeMethodInterceptor;

      expect(interceptor.expressionHandler, same(handler));
      expect(interceptor.permissionEvaluator, same(evaluator));
      expect(interceptor.argumentResolver, same(resolver));
    });

    test('the after interceptor uses supplied strategies', () {
      final handler = _MarkerExpressionHandler();
      final evaluator = _AllowPermissionEvaluator();
      final resolver = _MarkerArgumentResolver();

      final interceptor = configuration.methodSecurityAfterInterceptor(
        _EmptyMetadataSource(),
        RoleHierarchy(),
        expressionHandler: handler,
        permissionEvaluator: evaluator,
        argumentResolver: resolver,
      ) as AuthorizationManagerAfterMethodInterceptor;

      expect(interceptor.expressionHandler, same(handler));
      expect(interceptor.permissionEvaluator, same(evaluator));
      expect(interceptor.argumentResolver, same(resolver));
    });

    test('the interceptors fall back to framework strategies', () {
      final before = configuration.methodSecurityBeforeInterceptor(
        _EmptyMetadataSource(),
        RoleHierarchy(),
      ) as AuthorizationManagerBeforeMethodInterceptor;
      final after = configuration.methodSecurityAfterInterceptor(
        _EmptyMetadataSource(),
        RoleHierarchy(),
      ) as AuthorizationManagerAfterMethodInterceptor;

      expect(before.expressionHandler, same(MethodSecurityExpressionHandler.DEFAULT_HANDLER));
      expect(before.permissionEvaluator, isA<DenyAllPermissionEvaluator>());
      expect(before.argumentResolver, isA<DefaultMethodSecurityArgumentResolver>());
      expect(after.expressionHandler, same(MethodSecurityExpressionHandler.DEFAULT_HANDLER));
      expect(after.permissionEvaluator, isA<DenyAllPermissionEvaluator>());
      expect(after.argumentResolver, isA<DefaultMethodSecurityArgumentResolver>());
    });
  });
}
