---
title: Error handling
description: Handle exceptions consistently with HTTP exceptions, @RestControllerAdvice, @ExceptionHandler, and custom exception resolvers.
---

# Error handling

Jetleaf separates error handling from endpoint logic. Handlers throw typed exceptions; controller advice, exception resolvers, and built-in handlers convert them into consistent HTTP responses. For JSON APIs, `@RestControllerAdvice` plus `@ExceptionHandler` is the primary mechanism.

## The error pipeline

An exception can come from argument resolution, type conversion, message conversion, the handler itself, or a return value handler. The dispatcher catches it and hands it to exception resolution.

Resolution is a single ordered chain of `ExceptionResolver` instances:

1. `RestExceptionResolver` and `HtmlExceptionResolver` are registered as resolvers, alongside any custom `ExceptionResolver` pods.
2. Each resolver decides whether it applies: the REST resolver handles REST handlers or a JSON response, the HTML resolver handles view handlers or an HTML response.
3. Inside `RestExceptionResolver`, `@RestControllerAdvice` classes are searched for an `@ExceptionHandler`/`@Catch` method whose declared types match the exception; then the built-in REST handler produces a default response. `HtmlExceptionResolver` does the same with `@ControllerAdvice`, then the registered `ErrorPages`.

The first resolver to return `true` wins. If nothing resolves the exception, the dispatcher rethrows it and the server logs it; the dispatcher does not write a generic `500` body at that point.

Advice is therefore not a separate stage before resolvers: it is consulted inside the two built-in resolvers. A custom resolver is for mapping that applies across many controllers or for exceptions raised where advice is not in scope.

## HTTP exceptions

`jetleaf_web` ships a family of exceptions that already carry an HTTP status:

| Exception | Default status |
| --- | --- |
| `BadRequestException` | `400 Bad Request` |
| `PathVariableException` | `400 Bad Request` |
| `HttpMessageNotReadableException` | `400 Bad Request` |
| `UnauthorizedException` | `401 Unauthorized` |
| `ForbiddenException` | `403 Forbidden` |
| `NotFoundException` | `404 Not Found` |
| `MethodNotAllowedException` | `405 Method Not Allowed` |
| `NotAcceptableException` | `406 Not Acceptable` |
| `RequestTimeoutException` | `408 Request Timeout` |
| `ConflictException` | `409 Conflict` |
| `PayloadTooLargeException` | `413 Payload Too Large` |
| `UnsupportedMediaTypeException` | `415 Unsupported Media Type` |
| `TooManyRequestsException` | `429 Too Many Requests` |
| `InternalServerErrorException` | `500 Internal Server Error` |
| `HttpMediaTypeNotSupportedException` | `500 Internal Server Error` |
| `MultipartException` (and `MaxUploadSize*`) | `500 Internal Server Error` |
| `BadGatewayException` | `502 Bad Gateway` |
| `ServiceUnavailableException` | `503 Service Unavailable` |
| `GatewayTimeoutException` | `504 Gateway Timeout` |
| `HttpException` | Any status via `statusCode` |

A status is a default, not a guarantee: a handler or advice may set another one.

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

Note the gap: `HttpMediaTypeNotSupportedException` (thrown when no converter can read a request body) defaults to `500`, not `415`. `UnsupportedMediaTypeException` is the 415 exception, but the framework does not throw it on its own. Map what you need in advice.

## Controller advice

`@RestControllerAdvice` declares a class whose `@ExceptionHandler` methods apply to REST controllers. Without selector attributes, advice applies globally within its controller kind: REST advice advises only `@RestController` classes, and `@ControllerAdvice` advises only `@Controller` and `@WebView` classes.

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

`@ExceptionHandler` takes a single `Object`: a type, a `ClassType<T>()`, an iterable of them, or `null` to infer the type from the handler method's parameter. A handler method receives the thrown exception as a parameter and returns a `ResponseBody` or any value the return value handlers understand.

`@ExceptionHandler` methods are discovered on advice classes only, not on ordinary controllers. Put them in a `@ControllerAdvice` or `@RestControllerAdvice` class.

`@Catch` is an alternative with the same value forms:

```dart
@Catch([ClassType<DomainRuleException>()])
ResponseBody<Object> domain(DomainRuleException ex) => ResponseBody.of(
  HttpStatus.CONFLICT,
  {'error': ex.code, 'message': ex.message},
);
```

It is scanned on methods; a class-level `@Catch` is declared but not honored by the advice pipeline.

### Scoping advice

```dart title="lib/advice_scoping.dart"
@RestControllerAdvice(basePackages: ['my_api.orders'])
class OrderExceptionHandler {}

@RestControllerAdvice(
  annotations: [ClassType<RestController>()],
  assignableTypes: [ClassType<OrderController>()],
)
class OrderControllerAdvice {}
```

- `assignableTypes` restricts advice to controllers assignable to the listed types.
- `basePackages` compares the controller's package name exactly; it is not a prefix match, so list the exact package.
- `annotations` restricts advice to controllers carrying one of the listed annotations.

The selectors are prioritized, not combined: `assignableTypes` is checked first, `basePackages` only when it is empty, and `annotations` only when both are empty.

Advice is resolved after routing. A routing failure such as 404 or 405 has no controller, so it always uses the default advice.

### Handling framework exceptions

Validation failures, binding errors, and conversion failures are not all `HttpException`s. `InvalidArgumentException` (missing query/header/cookie/session/attribute, conversion failure) and `ConstraintViolationException` are plain runtime exceptions and become `500` unless you handle them. Add advice for the ones you care about:

```dart title="lib/api_exception_handler.dart"
@ExceptionHandler([ClassType<ConstraintViolationException>()])
Future<ResponseBody<Map<String, Object>>> validation(ConstraintViolationException ex) async {
  return ResponseBody.of(HttpStatus.UNPROCESSABLE_ENTITY, {
    'error': 'validation_failed',
    'violations': ex.report.getViolations().map((v) => v.getMessage()).toList(),
  });
}

@ExceptionHandler([ClassType<InvalidArgumentException>()])
Future<ResponseBody<Map<String, Object>>> invalidArgument(InvalidArgumentException ex) async {
  return ResponseBody.of(HttpStatus.BAD_REQUEST, {
    'error': 'invalid_argument',
    'message': ex.message,
  });
}
```

If no advice matches, the built-in `RestExceptionResolver` produces the default error response for the HTTP exception, and non-HTTP exceptions are wrapped into a `500 Internal Server Error`.

## View controllers and error pages

`@ControllerAdvice` (not `@RestControllerAdvice`) handles exceptions for view controllers and returns views or `PageView` templates:

```dart title="lib/page_exception_handler.dart"
@ControllerAdvice()
class PageExceptionHandler {
  @ExceptionHandler([ClassType<NotFoundException>()])
  PageView notFound(NotFoundException ex) {
    return PageView('error/404')
      ..addAttribute('message', ex.message)
      ..setStatus(HttpStatus.NOT_FOUND);
  }
}
```

`HtmlExceptionResolver` renders an HTML error page when nothing else handled the exception. It looks up an `ErrorPage` by status, and falls back to `ErrorPage.ERROR_INTERNAL_SERVER_PAGE`. The framework's default template names are `error/{code}` (singular), with bundled pages under `jetleaf_web/resources/error_pages/{code}.html` and `resources/errors/error-{code}.html`.

No error pages are registered by default, so an unhandled HTML exception usually renders the 500 page. Register your own with `ErrorPageRegistrar`; see [Views and templates](./views-and-templates.md#error-pages).

Because content negotiation defaults to JSON, the REST resolver normally runs even for view controllers. HTML error pages are reached when the response is already `text/html` or the handler declares `@Produces([MediaType.TEXT_HTML])`.

## Custom exception resolvers

For cross-cutting error mapping outside controller advice, implement `ExceptionResolver` and register it as a pod:

```dart title="lib/domain_exception_resolver.dart"
@Service()
class DomainExceptionResolver implements ExceptionResolver, Ordered {
  @override
  int getOrder() => 0;

  @override
  List<MediaType> getSupportedMediaTypes() => [MediaType.APPLICATION_JSON];

  @override
  Future<bool> resolve(
    ServerHttpRequest request,
    ServerHttpResponse response,
    HandlerMethod? handler,
    Object ex,
    StackTrace st,
  ) async {
    if (ex is! DomainRuleException) {
      return false;
    }

    response.setStatus(HttpStatus.CONFLICT);
    response.getHeaders().setContentType(MediaType.APPLICATION_JSON);
    await response.getBody().writeString('{"error":"${ex.code}","message":"${ex.message}"}');
    return true;
  }
}
```

## How a resolver is chosen

`ExceptionResolverManager` sorts resolvers with `AnnotationAwareOrderComparator` and asks each one in turn. The contract is `List<MediaType> getSupportedMediaTypes()` and `Future<bool> resolve(request, response, handler, exception, stackTrace)`. The first resolver that returns `true` wins.

Ordering has two quirks worth knowing:

- Grouping happens before numeric sorting: `PriorityOrdered`, then `Ordered`, then plain classes with `@Order`. A class with only `@Order` sorts after every `Ordered` resolver.
- `Ordered.HIGHEST_PRECEDENCE` is the largest positive int, and sorting is ascending, so the built-in resolvers (which declare it) run last. Use a low order value, or implement `Ordered`, to run before them.

Be specific in your resolver. A resolver that claims every exception swallows the framework's own error handling.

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

| Failure | Exception | Default status |
| --- | --- | --- |
| Missing required query parameter, header, cookie, session or request attribute | `InvalidArgumentException` | `500` |
| Missing path variable | `PathVariableException` | `400` |
| Conversion failure | `InvalidArgumentException` | `500` |
| Malformed request body | `HttpMessageNotReadableException` | `400` |
| Unsupported request `Content-Type` | `HttpMediaTypeNotSupportedException` | `500` |
| Constraint validation failure | `ConstraintViolationException` | `500` |
| Missing required multipart part | `MultipartException` | `500` |
| Unhandled exception | wrapped as `HttpException` | `500` |

Override them with advice when a `400`, `415` or `422` is the right answer for your API.

## Common mistakes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Advice never runs | Controller not matched by the advice selectors | Check `basePackages`, `annotations` and `assignableTypes` |
| `500` instead of `400` | The exception is not an `HttpException` | Handle it in advice |
| Stack trace in the response | Returning `ex.toString()` | Log the exception and return a code and a safe message |
| Every error becomes your shape | The resolver claims everything | Narrow it to your exception types |
| HTML endpoint returns JSON | REST resolution wins by default | Declare `@Produces([MediaType.TEXT_HTML])` or set the response type |
| Each endpoint has a different shape | Advice is scattered per controller | Centralize the mapping |
