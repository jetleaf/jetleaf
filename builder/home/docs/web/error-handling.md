---
title: Error handling
description: Handle exceptions consistently with HTTP exceptions, @RestControllerAdvice, @ExceptionHandler, and custom exception resolvers.
---

# Error handling

Jetleaf separates error handling from endpoint logic. Handlers throw typed exceptions; controller advice, exception resolvers, and built-in handlers convert them into consistent HTTP responses. For JSON APIs, `@RestControllerAdvice` plus `@ExceptionHandler` is the primary mechanism.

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

```dart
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

```dart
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

```dart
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

```dart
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

```dart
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

```dart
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

## Error response shape

A consistent error body makes clients easier to write and logs easier to search. A recommended shape:

```json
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

## Next steps

- [Validation](../ecosystem/validation.md)
- [Responses](./responses.md)
- [Middleware](./middleware.md)
