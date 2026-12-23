---
title: Test an HTTP endpoint end to end
description: Boot the real application on an ephemeral port and assert status, headers and bodies over a socket.
---

# Test an HTTP endpoint end to end

You have a controller that returns JSON, accepts a body, reads query parameters, headers and cookies, and maps an exception to a 400. A hand-written stub would skip the router, the argument resolvers, the message converters and the exception resolvers, so the test would not exercise the code that actually breaks. This recipe boots the real application on an operating-system-assigned port and drives it with `dart:io`'s `HttpClient`.

**The problem.** You need to assert the status code, headers and body that a controller really produces, through the same dispatch pipeline the application uses in production.

**What you need.** `jetleaf`, `jetleaf_web`, `test`, and a project whose test registry can be built by `jl test`. The examples below assume the package is named `greeting_api`.

## The application under test

All the examples on this page build on one small application. It has a configuration class with a `@Pod` method, a service injected into a controller, a REST controller with five endpoints, and an advice class that turns an exception into a 400.

```dart title="lib/greeting_api.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

/// Formats a greeting. Created by [AppConfiguration].
class GreetingFormatter {
  const GreetingFormatter();

  String format(String name) => 'Hello, $name';
}

/// Declares pods that are not components themselves.
@Configuration()
class AppConfiguration {
  @Pod()
  GreetingFormatter greetingFormatter() => const GreetingFormatter();
}

/// Injected into [GreetingController].
@Service()
class GreetingService {
  final GreetingFormatter _formatter;

  GreetingService(this._formatter);

  String greet(String name) => _formatter.format(name);
}

/// Thrown when a path variable cannot be parsed.
class InvalidItemIdException implements Exception {
  final String value;

  const InvalidItemIdException(this.value);
}

/// Maps [InvalidItemIdException] to a 400 response.
@RestControllerAdvice()
class ApiExceptionHandler {
  @ExceptionHandler([ClassType<InvalidItemIdException>()])
  ResponseBody<Map<String, Object?>> invalidItemId(InvalidItemIdException ex) {
    return ResponseBody.of(HttpStatus.BAD_REQUEST, {
      'error': 'invalid_item_id',
      'value': ex.value,
    });
  }
}

/// Exposes the HTTP API.
@RestController('/api')
@Produces([MediaType.APPLICATION_JSON])
class GreetingController {
  final GreetingService _greetingService;

  const GreetingController(this._greetingService);

  @GetMapping(path: '/hello/{name}')
  ResponseBody<Map<String, Object?>> hello(
    @PathVariable(value: 'name') String name,
  ) =>
      ResponseBody.ok({'message': _greetingService.greet(name)});

  @PostMapping(path: '/greetings')
  ResponseBody<Map<String, Object?>> create(
    @RequestBody() Map<String, Object?> body,
  ) =>
      ResponseBody.of(HttpStatus.CREATED, {'echo': body});

  @GetMapping(path: '/search')
  ResponseBody<Map<String, Object?>> search(
    @RequestParam(value: 'q') String query,
    @RequestParam(value: 'page', required: false, defaultValue: '1') int page,
    @RequestHeader(value: 'X-Client', required: false) String? client,
    @CookieValue(value: 'session', required: false) String? session,
  ) =>
      ResponseBody.ok({
        'q': query,
        'page': page,
        'client': client,
        'session': session,
      });

  @PostMapping(path: '/login')
  ResponseBody<Map<String, Object?>> login(
    @RequestBody() Map<String, Object?> form,
  ) =>
      ResponseBody.ok({'user': form['user'], 'role': form['role']});

  @GetMapping(path: '/items/{id}')
  ResponseBody<Map<String, Object?>> item(
    @PathVariable(value: 'id') String id,
  ) {
    final parsed = int.tryParse(id);
    if (parsed == null) {
      throw InvalidItemIdException(id);
    }
    return ResponseBody.ok({'id': parsed});
  }
}

/// Marks the root application and enables component scanning.
@JetleafApplicationStarter()
class GreetingApplication {}
```

The entry point calls `JetleafApplication.run`, which constructs a `JetleafApplication`, passes the arguments to `create`, and returns the application context.

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:greeting_api/greeting_api.dart';

@JetleafEntry()
void main(List<String> args) async {
  await JetleafApplication.run(GreetingApplication(), args);
}
```

`run(Object primarySource, List<String> args, {RuntimeScannerConfiguration? scanConfiguration, AotRegistrar? aotRegistrar})` is the convenience form. It returns `Future<ConfigurableApplicationContext?>`, nullable because context creation can fail. When you need to set application options before booting, construct `JetleafApplication` yourself, call setters such as `setApplicationType` or `setAotRegistrar`, and await `create(args)`.

## Boot the application on an ephemeral port

The test boots `GreetingApplication` with `--server.port=0`, reads the bound URI from the server, and drives it with an `HttpClient`.

```dart title="test/greeting_http_test.dart"
import 'dart:convert';
import 'dart:io';

import 'package:greeting_api/greeting_api.dart';
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:test/test.dart';

@JetleafTest()
void main() {
  late ConfigurableApplicationContext context;
  late WebServer server;
  late Uri base;
  late HttpClient client;

  setUp(() async {
    context = (await JetleafApplication.run(
      GreetingApplication(),
      ['--server.port=0'],
    ))!;
    addTearDown(() => context.close());

    server = (context as ServerWebApplicationContext).getWebServer();
    base = server.getUri()!;

    client = HttpClient();
    addTearDown(() => client.close(force: true));
  });

  Future<String> bodyOf(HttpClientResponse response) =>
      response.transform(utf8.decoder).join();

  test('binds an ephemeral port and exposes it through getUri', () {
    expect(server.getPort(), 0);
    expect(server.getUri(), isNotNull);
    expect(server.getUri()!.port, isNot(0));
    expect(server.getUri()!.host, 'localhost');
  });
}
```

Teardowns run in reverse registration order. The context teardown is registered first and the client teardown second, so the client closes before the context stops the server. Keep that order: a client that is still sending while `HttpServer.close(force: true)` runs loses its connection.

## The server API you can rely on

`ServerWebApplicationContext.getWebServer()` returns the `WebServer` created during setup. The interface comes from `packages/jetleaf_web/lib/src/web/web.dart` and the implementation is `IoWebServer`.

| Member | Declared on | Behavior after boot |
| --- | --- | --- |
| `getUri()` | `WebServer` | The bound endpoint, such as `http://localhost:52341`. `null` before `start()` and after `stop()`. |
| `getPort()` | `WebServer` | The configured port. It is `0` when you passed `--server.port=0`, not the port the OS assigned. |
| `getAddress()` | `WebServer` | The bound `InternetAddress` after `start()`, or the address set with `setAddress` before. `null` before start when neither exists. |
| `isRunning()` | `SmartLifecycle` | `true` while the underlying `HttpServer` is bound. |
| `isAutoStartup()` | `SmartLifecycle` | `true`. |
| `getPhase()` | `SmartLifecycle` | `0`. |
| `start()` | `SmartLifecycle` | Binds the socket. Throws `WebServerException` if the server is already running. |
| `stop([Runnable?])` | `SmartLifecycle` | Closes the `HttpServer` with `force: true`, clears it and marks the server stopped. |
| `SERVER_PORT_PROPERTY_NAME` | `WebServer` | `'server.port'`. |
| `SERVER_HOST_PROPERTY_NAME` | `WebServer` | `'server.host'`. |
| `SERVER_PORT` | `WebServer` | The default port, `8080`. |
| `SERVER_HOST` | `WebServer` | The default host, `'localhost'`. |
| `getWebServer()` | `ServerWebApplicationContext` | The cached server, or a thrown `WebServerException` when none was created. |

`IoWebServer` also implements `ConfigurableWebServer`, which adds `setPort` and `setAddress`. Those are for configuration before `start()`, not for a running test server.

## Why getUri() is the only reliable source of the port

`IoWebServerFactory.setEnvironment` reads `server.host` and `server.port` from the environment and stores them in `_host` and `_port`, defaulting to `localhost` and `8080`. `IoWebServer.start()` then calls `HttpServer.bind(_host, _port)`. With port `0`, the operating system chooses a free port and only the returned `HttpServer` knows it.

- `getPort()` returns `_port`, the configured value. With `--server.port=0` that is `0`.
- `getAddress()` returns the bound address, which identifies the interface but carries no port.
- `getUri()` reads `HttpServer.address` and `HttpServer.port`, combines them with the scheme, and returns the real endpoint. It returns `null` while `_httpServer` is `null`, which is why the `!` after it is safe only after boot.

| Call after boot | Value with `--server.port=0` |
| --- | --- |
| `server.getPort()` | `0` |
| `server.getAddress()` | The bound `InternetAddress`, for example `127.0.0.1` |
| `server.getUri()` | `http://localhost:52341` |

The URI host is `localhost` whenever the bound address is loopback, even if you bound an explicit loopback IP. For a non-loopback bind, such as `server.host=0.0.0.0`, `getUri()` uses the bound address text, and IPv6 addresses are wrapped in brackets.

:::caution
Do not resolve the server with `context.get<WebServer>(Class<WebServer>())`. `ServerWebApplicationContext.createWebServer` obtains a `ServerContext` and a `WebServerFactory` from the pod factory, creates the server, and stores it in a private field. The server itself is never registered as a pod, so the pod lookup finds nothing. `getWebServer()` is the accessor.
:::

## Assert a JSON GET with a path variable

```dart title="test/greeting_http_test.dart (continued)"
test('returns JSON for a GET with a path variable', () async {
  final request = await client.getUrl(base.resolve('/api/hello/Ada'));
  request.headers.set(HttpHeaders.acceptHeader, 'application/json');

  final response = await request.close();
  final body = await bodyOf(response);

  expect(response.statusCode, 200);
  expect(response.headers.contentType?.mimeType, 'application/json');
  expect(jsonDecode(body), {'message': 'Hello, Ada'});
});
```

The route is the class path `/api` joined with the method path `/hello/{name}`. `PathVariableResolver` reads `{name}` from the matched pattern and converts it to the declared `String`. `ResponseBody.ok` produces a 200, and the JSON converter writes the map.

## Post a JSON body and assert 201

```dart title="test/greeting_http_test.dart (continued)"
test('accepts a JSON body and returns 201', () async {
  final request = await client.postUrl(base.resolve('/api/greetings'));
  request.headers.contentType = ContentType.json;
  request.write(jsonEncode({'title': 'first'}));

  final response = await request.close();
  final body = await bodyOf(response);

  expect(response.statusCode, 201);
  expect(jsonDecode(body), {
    'echo': {'title': 'first'},
  });
});
```

`RequestBodyResolver` asks the converter registry for a converter that can read the parameter type with the request's `Content-Type`. The JSON converter reads the stream into the `Map`, and `ResponseBody.of(HttpStatus.CREATED, ...)` sets 201 before the map is serialized.

## Read query parameters, headers and cookies

```dart title="test/greeting_http_test.dart (continued)"
test('reads query parameters, headers and cookies', () async {
  final request = await client.getUrl(
    base.resolve('/api/search?q=dart&page=2'),
  );
  request.headers.set('X-Client', 'integration-test');
  request.headers.set(HttpHeaders.cookieHeader, 'session=abc123');

  final response = await request.close();
  final body = await bodyOf(response);

  expect(response.statusCode, 200);
  expect(jsonDecode(body), {
    'q': 'dart',
    'page': 2,
    'client': 'integration-test',
    'session': 'abc123',
  });
});
```

Each annotated parameter has a resolver linked by `@ResolvedBy`:

| Annotation | Resolver | Reads from |
| --- | --- | --- |
| `@PathVariable` | `PathVariableResolver` | URI template variables |
| `@RequestParam` | `RequestParamResolver` | Query string and form parameters |
| `@RequestHeader` | `RequestHeaderResolver` | Request headers |
| `@CookieValue` | `CookieValueResolver` | Request cookies |
| `@RequestBody` | `RequestBodyResolver` | Body through an `HttpMessageConverter` |

`page` is declared `int`, so the conversion service parses the string `2`. `required: false` allows a missing header or cookie to arrive as `null`, and `defaultValue` supplies a fallback when the value is absent.

## Assert a 404 and a handled 400

```dart title="test/greeting_http_test.dart (continued)"
test('returns 404 for an unknown route', () async {
  final response = await (await client.getUrl(
    base.resolve('/api/unknown'),
  )).close();

  expect(response.statusCode, 404);
  expect(await bodyOf(response), isEmpty);
});

test('returns 400 from the advice for a bad path variable', () async {
  final response = await (await client.getUrl(
    base.resolve('/api/items/twelve'),
  )).close();
  final body = await bodyOf(response);

  expect(response.statusCode, 400);
  expect(jsonDecode(body), {'error': 'invalid_item_id', 'value': 'twelve'});
});
```

When no handler matches, the dispatcher throws `NotFoundException`. The built-in REST exception handler maps it to `ResponseBody.notFound()`, which is a 404 with no body. Because routing failed before a controller was selected, the default advice handles it, not advice scoped to a controller.

For `/api/items/twelve`, the route matches and the controller throws `InvalidItemIdException`. The REST exception resolver consults `ApiExceptionHandler`, `MethodExceptionAdviser` matches the exception class, and the returned `ResponseBody` carries the 400 and the JSON body.

`@ExceptionHandler` methods are discovered on advice classes, not on ordinary controllers. Put them in a `@RestControllerAdvice` or `@ControllerAdvice` class. `@ResponseStatus` on a method or class supplies a default status, but an explicit `ResponseBody.status` wins because the return value handler applies the body status to the response.

## Post form data

```dart title="test/greeting_http_test.dart (continued)"
test('reads a form-encoded body', () async {
  final request = await client.postUrl(base.resolve('/api/login'));
  request.headers.contentType = ContentType(
    'application',
    'x-www-form-urlencoded',
  );
  request.write('user=ada&role=admin');

  final response = await request.close();
  final body = await bodyOf(response);

  expect(response.statusCode, 200);
  expect(jsonDecode(body), {'user': 'ada', 'role': 'admin'});
});
```

Form content is resolved before dispatch, and the form converter can still read the retained bytes for `@RequestBody`. The parsed fields are also available as request parameters, so `@RequestParam` can read the same values.

## Configuration in tests

Pass per-run values as command-line arguments. They have the highest precedence and need no file changes.

| Argument | Effect |
| --- | --- |
| `--server.port=0` | Bind an ephemeral port. |
| `--server.host=127.0.0.1` | Bind an explicit interface. |
| `--jetleaf.profiles.active=test` | Activate the `test` profile. |
| `--jetleaf.web.csrf.enabled=false` | Explicitly disable CSRF when a profile turned it on. |

Precedence is command line, then environment variables, then profile files, then the base file. See [Configuration for deployment](../../deployment/configuration.md) for the full ordering.

Keep `server.port` out of the test configuration file. A fixed value there exists only to be overridden, and if the argument is ever dropped the suite starts colliding with other runs. Passing `0` from the test makes the intent local and visible.

Profiles are useful for swapping real dependencies, but they also change what boots. Set `--jetleaf.profiles.active=test` when a `@Profile(['test'])` pod should replace a production one, and make sure the test profile does not enable CSRF or another filter that rejects the requests you send. `CsrfFilter` treats `jetleaf.web.csrf.enabled` as enabled only when the value is exactly `true`; an unset property means the filter passes requests through.

To keep tests isolated:

- Boot one context per test in `setUp`, and close it in teardown. This also removes the context from the global shutdown hook.
- Use port `0`, never a fixed port.
- Create a fresh `HttpClient` per test and close it with `force: true`.
- Do not share mutable singletons between tests. A `@Service` is a singleton inside one context, so state leaks across requests in the same context.
- Prefer one request per test, and assert on the response rather than on server logs.

If you cannot use `jl test`, the runtime does not materialize annotation metadata on its own. Either import `package:greeting_api/_jetleaf/test/registry.g.dart` and call `registerTestGeneratedArtifacts()` before the tests, or pass the generated registrar to `JetleafApplication.run(..., aotRegistrar: registerGeneratedArtifacts)`. The [unit test recipe](./unit-tests.md) covers both forms. When you construct `JetleafApplication` directly, `setApplicationType(ApplicationType.WEB)` forces the web context if detection cannot see the web classes, and `setAotRegistrar` installs the registrar.

`JetleafApplication.exit(context, [])` is an alternative teardown: it collects exit codes, publishes an exit event when the code is non-zero, closes the context, and returns the code. `context.close()` is the direct form that a test usually wants.

## What runs on each request

Booting the whole application rather than a stub means the following pipeline is exercised:

1. **Filters.** The request enters the filter chain first. CORS applies cross-origin rules, and CSRF validates state-changing requests when it is enabled.
2. **Routing.** `RouteRegistryHandlerMapping` matches the method and path pattern, or the dispatcher throws `NotFoundException`. The handler cache keys on method plus pattern, so repeated tests reuse the same match.
3. **Handler selection and interceptors.** The dispatcher selects a compatible adapter such as `AnnotatedHandlerAdapter` and runs `HandlerInterceptor.preHandle` before the handler is invoked.
4. **Argument resolvers.** Each parameter is resolved by the resolver registered for its annotation: path variables, query and form parameters, headers, cookies, and the body.
5. **Message converters.** The request body is read by the first converter that can handle the parameter type and `Content-Type`.
6. **Content negotiation.** `DefaultContentNegotiationResolver` picks a response type from `@Produces` when present, otherwise from the handler's supported media types, filtered by the `Accept` header, and falls back to `application/json`. It writes the chosen `Content-Type` with a charset.
7. **Return value handlers.** `ResponseBodyReturnValueHandler` sets the response status from the body, copies any body headers, resolves a writable converter, and serializes. Plain objects, strings and `void` have their own handlers.
8. **Exception resolvers.** If anything above throws, the ordered `ExceptionResolver` chain runs. The REST resolver consults `@RestControllerAdvice` and then the built-in REST exception handler. A routing failure has no controller, so it uses the default advice.
9. **Shutdown.** Closing the context calls `ServerWebApplicationContext.doClose`, which calls `IoWebServer.stop()`, which runs `HttpServer.close(force: true)`.

## Caveats and workarounds

- **No in-flight draining.** `stop()` forces the socket closed. Read every response to completion before the test ends, and let the client request finish before teardown. For a long request, set a test timeout and await it explicitly.
- **Real sockets, not an in-memory harness.** There is no `MockMvc`-style public API. The framework's own web tests define local stub requests and responses and call the dispatcher directly, but those helpers live under `packages/jetleaf_web/test` and are not exported. End-to-end tests over a socket are the supported path.
- **The generated test registry is required.** Annotation metadata for controllers, advice and parameters comes from the AOT registry. `jl test` builds it before running. Plain `dart test` fails to materialize annotations unless you register it yourself.
- **Parallel suites.** Port `0` removes the usual "address already in use" failure, but each suite still needs its own context closed promptly. Do not assume a previous suite shut down.
- **Timeouts.** Booting a context is slower than a unit test. `@JetleafTest(timeoutSeconds: 120)` raises the runner's bound, and a per-test `timeout:` covers a slow request.
- **Client cleanup.** `HttpClient.close(force: true)` aborts open connections. If you close it before reading a response, the test fails with a socket error rather than an assertion.
- **ResponseBody is JSON-oriented.** `ResponseBodyReturnValueHandler.getSupportedMediaTypes` returns `application/json` and `application/vnd.api+json`. A `@Produces` value that no converter can write for the returned value raises `HttpMediaTypeNotSupportedException`. Use a `String` return for plain text, or a view for HTML.
- **What is not provided.** There is no exported in-memory web environment, no request builder, and no automatic server teardown outside the context lifecycle. The `WebServer` is not a pod, so only `getWebServer()` on the `ServerWebApplicationContext` reaches it.

For the plain container-style test, see [Unit-test a service with the application context](./unit-tests.md). For the request pipeline, see [Web overview](../../web/overview.md) and [Controllers](../../web/controllers.md). For exception mapping, see [Error handling](../../web/error-handling.md). For the commands that build the test registry, see the [jl CLI](../../getting-started/cli.md).
