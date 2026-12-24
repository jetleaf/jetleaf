---
title: Testing security
description: Unit-test providers and expressions, bind a context in tests, and assert 401, 403 and 200 over HTTP.
---

# Testing security

Security code fails in two directions: it accepts something it should reject,
or it rejects something it should accept. A useful test suite asserts both
outcomes at each layer. This page is for developers writing those tests for a
Jetleaf application, from a single provider to a running HTTP server.

The package suites in `jetleaf_security` and `jetleaf_web_security` test
providers, expressions, interceptors and filters by constructing the objects
under test and driving them with synthetic invocation contexts and HTTP
request/response doubles. They do not boot a proxied application end to end.
Proxy generation and the full filter chain together are exercised by the
`jetleaf_web_security` example application, whose end-to-end test starts a real
server and sends real requests. Keep that split in mind when you decide what a
unit test proves.

## Testing providers

An `AuthenticationProvider` is a plain object with an `authenticate` method, so
you construct it with a real user store and a real encoder and call it directly.
Nothing needs a container.

```dart title="test/dao_authentication_provider_test.dart"
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';
import 'package:test/test.dart';

void main() {
  // A low cost keeps the test fast; production uses the default strength.
  final encoder = BCryptPasswordEncoder(strength: 4);

  final provider = DaoAuthenticationProvider(
    userDetailsService: InMemoryUserDetailsManager([
      SecurityUser(
        username: 'alice',
        password: encoder.encode('s3cret'),
        authorities: {SimpleGrantedAuthority('ROLE_USER')},
      ),
    ]),
    passwordEncoder: encoder,
  );

  test('valid credentials produce an authenticated token', () async {
    final result = await provider.authenticate(
      UsernamePasswordAuthenticationToken.unauthenticated(
        principal: 'alice',
        credentials: 's3cret',
      ),
    );

    expect(result.isAuthenticated(), isTrue);
    expect(result.obtainName(), 'alice');
    expect(
      result.obtainAuthorities().map((a) => a.obtainAuthority()),
      contains('ROLE_USER'),
    );
  });

  test('a wrong password is a BadCredentialsException', () async {
    await expectLater(
      provider.authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(
          principal: 'alice',
          credentials: 'wrong',
        ),
      ),
      throwsA(isA<BadCredentialsException>()),
    );
  });

  test('an unknown user is masked as bad credentials', () async {
    await expectLater(
      provider.authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(
          principal: 'nobody',
          credentials: 's3cret',
        ),
      ),
      throwsA(isA<BadCredentialsException>()),
    );
  });
}
```

Assert the failure type, not only that something threw. `BadCredentialsException`
and `UsernameNotFoundException` lead to different handling upstream, and
[Exception translation](../jetleaf-web-security/exception-translation.md)
depends on the distinction. The provider contract is described in
[Managers and providers](../jetleaf-security/managers-and-providers.md).

## Testing expressions

`SecurityExpressionParser` is the same evaluator the method interceptors and
URL rules use. Give it a `SecurityExpressionContext` and assert the boolean it
returns.

```dart title="test/security_expression_test.dart"
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:test/test.dart';

Authentication caller(String name, List<String> roles) =>
    UsernamePasswordAuthenticationToken.authenticated(
      principal: name,
      authorities: {
        for (final role in roles) SimpleGrantedAuthority(role),
      },
    );

void main() {
  const parser = SecurityExpressionParser();

  test('hasRole applies the ROLE_ prefix', () {
    final admin = SecurityExpressionContext(
      authentication: caller('admin', ['ROLE_ADMIN']),
    );
    final user = SecurityExpressionContext(
      authentication: caller('alice', ['ROLE_USER']),
    );

    expect(parser.evaluate("hasRole('ADMIN')", admin), isTrue);
    expect(parser.evaluate("hasRole('ADMIN')", user), isFalse);
  });

  test('argument comparisons read the bound arguments', () {
    final context = SecurityExpressionContext(
      authentication: caller('alice', ['ROLE_USER']),
      arguments: {'userId': 'alice'},
    );

    expect(parser.evaluate("#userId == authentication.name", context), isTrue);
    expect(parser.evaluate("#userId == 'bob'", context), isFalse);
  });

  test('a missing operand denies instead of matching null', () {
    final context = SecurityExpressionContext(
      authentication: caller('alice', ['ROLE_USER']),
    );

    expect(parser.evaluate('#missing == authentication.name', context), isFalse);
    expect(parser.evaluate('#missing == null', context), isFalse);
  });
}
```

The last test is the one worth keeping: unresolved operands never grant
access, so an expression cannot pass because both sides happened to be null.
The full grammar is in [The expression language](../jetleaf-security/expression-language.md).

## Binding a context in a unit test

Code that reads the current caller goes through `SecurityContextHolder`. Outside
a request there is no bound context, and `runWithContext` supplies one for the
duration of a callback. Bind it around the call, not around the whole test, so a
failure cannot leak an identity into the next one.

```dart title="lib/access_audit.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class AccessAudit {
  AccessAudit(this._users);

  final UserDetailsService _users;

  Future<String> describeCaller() async {
    final Authentication? authentication =
        SecurityContextHolder.obtainContext().authentication;

    if (authentication == null) {
      return 'anonymous';
    }

    final UserDetails user =
        await _users.loadUserByUsername(authentication.obtainName());

    return '${user.obtainUsername()} '
        '${authentication.obtainAuthorities().length} authorities';
  }
}
```

```dart title="test/access_audit_test.dart"
import 'package:jetleaf_security/core.dart';
import 'package:my_app/access_audit.dart';
import 'package:test/test.dart';

void main() {
  final audit = AccessAudit(InMemoryUserDetailsManager([
    SecurityUser(
      username: 'alice',
      password: '',
      authorities: {SimpleGrantedAuthority('ROLE_USER')},
    ),
  ]));

  test('reads the caller from the bound context', () async {
    final alice = UsernamePasswordAuthenticationToken.authenticated(
      principal: 'alice',
      authorities: {SimpleGrantedAuthority('ROLE_USER')},
    );

    final description = await SecurityContextHolder.runWithContext(
      () => audit.describeCaller(),
      SecurityContext(alice),
    );

    expect(description, 'alice 1 authorities');
  });

  test('reports anonymous when no context is bound', () async {
    expect(await audit.describeCaller(), 'anonymous');
  });
}
```

`AccessAudit` receives `UserDetailsService` through its constructor, so the test
can pass an in-memory implementation without a container. The holder supplies
only the identity; the pod still gets its collaborators normally. See
[Security context and SecurityContextHolder](../jetleaf-security/security-context.md)
for the zone rules.

## Testing method security

Method security is advice applied by a proxy around a pod. There are two honest
ways to test it: drive the interceptor yourself, or test the whole application
where the proxy exists. Calling an annotated method on a directly constructed
object tests neither.

### The proxy caveat

A guard runs in the generated wrapper, not inside your method. If a test
constructs `ReportService()` and calls `export('q1')` on it, the annotation is
inert. The same happens in production when one method on a
pod calls another method on `this`: the call never crosses the proxy boundary.
The proxy rules are covered in
[How method security is intercepted](../jetleaf-security/method-security-interception.md).
The package suite tests the interceptors with constructed `MethodInvocation`
objects; whether a given class is proxied at all is a build and application
concern.

### Manual invocation

`MethodSecurityInterceptor` is the facade for callers that drive the invocation
themselves. It evaluates the same authorization managers as the interceptor
pods, so a test through it exercises the real decision logic.

```dart title="lib/report_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

@Service()
class ReportService {
  const ReportService();

  @PreAuthorize("hasRole('ADMIN')")
  Future<String> export(String id) async => 'report:$id';
}
```

```dart title="test/report_service_test.dart"
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:my_app/report_service.dart';
import 'package:test/test.dart';

void main() {
  const service = ReportService();
  const interceptor = MethodSecurityInterceptor();

  Authentication token(String name, String role) =>
      UsernamePasswordAuthenticationToken.authenticated(
        principal: name,
        authorities: {SimpleGrantedAuthority(role)},
      );

  Future<String> exportAs(Authentication authentication, String id) =>
      SecurityContextHolder.runWithContext(
        () => interceptor.intercept<String>(
          annotations: const [PreAuthorize("hasRole('ADMIN')")],
          arguments: {'id': id},
          invocation: () => service.export(id),
        ),
        SecurityContext(authentication),
      );

  test('an admin passes', () async {
    expect(await exportAs(token('admin', 'ROLE_ADMIN'), 'q1'), 'report:q1');
  });

  test('a user is denied before the body runs', () async {
    await expectLater(
      exportAs(token('alice', 'ROLE_USER'), 'q1'),
      throwsA(isA<AccessDeniedException>()),
    );
  });

  test('a direct call bypasses the annotation', () async {
    expect(await service.export('q1'), 'report:q1');
  });
}
```

The last test documents the caveat instead of hiding it. If you need to prove
the annotation is enforced for a pod, assert it in an application test where the
caller receives the proxy. The annotation reference is
[Method security annotations](../jetleaf-security/method-security-annotations.md).

## HTTP integration tests

An HTTP test answers a different question from a unit test: which status does a
client see after the whole chain has run? Start the application on port `0` so
the operating system picks a free port, then read the bound URI from the
context.

The package filter tests use in-memory request and response doubles. The
example application starts a real server with a generated registry, and the
pattern below follows it.

### Test users and tokens

Declare the users the application authenticates, and one signing configuration
shared by the application and the test. If the test mints a token with a
different secret, issuer or audience than the verifier expects, every assertion
becomes a 401 for the wrong reason.

```dart title="lib/security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class SecurityConfig {
  static const String SIGNING_SECRET = 'integration-test-secret-key-32-bytes!';
  static const String ISSUER = 'https://test.example.com';
  static const String AUDIENCE = 'orders-api';

  @Pod()
  PasswordEncoder passwordEncoder() =>
      PasswordEncoderFactories.createDelegatingPasswordEncoder();

  @Pod()
  UserDetailsService userDetailsService(PasswordEncoder encoder) =>
      InMemoryUserDetailsManager([
        SecurityUser(
          username: 'alice',
          password: encoder.encode('password'),
          authorities: {SimpleGrantedAuthority('ROLE_USER')},
        ),
        SecurityUser(
          username: 'admin',
          password: encoder.encode('password'),
          authorities: {SimpleGrantedAuthority('ROLE_ADMIN')},
        ),
      ]);

  @Pod()
  JwtTokenProvider jwtTokenProvider() => JwtTokenProvider.hmac(
        secret: SIGNING_SECRET,
        issuer: ISSUER,
        audience: AUDIENCE,
      );

  @Pod()
  AuthenticationManager authenticationManager(
    UserDetailsService users,
    PasswordEncoder encoder,
    JwtTokenProvider jwt,
  ) =>
      ProviderManager([
        DaoAuthenticationProvider(
          userDetailsService: users,
          passwordEncoder: encoder,
        ),
        jwt,
      ]);

  @Pod()
  SecurityFilterChain apiChain(AuthenticationManager manager) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..csrf((csrf) => csrf.disable())
            ..sessionManagement(
              (session) => session.sessionCreationPolicy(
                SessionCreationPolicy.stateless,
              ),
            )
            ..authenticationManager(manager)
            ..exceptionHandling(
              (exceptions) => exceptions.authenticationEntryPoint(
                const BearerAuthenticationEntryPoint(),
              ),
            )
            ..authorizeHttpRequests((auth) {
              auth.requestMatcher('/api/admin/**').hasRole('ADMIN');
              auth.anyRequest().authenticated();
            }))
          .build();
}
```

The chain is an ordinary pod, so a test application can receive it from the
container and a unit test can build the same chain by hand. The DSL is covered in
[The HTTP security DSL](../jetleaf-web-security/http-security-dsl.md).

### Asserting 401 vs 403

401 means the request carried no accepted identity; 403 means it carried one
that was not allowed. The distinction comes from
[Exception translation](../jetleaf-web-security/exception-translation.md), and a
test that only asserts "not 200" cannot tell which branch ran.

```dart title="test/security_http_test.dart"
import 'dart:convert';
import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_web/context.dart';
import 'package:my_app/_jetleaf/test.dart' show registerTestGeneratedArtifacts;
import 'package:my_app/security_config.dart';
import 'package:my_app/orders_application.dart';
import 'package:test/test.dart';

void main() {
  late ConfigurableApplicationContext context;
  late Uri base;
  late HttpClient client;
  late JwtTokenProvider tokens;

  setUpAll(() async {
    final app = JetleafApplication(OrdersApplication())
      ..setBannerMode(BannerMode.OFF)
      ..setApplicationType(ApplicationType.WEB)
      ..setAotRegistrar(registerTestGeneratedArtifacts);

    context = (await app.create([
      '--server.host=127.0.0.1',
      '--server.port=0',
    ]))!;

    base = (context as ServerWebApplicationContext).getWebServer().getUri()!;
    client = HttpClient();
    tokens = JwtTokenProvider.hmac(
      secret: SecurityConfig.SIGNING_SECRET,
      issuer: SecurityConfig.ISSUER,
      audience: SecurityConfig.AUDIENCE,
    );
  });

  tearDownAll(() async {
    client.close();
    await context.close();
  });

  Future<int> get(String path, {String? token}) async {
    final request = await client.openUrl('GET', base.replace(path: path));
    if (token != null) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    final response = await request.close();
    await response.transform(utf8.decoder).join();
    return response.statusCode;
  }

  test('anonymous access to a protected route is 401', () async {
    expect(await get('/api/orders'), 401);
  });

  test('a signed-in user without the role is 403', () async {
    final token = tokens.generateAccessToken(
      subject: 'alice',
      roles: ['ROLE_USER'],
    );

    expect(await get('/api/admin/stats', token: token), 403);
  });

  test('an admin reaches the handler with 200', () async {
    final token = tokens.generateAccessToken(
      subject: 'admin',
      roles: ['ROLE_ADMIN'],
    );

    expect(await get('/api/admin/stats', token: token), 200);
  });
}
```

The application class and its routes are deliberately small:

```dart title="lib/orders_application.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/annotation.dart';
import 'package:jetleaf_web_security/annotation.dart';

@EnableWebSecurity()
@JetleafApplicationStarter()
class OrdersApplication {}

@RestController('/api')
class OrderController {
  const OrderController();

  @GetMapping(path: '/orders')
  Future<String> orders() async => 'orders';

  @GetMapping(path: '/admin/stats')
  Future<String> stats() async => 'stats';
}
```

For a non-test entry point the same starter boots with
`JetleafApplication.run(OrdersApplication(), args)`.

Close the context in `tearDownAll`, even when a test fails. A context owns
singletons, an event bus and the server socket, and `close()` is safe to call
twice.

### Fixed clocks

Anything that expires or refills reads a clock, and most security classes accept
one so a test can move time without waiting. `InMemorySaml2ReplayCache` is a
small example.

```dart title="test/saml_replay_cache_test.dart"
import 'package:jetleaf_security/authentication.dart';
import 'package:test/test.dart';

void main() {
  test('an entry expires when the clock reaches its expiry', () {
    var now = DateTime.utc(2026, 1, 1, 12);
    final cache = InMemorySaml2ReplayCache(clock: () => now);
    final expiresAt = now.add(const Duration(minutes: 5));

    cache.add('assertion-1', expiresAt);
    expect(cache.contains('assertion-1'), isTrue);

    now = expiresAt;
    expect(cache.contains('assertion-1'), isFalse);
  });
}
```

`RateLimitingFilter` takes the same `clock` supplier for token-bucket refill
tests, and `X509AuthenticationProvider` takes one for certificate validity
windows. Pass a closure over a mutable variable, advance it between assertions,
and the test stays deterministic.

## Test registry and jl build --test

A suite that boots a whole application needs the generated test registry: the
AOT artifacts that let the runtime construct your pods without mirrors. A pure
unit test that constructs its objects directly does not.

Generate the registry and run the suites:

```bash title="terminal"
jl build --test
dart test
```

`jl build --test` includes test declarations in the manifest, writes the test
cache under `.jetleaf/test/` and emits the registries under `lib/_jetleaf/test/`.
An application-booting suite imports the facade and hands it to the application:

```dart title="test/application_test.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:my_app/_jetleaf/test.dart' show registerTestGeneratedArtifacts;
import 'package:my_app/orders_application.dart';
import 'package:test/test.dart';

void main() {
  late ConfigurableApplicationContext context;

  setUpAll(() async {
    context = (await JetleafApplication.run(
      OrdersApplication(),
      const ['--server.port=0'],
      aotRegistrar: registerTestGeneratedArtifacts,
    ))!;
  });

  tearDownAll(() => context.close());

  test('the application starts with its pods', () {
    expect(context.isActive(), isTrue);
  });
}
```

Without that registrar, the runtime has no constructors for your pods and startup
fails before the first assertion. With it, the registry must match the sources:
after adding a class or member, rebuild before running the suite. `jl test`
wraps the same two steps, and it runs registry and non-registry suites in
separate passes so a missing import cannot be masked by another suite.

For the HTTP layer these tests drive, see
[The security filter chain](../jetleaf-web-security/filter-chain.md) and
[Authorization rules](../jetleaf-web-security/authorization-rules.md). For the
identity objects they assert on, see
[Users and authorities](../jetleaf-security/users-and-authorities.md).
