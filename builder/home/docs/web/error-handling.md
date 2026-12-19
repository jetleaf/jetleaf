---
title: Error handling
description: Handle exceptions consistently with HTTP exceptions, @RestControllerAdvice, @ExceptionHandler, and custom exception resolvers.
---

# Error handling

Jetleaf separates error handling from endpoint logic. Handlers throw typed exceptions; controller advice, exception resolvers, and built-in handlers convert them into consistent HTTP responses. For JSON APIs, `@RestControllerAdvice` plus `@ExceptionHandler` is the primary mechanism.

## The error pipeline

An exception can come from argument resolution, type conversion, message conversion, the handler itself, or a return value handler. The dispatcher catches it and hands it to exception resolution.

Resolution is a chain:

1. **Controller advice.** `@RestControllerAdvice` and `@ControllerAdvice` classes are searched for an `@ExceptionHandler` method whose declared types match the exception.
2. **Registered resolvers.** Any `ExceptionResolver` pods that can handle the exception, in `@Order` sequence.
3. **Built-in resolvers.** The REST resolver for API responses, the HTML resolver for view responses.

The first step that can handle the exception writes the response. If nothing handles it, the exception becomes a `500`, the stack trace is logged, and the body is kept generic.

Advice is consulted before resolvers, so a domain handler in advice is usually enough. A resolver is for mapping that applies across many controllers or for exceptions raised where advice is not in scope.

## HTTP exceptions

`jetleaf_web` ships a family of exceptions that already carry an HTTP status:

| Exception | Status |
| --- | --- |
| `BadRequestException` | `400 Bad Request` |
| `UnauthorizedException` | `401 Unauthorized` |
| `ForbiddenException` | `403 Forbidden` |
| `NotFoundException` | `404 Not Found` |
| `MethodNotAllowedException` | `405 Method Not Allowed` |
| `RequestTimeoutException` | `408 Request Timeout` |
| `ConflictException` | `409 Conflict` |
| `PayloadTooLargeException` | `413 Payload Too Large` |
| `UnsupportedMediaTypeException` | `415 Unsupported Media Type` |
| `NotAcceptableException` | `406 Not Acceptable` |
| `TooManyRequestsException` | `429 Too Many Requests` |
| `InternalServerErrorException` | `500 Internal Server Error` |
| `BadGatewayException` | `502 Bad Gateway` |
| `ServiceUnavailableException` | `503 Service Unavailable` |
| `GatewayTimeoutException` | `504 Gateway Timeout` |
| `HttpException` | Any status via `statusCode` |

Throw them from services or controllers:

```dart title="lib/article_controller.dart"
@GetMapping(path: '/{id}')
Future<Article> get(@PathVariable(value: 'id') String id) async {
  final article = await _articles.findById(id);
  if (article == null) {
    throw NotFoundException('Article $id not found');
  }
  return article;
}
```

`HttpException` carries `statusCode`, `message`, optional `uri`, `details`, and an optional `originalException`/`originalStackTrace`. The built-in REST exception resolver converts them to a JSON error body with the matching status.

## Controller advice

`@RestControllerAdvice` declares a class whose `@ExceptionHandler` methods apply to REST controllers. Without selector attributes, advice applies globally; narrow it with `assignableTypes`, `annotations`, or `basePackages`.

```dart title="lib/api_exception_handler.dart"
@RestControllerAdvice()
class ApiExceptionHandler {
  @ExceptionHandler([ClassType<NotFoundException>()])
  Future<ResponseBody<Map<String, Object>>> notFound(NotFoundException ex) async {
    return ResponseBody.of(HttpStatus.NOT_FOUND, {
      'error': 'not_found',
      'message': ex.message,
    });
  }

  @ExceptionHandler([ClassType<BadRequestException>()])
  Future<ResponseBody<Map<String, Object>>> badRequest(BadRequestException ex) async {
    return ResponseBody.of(HttpStatus.BAD_REQUEST, {
      'error': 'bad_request',
      'message': ex.message,
    });
  }

  @ExceptionHandler([ClassType<ArgumentError>()])
  Future<ResponseBody<Map<String, Object>>> argumentError(ArgumentError ex) async {
    return ResponseBody.of(HttpStatus.BAD_REQUEST, {
      'error': 'invalid_argument',
      'message': ex.message.toString(),
    });
  }
}
```

`@ExceptionHandler` accepts a list of types using `ClassType<T>()` (or type names). A handler method receives the thrown exception as a parameter and returns a `ResponseBody` or any value the return value handlers understand.

### Scoping advice

```dart title="lib/advice_scoping.dart"
@RestControllerAdvice(
  basePackages: ['package:my_api/src/orders'],
)
class OrderExceptionHandler {}

@RestControllerAdvice(
  annotations: [ClassType<RestController>()],
  assignableTypes: [ClassType<OrderController>()],
)
class OrderControllerAdvice {}
```

- `basePackages` restricts advice to controllers in matching packages.
- `annotations` restricts to controllers carrying the listed annotations.
- `assignableTypes` restricts to controllers assignable to the listed types.

### Handling framework exceptions

Validation failures, binding errors, and conversion failures are routed through the same mechanism. Add handlers for validation exceptions to produce a field-level error payload:

```dart title="lib/api_exception_handler.dart"
@ExceptionHandler([ClassType<ConstraintViolationException>()])
Future<ResponseBody<Map<String, Object>>> validation(ConstraintViolationException ex) async {
  return ResponseBody.of(HttpStatus.UNPROCESSABLE_ENTITY, {
    'error': 'validation_failed',
    'violations': ex.report.getViolations().map((v) => v.getMessage()).toList(),
  });
}
```

If no advice matches, the built-in `RestExceptionResolver` produces the default error response for known HTTP exceptions, and unknown exceptions become `500 Internal Server Error` with the stack trace logged and hidden from the response body.

## View controllers and error pages

`@ControllerAdvice` (not `@RestControllerAdvice`) handles exceptions for view controllers and returns views or `PageView` templates:

```dart title="lib/page_exception_handler.dart"
@ControllerAdvice()
class PageExceptionHandler {
  @ExceptionHandler([ClassType<NotFoundException>()])
  PageView notFound(NotFoundException ex) {
    return PageView('errors/404')
      ..addAttribute('message', ex.message)
      ..setStatus(HttpStatus.NOT_FOUND);
  }
}
```

`HtmlExceptionResolver` renders HTML error pages from templates such as `errors/404`, `errors/500`, and the generic error views with status and request information.

## Custom exception resolvers

For cross-cutting error mapping outside controller advice, implement `ExceptionResolver` and register it as a pod. The `ExceptionResolverManager` orders resolvers and asks each in turn whether it `canResolve` and to `resolve` the exception:

```dart title="lib/domain_exception_resolver.dart"
@Service()
@Order(0)
class DomainExceptionResolver implements ExceptionResolver {
  @override
  bool canResolve(ServerHttpRequest request, ServerHttpResponse response, Object exception) =>
      exception is DomainRuleException;

  @override
  Future<void> resolve(ServerHttpRequest request, ServerHttpResponse response, Object exception) async {
    final ex = exception as DomainRuleException;
    response.setStatus(HttpStatus.CONFLICT);
    response.getHeaders().set(HttpHeaders.CONTENT_TYPE, MediaType.APPLICATION_JSON);
    response.getBody().writeString('{"error":"${ex.code}","message":"${ex.message}"}');
  }
}
```

## How a resolver is chosen

`ExceptionResolverManager` sorts resolvers by `@Order` and asks each one `canResolve(request, response, exception)`. The first `true` wins and its `resolve` method is awaited.

```dart title="lib/domain_exception_resolver.dart"
@Order(0)
bool canResolve(ServerHttpRequest request, ServerHttpResponse response, Object exception) =>
    exception is DomainRuleException;
```

Be specific in `canResolve`. A resolver that claims every exception swallows the framework's own error handling. Register with a low order only when you intend to run before the built-ins.

## Error response shape

A consistent error body makes clients easier to write and logs easier to search. A recommended shape:

```json title="error response"
{
  "error": "not_found",
  "message": "Article 42 not found",
  "requestId": "6f1c...",
  "timestamp": "2026-01-15T10:30:00Z"
}
```

Keep internal details out of production responses. Log the full exception and stack trace on the server, and include only a safe message and a correlation ID in the payload.

## Validation and binding errors

| Failure | Default status |
| --- | --- |
| Missing required query parameter or header | `400 Bad Request` |
| Invalid path variable or conversion failure | `400 Bad Request` |
| Malformed request body | `400 Bad Request` |
| Unsupported request `Content-Type` | `415 Unsupported Media Type` |
| Unacceptable response representation | `406 Not Acceptable` |
| Constraint validation failure | `400 Bad Request` (override with advice to use `422`) |
| Unhandled exception | `500 Internal Server Error` |

## Common mistakes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Advice never runs | Controller not matched by the advice selectors | Check `basePackages`, `annotations` and `assignableTypes` |
| `500` instead of `400` | The exception is raised before the handler, e.g. during binding | Handle the binding exception in advice |
| Stack trace in the response | Returning `ex.toString()` | Log the exception and return a code and a safe message |
| Every error becomes your shape | `canResolve` is too broad | Narrow it to your exception types |
| HTML endpoint returns JSON | `@RestControllerAdvice` applied to a view controller | Use `@ControllerAdvice` for view responses |
| Each endpoint has a different shape | Advice is scattered per controller | Centralize the mapping |

## Related documentation

- [Web overview](./overview.md)
- [Responses](./responses.md)
- [Controllers](./controllers.md)
- [Validation](../ecosystem/validation.md)
