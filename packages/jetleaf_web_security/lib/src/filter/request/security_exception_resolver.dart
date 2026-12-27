import 'package:jetleaf_core/lang.dart' show Ordered, PriorityOrdered;
import 'package:jetleaf_web/jetleaf_web.dart';

import '../../authorization/entry_point/access_denied_handler.dart';
import '../../authorization/entry_point/authentication_entry_point.dart';
import 'package:jetleaf_security/core.dart';

/// {@template security_exception_resolver}
/// Maps security failures raised while invoking a handler to HTTP responses.
///
/// Filter-level failures are handled by `ExceptionTranslationFilter`, but a
/// method-security interceptor throws from inside the controller invocation,
/// where the filter chain can no longer translate it. This resolver closes that
/// gap so an authorization denial is always a 403 rather than a generic 500.
/// {@endtemplate}
final class SecurityExceptionResolver implements ExceptionResolver, PriorityOrdered {
  /// Writer used for unauthenticated failures.
  final AuthenticationEntryPoint entryPoint;

  /// Writer used for authorization denials.
  final AccessDeniedHandler accessDeniedHandler;

  /// Creates a resolver that delegates to the configured response writers.
  /// 
  /// {@macro security_exception_resolver}
  const SecurityExceptionResolver({
    this.entryPoint = const BearerAuthenticationEntryPoint(),
    this.accessDeniedHandler = const JsonAccessDeniedHandler(),
  });

  @override
  int getOrder() => Ordered.HIGHEST_PRECEDENCE - 1;

  @override
  List<MediaType> getSupportedMediaTypes() => const [MediaType.APPLICATION_JSON];

  @override
  Future<bool> resolve(ServerHttpRequest request, ServerHttpResponse response, HandlerMethod? handler, Object ex, StackTrace stackTrace) async {
    if (ex is! SecurityException) return false;

    response.getHeaders().setContentType(MediaType.APPLICATION_JSON);
    if (ex is AuthenticationException) {
      await entryPoint.commence(request, response, ex);
    } else if (ex is AccessDeniedException) {
      await accessDeniedHandler.handle(request, response, ex);
    } else {
      return false;
    }
    return true;
  }
}