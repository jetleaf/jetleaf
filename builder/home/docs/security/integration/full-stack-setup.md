---
title: Putting it together: a secured application
description: A complete web application with an API chain, a browser chain, database users and token authentication.
---

# Putting it together: a secured application

This page assembles one application that serves a JSON API and a browser from
the same container. It keeps accounts in a database, issues bearer tokens for the
API, and uses a session for the browser. It is for developers who already know
the individual pieces and want to see them wired together.

The application has three security chains. Each chain owns one kind of request,
and the order of the chains decides which one runs.

## Dependencies

The application depends on the bootstrap, the web layer, the data stack for the
account table, and both security packages.

```yaml title="pubspec.yaml"
name: secured_reports
description: Reports application with API and browser security.
publish_to: none

environment:
  sdk: ^3.9.0

dependencies:
  jetleaf: ^2.1.2
  jetleaf_core: ^2.1.0
  jetleaf_web: ^2.1.2
  jetleaf_data: ^2.4.0
  jetleaf_data_sql: ^1.0.0
  jetleaf_data_sqlite_driver: ^1.0.0
  jetleaf_security: ^1.0.3
  jetleaf_web_security: ^1.0.0

dev_dependencies:
  jetleaf_tools: ^1.1.3
  test: ^1.29.0
```

`jetleaf_security` supplies identity, password hashing and JWT. It does not
depend on `jetleaf_web`; `jetleaf_web_security` adds the filter chains on top of
both. `jetleaf_tools` is a development dependency because `jl build` generates
the repository implementation and the proxies.

## Entry point

The starter class is the only object you construct. The container reads its
annotations, discovers the configuration classes, controllers and services under
`lib/`, and starts the web server.

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@EnableWebSecurity()
@JetleafApplicationStarter()
class SecuredReportsApplication {}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    SecuredReportsApplication(),
    args,
  );
  if (context != null) {
    print('Started: ${context.getDisplayName()}');
  }
}
```

`@EnableWebSecurity()` marks the application as web-security enabled. The
infrastructure and the overridable defaults come from
`WebSecurityAutoConfiguration`, and a chain you register as a pod replaces the
auto-configured default. `JetleafApplication.run` returns the
`ApplicationContext`, or `null` when the application exits during startup.

## Security configuration

Every `SecurityFilterChain` is a pod. `FilterChainProxy` collects them, sorts
them by `order`, and runs the first chain whose matcher accepts the request. A
request that matches no chain is denied. A lower order is considered first, and
at the same order a chain with an explicit matcher sorts before a fallback chain.

| Chain | Matcher | Order | Session policy | CSRF | Credential |
| --- | --- | --- | --- | --- | --- |
| Public | `/public/**` | -2 | `stateless` | Disabled | None |
| API | `/api/**` | 0 | `stateless` | Disabled | Bearer token |
| Browser | Every request | 1 | `ifRequired` | Enabled | Form login and session |

The browser chain is the fallback. The API chain still wins for `/api/**`
because order 0 is considered before order 1. The public chain wins for
`/public/**` because it has the lowest order.

### Public chain

The public chain serves assets and health pages. It reads no credential, creates
no session, and permits every request it matches.

```dart title="lib/security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class PublicSecurityConfig {
  @Pod()
  SecurityFilterChain publicChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/public/**'))
        ..order(-2)
        ..csrf((csrf) => csrf.disable())
        ..sessionManagement((session) => session
            .sessionCreationPolicy(SessionCreationPolicy.stateless))
        ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
      .build();
}
```

`stateless` installs `NullSecurityContextRepository`, so the chain neither reads
nor writes a session even when the request carries a session cookie. The
authorization filter is still the last filter in the chain, but its only rule is
`permitAll()`, so it admits every matched request.

### API chain

The API chain is stateless and authenticates bearer tokens. It also needs the
password provider because the login endpoint lives under `/api/auth`.

```dart title="lib/security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class ApiSecurityConfig {
  @Pod()
  JwtTokenProvider jwtTokenProvider() => JwtTokenProvider.hmac(
        secret: Env<String>('JWT_SECRET').value(),
        issuer: 'https://auth.example.com',
        audience: 'reports-api',
      );

  @Pod()
  PasswordEncoder passwordEncoder() =>
      PasswordEncoderFactories.createDelegatingPasswordEncoder();

  @Pod()
  DaoAuthenticationProvider daoAuthenticationProvider(
    UserDetailsService users,
    PasswordEncoder encoder,
  ) =>
      DaoAuthenticationProvider(
        userDetailsService: users,
        passwordEncoder: encoder,
      );

  @Pod()
  AuthenticationManager authenticationManager(
    DaoAuthenticationProvider provider,
  ) =>
      ProviderManager([provider]);

  @Pod()
  SecurityFilterChain apiChain(JwtTokenProvider jwt) => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..order(0)
        ..csrf((csrf) => csrf.disable())
        ..sessionManagement((session) => session
            .sessionCreationPolicy(SessionCreationPolicy.stateless))
        ..oauth2ResourceServer((rs) => rs.jwtTokenProvider(jwt))
        ..exceptionHandling((exceptions) {
          exceptions.authenticationEntryPoint(
            const BearerAuthenticationEntryPoint(realm: 'reports-api'),
          );
          exceptions.accessDeniedHandler(const JsonAccessDeniedHandler());
        })
        ..authorizeHttpRequests((auth) {
          auth.requestMatchers(['/api/auth/login']).permitAll();
          auth.requestMatchers(['/api/reports/**']).hasRole('USER');
          auth.anyRequest().authenticated();
        }))
      .build();
}
```

`oauth2ResourceServer` installs one provider for the JWT and a converter that
turns `Authorization: Bearer <token>` into a `JwtAuthenticationToken`. The
provider verifies the signature, the time claims, and the token type; a refresh
token presented here is rejected. CSRF is disabled because a browser does not
attach a bearer token automatically, so a cross-site request cannot borrow the
credential. Sessions are off for the same reason: the token is the whole
credential.

The authorization rules are evaluated in declaration order, first match wins.
The login path is permitted before the catch-all rule, so a later
`anyRequest().authenticated()` cannot undo it. A request under `/api/**` that
matches no earlier rule falls through to that catch-all and still needs an
authenticated principal.

:::note
The login endpoint is under `/api/**`, so it passes through the same chain as
the protected calls. The `permitAll()` rule is what lets an unauthenticated
request reach the controller.
:::

### Browser chain

The browser chain has no `securityMatcher`, so it matches every request that the
earlier chains did not take. Form login, the session, CSRF and logout belong
here.

```dart title="lib/security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class BrowserSecurityConfig {
  @Pod()
  SecurityFilterChain browserChain(AuthenticationManager manager) =>
      (HttpSecurity()
        ..order(1)
        ..authenticationManager(manager)
        ..sessionManagement((session) => session
            .sessionCreationPolicy(SessionCreationPolicy.ifRequired))
        ..formLogin((form) {
          form.loginPage('/login');
          form.loginProcessingUrl('/login');
          form.defaultSuccessUrl('/reports');
        })
        ..logout((logout) {
          logout.logoutUrl('/logout');
          logout.logoutSuccessUrl('/login?logout');
        })
        ..exceptionHandling((exceptions) {
          exceptions.authenticationEntryPoint(
            const LoginUrlAuthenticationEntryPoint('/login'),
          );
        })
        ..authorizeHttpRequests((auth) {
          auth.requestMatchers(['/login']).permitAll();
          auth.anyRequest().authenticated();
        }))
      .build();
}
```

`ifRequired` creates a session only when an authenticated context has to be
saved. It is the default, and it is stated here to contrast with the two
stateless chains. CSRF is left at its default, enabled. The generated login page
includes the token, so a `POST /login` from that page succeeds while a cross-site
post is rejected. After a successful login the session identifier is rotated,
which removes a fixated identifier. Logout invalidates the session and clears
the context.

:::caution
Do not disable CSRF on the browser chain. The session cookie is sent
automatically, so CSRF is the only check that separates a request the user made
from one another site made on the user's behalf.
:::

## Users and encoders

The user store is a database table, a repository, and a service that maps a row
to `UserDetails`. The same file also registers the SQLite pods the store needs.

```dart title="lib/user_repository.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:jetleaf_data_sqlite_driver/sqlite.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Configuration()
class UserStoreConfiguration {
  @Pod()
  DatabaseDialect databaseDialect() => const SqliteDialect();

  @Pod()
  ConnectionPool connectionPool() => DefaultConnectionPool(
        clientFactory: () async => SqliteDatabaseClient.open(
          SqliteConnectionConfig.file('.jetleaf/app.sqlite'),
        ),
      );
}

@Entity()
@Table(name: 'accounts')
class Account {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.autoIncrement)
  int? id;

  @Column(name: 'username', nullable: false, unique: true)
  String username = '';

  @Column(name: 'password_hash', nullable: false, length: 255)
  String passwordHash = '';

  @Column(name: 'role')
  String role = 'USER';

  @Column(name: 'enabled')
  bool enabled = true;

  Account();
}

@Repository('accountRepository')
abstract interface class AccountRepository
    extends JetleafRepository<Account, int> {
  Future<Account?> findByUsername(String username);
}

@Service()
class AccountUserDetailsService implements UserDetailsService {
  AccountUserDetailsService(this._accounts);

  final AccountRepository _accounts;

  @override
  Future<UserDetails> loadUserByUsername(String username) async {
    final account = await _accounts.findByUsername(username);
    if (account == null) {
      throw UsernameNotFoundException('User "$username" not found.');
    }
    return SecurityUser.withRoles(
      username: account.username,
      password: account.passwordHash,
      roles: [account.role],
      isEnabled: account.enabled,
    );
  }
}
```

`Account` needs a zero-argument constructor and writable fields because the
runtime creates instances and assigns columns to them. `findByUsername` is a
derived query: `jl build` validates the name, generates the implementation, and
registers it as the `accountRepository` pod. The nullable return is deliberate.
A missing account is a normal lookup result here, and the service turns it into
`UsernameNotFoundException`, an authentication error rather than a data error.

`SecurityUser.withRoles` prefixes each role with `ROLE_`, so the stored `USER`
becomes `ROLE_USER`. That is the authority `hasRole('USER')` looks for.

The service loads the hash but never compares it. The comparison belongs to
`DaoAuthenticationProvider`, which receives this service as its
`UserDetailsService` and the encoder as its `PasswordEncoder`. The delegating
encoder writes self-describing hashes such as `{argon2id}...`, so one column can
hold hashes from several algorithms while they are migrated.

See [Users, authorities and user services](../jetleaf-security/users-and-authorities.md)
for the contracts and [Password encoding](../jetleaf-security/password-encoding.md)
for the algorithms.

## Controllers

`AuthController` turns a login request into an authentication attempt and a
token. It never reads the password hash.

```dart title="lib/auth_controller.dart"
import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@RestController('/api/auth')
class AuthController {
  AuthController(this._manager, this._jwt);

  final AuthenticationManager _manager;
  final JwtTokenProvider _jwt;

  @PostMapping(path: '/login')
  Future<Map<String, Object?>> login(
    @RequestBody() LoginRequest request,
  ) async {
    final authentication = await _manager.authenticate(
      UsernamePasswordAuthenticationToken.unauthenticated(
        principal: request.username,
        credentials: request.password,
      ),
    );
    final roles = authentication
        .obtainAuthorities()
        .map((authority) => authority.obtainAuthority())
        .toList();
    return {
      'access_token': _jwt.generateAccessToken(
        subject: authentication.obtainName(),
        roles: roles,
      ),
      'token_type': 'Bearer',
    };
  }

  @GetMapping(path: '/me')
  Future<Map<String, Object?>> me() async {
    final authentication =
        SecurityContextHolder.obtainContext().authentication;
    return {
      'name': authentication?.obtainName(),
      'authorities': authentication
              ?.obtainAuthorities()
              .map((authority) => authority.obtainAuthority())
              .toList() ??
          const [],
    };
  }
}

class LoginRequest {
  LoginRequest({required this.username, required this.password});

  final String username;
  final String password;
}
```

`AuthenticationManager.authenticate` is where the password check happens. The
manager selects `DaoAuthenticationProvider`, which loads the account, checks its
flags, and compares the presented password with the stored hash. A failure
throws an `AuthenticationException` and the controller never builds a token.
`/api/auth/me` reads the principal the bearer filter established. The API chain
does not read sessions, so a browser session is not visible there.

`ReportController` exposes the protected resource. The URL rule in the API chain
already requires `ROLE_USER`, so the controller method runs only for an
authorized caller.

```dart title="lib/report_controller.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@RestController('/api/reports')
class ReportController {
  ReportController(this._reports);

  final ReportService _reports;

  @GetMapping(path: '/{id}')
  Future<Map<String, Object?>> find(
    @PathVariable(value: 'id') String id,
  ) async {
    final report = await _reports.find(id);
    return {'id': report.id, 'title': report.title};
  }

  @PostMapping(path: '/create')
  Future<Map<String, Object?>> create(
    @RequestBody() ReportDraft draft,
  ) async {
    final report = await _reports.create(draft);
    return {'id': report.id, 'title': report.title};
  }
}

// Application code, not part of Jetleaf.
@Service()
class ReportService {
  final List<Report> _reports = [];

  Future<Report> find(String id) async {
    for (final report in _reports) {
      if (report.id == id) return report;
    }
    throw NotFoundException('Report "$id" not found.');
  }

  Future<Report> create(ReportDraft draft) async {
    final report = Report(
      id: 'rep_${_reports.length + 1}',
      title: draft.title,
    );
    _reports.add(report);
    return report;
  }
}

@RestController()
class BrowserController {
  @GetMapping(path: '/reports')
  Future<Map<String, Object?>> reports() async {
    final authentication =
        SecurityContextHolder.obtainContext().authentication;
    return {'user': authentication?.obtainName()};
  }
}

class Report {
  Report({required this.id, required this.title});

  final String id;
  final String title;
}

class ReportDraft {
  ReportDraft({required this.title});

  final String title;
}
```

`@PathVariable` binds the `{id}` segment and `@RequestBody` deserializes the JSON
body through the configured message converters. Neither annotation performs a
security check; they run after the chain has admitted the request.

For a second authorization layer next to the code, see
[Method security](../method-security.md). A method guard runs in the generated
proxy after the web chain, so a caller can pass the URL rule and still be denied
by the method rule.

## Login and a protected call

The two clients use different credentials but the same user store and the same
`DaoAuthenticationProvider`.

API flow:

1. `POST /api/auth/login` with a JSON body `{"username": "alice",
   "password": "s3cret"}`. The API chain matches, no bearer header is present,
   and the `permitAll()` rule admits the request. `AuthController` calls the
   manager, the provider verifies the password, and the response carries an
   access token.
2. `GET /api/reports/rep_1` with `Authorization: Bearer <access token>`. The
   bearer provider authenticates the token, the authorization filter checks
   `hasRole('USER')`, and the controller runs.
3. A missing or expired token reaches the `BearerAuthenticationEntryPoint` and
   returns `401`. A valid token without `ROLE_USER` reaches the
   `JsonAccessDeniedHandler` and returns `403`.

Browser flow:

1. `GET /reports` without a session. The browser chain is selected, the
   authorization filter denies the request, and `LoginUrlAuthenticationEntryPoint`
   saves it and redirects to `/login`.
2. `GET /login` is permitted. The generated page contains the CSRF token.
3. `POST /login` with the username, password and CSRF token. The form login
   filter builds a token, the manager verifies it, and the session is created
   with a rotated identifier.
4. `GET /reports` with the session cookie. `SecurityContextHolderFilter` loads
   the context from the session repository, and the authorization filter admits
   the request.
5. `POST /logout` with the CSRF token invalidates the session.

Where each check happens:

| Check | Location |
| --- | --- |
| URL rule | `AuthorizationFilter` at the end of the selected chain |
| Bearer signature, expiry, type | `JwtTokenProvider` installed by `oauth2ResourceServer` |
| Password hash and account flags | `DaoAuthenticationProvider` behind `AuthenticationManager` |
| Session context | `SecurityContextHolderFilter` with the repository chosen by the policy |
| CSRF | `CsrfFilter` in the browser chain |
| Method guard | Generated proxy, after the web layer |

## Running and testing

Generate the repository and the proxies after the annotations are in place,
then start the application:

```bash
jl build
dart run bin/main.dart
```

The default `jetleaf.data.ddl-auto` value is `update`, so the `accounts` table is
created from the entity on first start. Set it to `validate` and use migrations
once the schema is stable.

The test below does not need a database. It replaces the account store with an
in-memory one and the manager with a small test double, then checks the two
boundaries: token issuance and password rejection.

```dart title="test/auth_flow_test.dart"
import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:test/test.dart';

import 'package:secured_reports/auth_controller.dart';

void main() {
  final jwt = JwtTokenProvider.hmac(
    secret: 'test-secret-at-least-32-bytes-long!',
  );

  test('login returns a token for an authenticated principal', () async {
    final controller = AuthController(_AliceManager(), jwt);

    final response = await controller.login(
      LoginRequest(username: 'alice', password: 's3cret'),
    );

    expect(response['token_type'], 'Bearer');
    final claims = await jwt.verifyToken(response['access_token']! as String);
    expect(claims.obtainSubject(), 'alice');
  });

  test('the DAO provider rejects a wrong password', () async {
    final encoder = PasswordEncoderFactories.createDelegatingPasswordEncoder();
    final provider = DaoAuthenticationProvider(
      userDetailsService: InMemoryUserDetailsManager([
        SecurityUser.withRoles(
          username: 'alice',
          password: encoder.encode('s3cret'),
          roles: ['USER'],
        ),
      ]),
      passwordEncoder: encoder,
    );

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
}

class _AliceManager implements AuthenticationManager {
  @override
  Future<Authentication> authenticate(Authentication authentication) async =>
      UsernamePasswordAuthenticationToken.authenticated(
        principal: 'alice',
        authorities: {SimpleGrantedAuthority('ROLE_USER')},
      );
}
```

`_AliceManager` is test code, not a Jetleaf type. The first test proves the
controller does not verify credentials itself: the manager decides, and the
controller only issues the token. The second proves the provider rejects a
mismatched hash, which is the same path the login endpoint uses.

For more detail on the pieces used here, see
[Users from a database](./data-backed-users.md) and
[JWT login end to end](./jwt-login.md).
