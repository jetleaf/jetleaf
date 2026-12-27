---
title: Unit-test a service with the application context
description: Boot a real Jetleaf context in a test, resolve a pod, swap a dependency for a fake, and gate configuration by profile.
---

# Unit-test a service with the application context

You have a service that the container builds, and you want a test that wires the
real container instead of hand-building every constructor argument. This recipe
covers the five situations that come up most often: a service that depends on
other pods, configuration binding, lifecycle and event behavior, replacing one
dependency with a fake, and a profile-gated application. Each example shows the
application code first and the test that exercises it second.

Two kinds of test appear here. A plain Dart test imports no Jetleaf type and runs
under `dart test`. A Jetleaf test marks its `main()` with `@JetleafTest()` and
gets the annotation metadata that the container needs. The plain test is a
building block; the Jetleaf test is the main subject of the page.

## The application under test

Every example below tests the same small application. It has a repository
interface, default implementation, a service with constructor injection, and a
configuration class that publishes pods.

```dart title="lib/greeting/greeting.dart"
import 'package:jetleaf_core/annotation.dart';

abstract interface class GreetingRepository {
  String salutation();
}

class DefaultGreetingRepository implements GreetingRepository {
  @override
  String salutation() => 'Welcome';
}

@Service()
class GreeterService {
  final GreetingRepository repository;

  GreeterService(this.repository);

  String greet(String name) => '${repository.salutation()}, $name';
}

@Configuration()
class GreetingConfig {
  @Pod()
  GreetingRepository greetingRepository() => DefaultGreetingRepository();
}
```

The application starter is the same class your production `main()` boots. The
starter annotation drives component scanning, so `GreeterService`,
`GreetingConfig` and the repository are all discovered without a manual list.

```dart title="lib/main.dart"
import 'package:jetleaf/jetleaf.dart';

@JetleafApplicationStarter()
class GreetingApp {}

Future<void> main(List<String> args) async {
  await JetleafApplication.run(GreetingApp(), args);
}
```

## Marking a test entry with @JetleafTest

`@JetleafTest()` is a reflectable annotation that marks a top-level
`void main()` as a Jetleaf test entry. It targets functions only. When the
Jetleaf VM scans a project it records the entry, and when it invokes it, it runs
with test runtime semantics: the runtime is populated from the test scan
(`skipTests: false`) backed by the `.jetleaf/test/` cache before `main()` runs.
Annotated test files therefore do not need a manual
`setUpAll(() => setupRuntime())`.

The annotation has two options:

| Option | Type | Default | Effect |
| --- | --- | --- | --- |
| `args` | `List<String>` | `const []` | CLI args forwarded to the entry `main` when the VM invokes it. |
| `timeoutSeconds` | `int` | `60` | Per-run timeout for the entry `main()` future in `jl test` reporting. |

Write `@JetleafTest(timeoutSeconds: 120)` to raise the timeout, or
`@JetleafTest(args: ['--verbose'])` to forward arguments. Both options only take
effect when the entry is discovered and invoked by the
Jetleaf VM. Under a plain `dart test` the annotation is inert, and the `test`
package's own timeout applies instead.

`@JetleafEntry()` is the sibling annotation for application entries: it also has
an `args` option, but marks a `main()` that `jl dev` boots as an application, not
as a test.

## When plain dart test is enough

If the code under test is pure Dart and the test never reads an annotation, run
it with `dart test` and nothing else. This test imports no Jetleaf type, so there
is no metadata to materialise.

```dart title="lib/pricing/price.dart"
class Price {
  final int cents;

  const Price(this.cents);

  factory Price.of(int dollars) => Price(dollars * 100);
}
```

```dart title="test/price_test.dart"
import 'package:greeting_app/pricing/price.dart';
import 'package:test/test.dart';

void main() {
  test('converts dollars to cents', () {
    expect(Price.of(10).cents, 1000);
  });
}
```

This is a building block, not a Jetleaf test. As soon as a test touches
`@Configuration`, `@Pod`, `@Service`, `@JetleafTest` or any reflection-backed
lookup, the runtime needs the generated test registry, and the annotated form in
the next sections is the right one.

## Example: boot the whole application

The canonical form builds the same context your app uses, then asks it for a
pod. This is the pattern from the repository README.

```dart title="test/greeting_app_test.dart"
import 'package:greeting_app/greeting/greeting.dart';
import 'package:greeting_app/main.dart';
import 'package:greeting_app/_jetleaf/main.dart';
import 'package:jetleaf/jetleaf.dart';
import 'package:test/test.dart';

@JetleafTest()
void main() {
  test('boots the context and resolves a service', () async {
    final app = JetleafApplication(GreetingApp());
    app.setApplicationType(ApplicationType.NONE);
    app.setAotRegistrar(registerGeneratedArtifacts);
    app.setBannerMode(BannerMode.OFF);

    final context = await app.create([], null);
    expect(context, isNotNull);

    final greeter = await context!.getPod<GreeterService>('greeterService');
    expect(greeter.greet('Ada'), 'Welcome, Ada');

    final exitCode = await JetleafApplication.exit(context, []);
    expect(exitCode, 0);
  });
}
```

`JetleafApplication(GreetingApp())` takes the primary source, here the starter
class. `setApplicationType(ApplicationType.NONE)` selects the non-web profile:
`ApplicationType` has exactly two values, `NONE` (labelled "CLI") and `WEB`.
`setAotRegistrar(registerGeneratedArtifacts)` installs the compile-time
generated registrar, which supplies type, member and annotation metadata
without runtime reflection. `app.create([], null)` returns a
`Future<ConfigurableApplicationContext?>`; the second argument is an optional
`RuntimeScannerConfiguration`.

`getPod<GreeterService>('greeterService')` resolves by name. The name is the one
the component name generator produces for the class, the same name you see in
logs. If you do not want to depend on the name, replace the `getPod` line with a
lookup by type: `await context!.get<GreeterService>(Class<GreeterService>())`.

`JetleafApplication.exit(context, [])` collects exit codes from
`ExitCodeGenerator` pods and the generators you pass, publishes an
`ExitCodeEvent` when the code is nonzero, closes the context, and returns the
code. `await context.close()` does the same cleanup without the exit code.

## Example: a smaller context for one service

Booting the whole application is heavy when you only need one service. Build a
minimal `AnnotationConfigApplicationContext`, register one configuration class,
and resolve by type.

```dart title="test/greeter_service_test.dart"
import 'package:greeting_app/greeting/greeting.dart';
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/pod.dart';
import 'package:test/test.dart';

@JetleafTest()
void main() {
  late AnnotationConfigApplicationContext context;

  setUp(() async {
    context = AnnotationConfigApplicationContext();
    context.setApplicationStartup(DefaultApplicationStartup());
    context.setMainApplicationClass(Class<GreetingConfig>());
    context.setEnvironment(ApplicationEnvironment());

    await context.registerClass(classes: [Class<GreetingConfig>()]);
    await context.setup();
  });

  tearDown(() async {
    await context.close();
  });

  test('resolves the pod by its type', () async {
    final greeter = await context.get<GreeterService>(
      Class<GreeterService>(),
    );

    expect(greeter.greet('Ada'), 'Welcome, Ada');
  });
}
```

Why each line is there:

- `setApplicationStartup(DefaultApplicationStartup())` is required before
  `setup()`. `setup()` calls `getApplicationStartup()`, which throws
  `IllegalStateException` ("Cannot access application startup since it has not
  been initialized yet.") when nothing was set.
- `setMainApplicationClass(...)` gives the context a primary class.
  `preparePodFactory` registers it through the annotated definition reader, so
  its annotations are processed like any other registered class.
- `setEnvironment(ApplicationEnvironment())` installs a mutable environment.
  Without it the context falls back to `GlobalEnvironment`.
- `registerClass(classes: [...])` hands each class to
  `AnnotatedPodDefinitionReader`, which evaluates `@Conditional`/`@Profile`
  metadata and registers a pod definition.
- During `setup()`, the configuration post-processor turns every `@Pod` method
  of a registered `@Configuration` class into a pod definition, then the
  container completes and instantiates singletons.
- `get<T>(Class<T>())` asserts that the pod factory is active and resolves by
  type, so the pod name does not matter to the test. Calling it before `setup()`
  throws `IllegalStateException` ("... has not been setup yet"); calling it
  after `close()` throws "... has been closed".
- `close()` in `tearDown` destroys singletons and releases resources. It is
  idempotent, so a `tearDown` close after an explicit close is safe, but
  skipping it leaks.

The context implements only `ApplicationType.NONE` in this configuration
(`supports(ApplicationType.NONE)` is true, `supports(ApplicationType.WEB)` is
false), which is exactly why it suits a unit test.

## Example: replace a pod with a fake

Register a test configuration next to the production one. The fake is a normal
class, not a mock. Mark it `@Primary()` so the container prefers it when two
pods share a type.

```dart title="test/primary_override_test.dart"
import 'package:greeting_app/greeting/greeting.dart';
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/pod.dart';
import 'package:test/test.dart';

class FakeGreetingRepository implements GreetingRepository {
  @override
  String salutation() => 'Hello';
}

@Configuration()
class TestGreetingConfig {
  @Pod()
  @Primary()
  GreetingRepository fakeGreetingRepository() => FakeGreetingRepository();
}

@JetleafTest()
void main() {
  late AnnotationConfigApplicationContext context;

  setUp(() async {
    context = AnnotationConfigApplicationContext();
    context.setApplicationStartup(DefaultApplicationStartup());
    context.setMainApplicationClass(Class<TestGreetingConfig>());
    context.setEnvironment(ApplicationEnvironment());

    await context.registerClass(classes: [
      Class<GreetingConfig>(),
      Class<TestGreetingConfig>(),
      Class<GreeterService>(),
    ]);
    await context.setup();
  });

  tearDown(() async {
    await context.close();
  });

  test('the primary pod wins when two candidates share a type', () async {
    final repository = await context.get<GreetingRepository>(
      Class<GreetingRepository>(),
    );
    expect(repository, isA<FakeGreetingRepository>());

    final greeter = await context.get<GreeterService>(
      Class<GreeterService>(),
    );
    expect(greeter.greet('Ada'), 'Hello, Ada');
  });
}
```

`@Primary()` is allowed on classes and methods. On a `@Pod` method the
configuration post-processor records it in the pod definition's design
descriptor as `isPrimary: true`. When several pods satisfy a dependency, the
factory collects the candidates and `determinePrimaryCandidate` picks the one
marked primary, so both the by-type lookup and the constructor injection into
`GreeterService` return the fake.

The two repository methods have different names (`greetingRepository` and
`fakeGreetingRepository`), so they coexist as two definitions instead of
overriding each other. If you gave them the same name, the second registration
would be rejected because definition overriding is off by default.

An alternative to `@Primary` is to register only the test configuration and not
the production one. That is simpler but stops testing the production wiring.

## Example: gate configuration by profile

`@Profile` is evaluated while classes are registered, so setting the active
profile before `registerClass` and `setup` decides which configuration is
included. `@Profile` targets classes only; you cannot put it on a `@Pod` method.

```dart title="test/profile_gated_test.dart"
import 'package:greeting_app/greeting/greeting.dart';
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/pod.dart';
import 'package:test/test.dart';

class FakeGreetingRepository implements GreetingRepository {
  @override
  String salutation() => 'Hello';
}

@Configuration()
@Profile(['test'])
class TestGreetingConfig {
  @Pod()
  GreetingRepository greetingRepository() => FakeGreetingRepository();
}

@Configuration()
@Profile.not(['test'])
class ProdGreetingConfig {
  @Pod()
  GreetingRepository greetingRepository() => DefaultGreetingRepository();
}

@JetleafTest()
void main() {
  late AnnotationConfigApplicationContext context;

  setUp(() async {
    final environment = ApplicationEnvironment();
    environment.setActiveProfiles(['test']);

    context = AnnotationConfigApplicationContext();
    context.setApplicationStartup(DefaultApplicationStartup());
    context.setMainApplicationClass(Class<TestGreetingConfig>());
    context.setEnvironment(environment);

    await context.registerClass(classes: [
      Class<TestGreetingConfig>(),
      Class<ProdGreetingConfig>(),
    ]);
    await context.setup();
  });

  tearDown(() async {
    await context.close();
  });

  test('the test profile selects the fake repository', () async {
    final repository = await context.get<GreetingRepository>(
      Class<GreetingRepository>(),
    );
    expect(repository, isA<FakeGreetingRepository>());
  });
}
```

`setActiveProfiles(['test'])` on the environment makes `@Profile(['test'])`
match and `@Profile.not(['test'])` fail. With no active profile the decision
flips: `ProdGreetingConfig` is registered and `TestGreetingConfig` is skipped.
Each string in `@Profile([...])` is matched as a literal profile name against
the active set; `@Profile.not(...)` inverts the whole check, so use it instead
of writing `!` inside a name.

The same mechanism drives the full application. This fragment, placed inside a
test body that already has an `app` instance, boots with the profile active
(imports and the enclosing `main()` are omitted):

```dart title="test/greeting_app_test.dart (fragment)"
final context = await app.create(
  ['--jetleaf.profiles.active=test'],
  null,
);
```

## Example: bind @ConfigurationProperty

`@ConfigurationProperty(prefix: ...)` binds environment values into an object's
fields. The annotation has three options: `prefix` (default `''`),
`ignoreUnknownFields` (default `true`) and `validate` (default `false`).

```dart title="lib/config/app_properties.dart"
import 'package:jetleaf_core/annotation.dart';

@ConfigurationProperty(prefix: 'app')
class AppProperties {
  String name = 'default-app';
  int port = 8080;
}
```

```dart title="lib/report/report_service.dart"
import 'package:jetleaf_core/annotation.dart';

import '../config/app_properties.dart';

@Service()
class ReportService {
  final AppProperties properties;

  ReportService(this.properties);

  String describe() => '${properties.name}:${properties.port}';
}
```

```dart title="test/report_service_test.dart"
import 'package:greeting_app/config/app_properties.dart';
import 'package:greeting_app/main.dart';
import 'package:greeting_app/report/report_service.dart';
import 'package:greeting_app/_jetleaf/main.dart';
import 'package:jetleaf/jetleaf.dart';
import 'package:test/test.dart';

@JetleafTest()
void main() {
  test('binds configuration from command line properties', () async {
    final app = JetleafApplication(GreetingApp());
    app.setApplicationType(ApplicationType.NONE);
    app.setAotRegistrar(registerGeneratedArtifacts);
    app.setBannerMode(BannerMode.OFF);

    final context = await app.create(
      ['--app.name=jetleaf', '--app.port=9090'],
      null,
    );
    expect(context, isNotNull);

    final properties = await context!.get<AppProperties>(
      Class<AppProperties>(),
    );
    expect(properties.name, 'jetleaf');
    expect(properties.port, 9090);

    final report = await context.get<ReportService>(
      Class<ReportService>(),
    );
    expect(report.describe(), 'jetleaf:9090');

    await JetleafApplication.exit(context, []);
  });
}
```

Command line arguments have the highest precedence among property sources, so
`--app.name` and `--app.port` override any `app.name` or `app.port` in
`application.yaml`, `.properties` or `.json` files. The binder converts the
string `"9090"` to `int` through the application conversion service. A
`@ConfigurationProperty` class is discovered and injected like any other pod, so
`ReportService` receives a fully bound `AppProperties` through its constructor.

## Testing lifecycle and event behavior

The context has four lifecycle operations, and a test can call them explicitly
to assert behavior:

- `setup()` prepares the context (marks it active), builds the pod factory,
  processes configuration, instantiates non-lazy singletons and finishes with
  `finishSetup`.
- `start()` publishes `ContextStartedEvent` and runs `doStart()` once.
- `stop()` invokes the annotated lifecycle `onStopping` callback, publishes
  `ContextStoppedEvent`, runs `doStop()` and then `onStopped`.
- `close()` is idempotent: it stops lifecycle processors, publishes
  `ContextClosedEvent`, destroys singletons, resets caches and clears the
  environment, parent, factory and startup fields.

To assert events, register a listener with `await
context.addApplicationListener(listener)` before calling `start()`, `stop()` or
`close()`, record the events you receive, and compare them afterwards. To assert
lifecycle callbacks on a pod, annotate its methods with `@PostConstruct()` and
`@PreDestroy()` and check the pod's state after `setup()` and after `close()`.
`publishEvent(event)` forwards an event to the local event bus and then to the
parent context, so a custom `ApplicationEvent` can be dispatched from a test and
observed by an `@EventListener` pod.

## How jl test runs your tests

`jl test` has two execution paths. The usage text says it requires `jl dev`, but
the implementation falls back to a direct run when no manager is reachable.

### With a running jl dev manager

When `.jetleaf/vm/state.json` names a reachable manager, `jl test` sends
`runTest` control requests and runs nothing itself. `jl test <file>` sends one
request for that entry. `jl test --all` reads the state file, keeps entries whose
`kind` is `test`, and runs each in order, accumulating a nonzero exit code if any
entry fails. Because the entries come from the VM's discovered `@JetleafTest`
annotation, a `_test.dart` file without the annotation is not replayed by
`--all` in this mode. A bare `jl test` with no file and no `--all` falls through
to the direct path even when a manager is running.

### Without a manager

The command first runs `jl build --test`, then `dart test`. That build is what
generates the test registry the runtime needs. Arguments after `--` are appended
to the `dart test` invocation, so `jl test --all -- --reporter=expanded` passes
`--reporter=expanded` to `dart test`.

- `jl test <file>` builds, then runs `dart test <file>`.
- `jl test --all` and bare `jl test` build, then run `dart test` over the
  discovered suites. In this path `--all` adds nothing: the direct runner
  already covers every `*_test.dart` file.

### The two-pass partition

When no file is given, `jl test` lists `test/` recursively for `*_test.dart`
files, sorted by path, and splits them in two:

- **registry tests**: files whose source contains `_jetleaf/test` or
  `registerTestGeneratedArtifacts`, or that import (directly or transitively,
  through relative imports) a file that does.
- **non-registry tests**: everything else.

If both groups are non-empty, it runs `dart test` twice, once per group, and
returns the first nonzero code. The reason is per-suite isolation: a suite that
materialises the generated registry and a suite that never touches it have
different compile inputs, and running them together can hide a missing registry
import behind another suite that already loaded it. Splitting them forces each
group to prove it works on its own.

The scan only follows relative imports. It skips `dart:` and `package:` URIs
when walking imports, so a test that reaches the registry only through a
`package:` helper is classified as non-registry even though it needs the
registry.

### Workspaces

At a pub workspace root (a `pubspec.yaml` with a `workspace:` list):

- `jl test --all` fans out: it runs a child `jl test --all` for each member in
  sequence and returns nonzero if any member failed.
- `jl test <file>` finds the member that owns the file, rewrites the path
  relative to that member, and runs the child command there.
- `jl build` builds every member and fails if any member fails.

Running the same commands inside a member directory behaves like a normal
single-project run.

### The --test build flag

`jl build --test` includes test declarations in the generated manifest
(`includeTests: true`), writes the test cache under `.jetleaf/test/`, switches
extensions to test mode, and emits the test registries under
`lib/_jetleaf/test/`. A normal `jl build` skips test sources. Use `--test` when
you want to run the suites yourself with `dart test` after a build.

## Commands at a glance

| Command | Manager running | No manager |
| --- | --- | --- |
| `dart test` | Runs `dart test` directly. Works only if each annotated suite registers the generated test artifacts itself. | Same. No build step, so the registry may be stale or missing. |
| `jl build --test` | Generates test declarations and `lib/_jetleaf/test/` registries. Runs no tests. | Same. |
| `jl test <file>` | Sends one `runTest` request for that entry to the warm VM. No build, no `dart test`. | Runs `jl build --test`, then `dart test <file>`. |
| `jl test --all` | Replays every discovered `@JetleafTest` entry from VM state, in order. | Runs `jl build --test`, then `dart test` over all suites (two passes when both kinds exist). |
| `jl test` | Falls through to the direct path (no file and no `--all`). | Runs `jl build --test`, then the partitioned `dart test`. |

## Caveats

- **Context teardown leaks.** A context holds singletons, an event bus, a hot
  reload registration and an environment. Always close it, in `tearDown` or
  `addTearDown`, even when a test fails. Closing twice is safe because `close()`
  caches its future.
- **Test ordering and isolation.** `dart test` compiles each suite separately
  and runs suites concurrently, so per-suite state is isolated. Within one
  suite, process-global state (the reflection `Runtime`, the
  `HotReloadCoordinator`) is shared across tests. Create a fresh context per
  test rather than sharing one across a group.
- **Per-suite compilation.** Each suite is its own compilation unit. Importing
  the generated registry is not enough: library-level laziness means the
  metadata is materialised only when `registerTestGeneratedArtifacts()` is
  called. Call it from a synchronous `main()` before declaring groups, as the
  framework's own test helpers do.
- **Generated artifacts are build output.** `lib/_jetleaf/**` is written by
  `jl build`. Do not edit it by hand or treat it as source, and regenerate it
  after changing annotations or class shapes.
- **Stale `.dart_tool/test` cache.** `dart test` caches compiled suites under
  `.dart_tool/test`. After regenerating the registry, an old cache entry can
  make a suite run against stale metadata. `jl test` deletes `.dart_tool/test`
  before each run (and between the two passes) for this reason. If you run
  `dart test` yourself after a rebuild, delete that directory first.
- **Why ApplicationType.NONE for a full app in a unit test.** The
  `_applicationType` field defaults to `NONE`, but detection still runs unless
  you call `setApplicationType`. Detection reads `--jetleaf.application.type`
  from the command line, then the environment, and otherwise returns `WEB` when
  `jetleaf_web` is among the discovered packages. A `WEB` context starts a
  server and stays alive. Setting `ApplicationType.NONE` explicitly skips
  detection and gives you a context that starts and exits.
- **Missing registrar in non-development mode.** `create` throws
  `MissingAotRegistrarException` when it is not in development mode and no
  registrar was set. In development mode it can fall back to
  `ensureDevelopmentRuntime` and the bound registrar, which is why IDE runs work
  without the `jl` CLI.
- **`jl test` needs a Jetleaf project.** It checks the project marker and prints
  `Error: not a Jetleaf project: <path>` and exits `1` otherwise.

For a request-level test, see [Test an HTTP endpoint](./http-tests.md). The
[`jl` CLI](../../getting-started/cli.md) documents the commands, [Application
context](../../core-concepts/application-context.md) explains what `setup()`,
`start()` and `close()` do, [Configuration](../../core-concepts/configuration.md)
covers profiles and `@ConfigurationProperty`, [Dependency
injection](../../core-concepts/dependency-injection.md) explains `@Primary` and
qualifiers, and [AOT](../../core-concepts/aot.md) explains why the generated
registrar exists.
