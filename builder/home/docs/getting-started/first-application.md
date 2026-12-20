---
title: Your first application
description: Build and run a complete Jetleaf JSON API with controllers, services, injection, configuration, and AOT compilation.
---

# Your first application

This tutorial builds a small JSON API from scratch: a controller, an injected service, a configuration property, and a production AOT build.

## 1. Create the project

If you used the [Project Builder](https://create.jetleaf.hapnium.com), you can skip to step 2. Otherwise create the files and add dependencies:

```bash
dart create -t console my_api
cd my_api
```

Replace `pubspec.yaml` with:

```yaml title="pubspec.yaml"
name: my_api
description: My first Jetleaf API.
version: 0.1.0

environment:
  sdk: ^3.13.0

dependencies:
  jetleaf: ^2.1.2
  jetleaf_web: ^2.1.2

dev_dependencies:
  jetleaf_tools: ^1.1.3
  test: ^1.29.0
```

Fetch packages:

```bash
dart pub get
```

## 2. Write the application

Create `lib/my_api.dart`:

```dart title="lib/my_api.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

/// Marks the root application and enables component scanning.
@JetleafApplicationStarter()
class MyApplication {}

/// A plain service component with a configuration property.
@Service()
class GreetingService {
  @Value('#{app.greeting:Hello}')
  late String prefix;

  String greet(String name) => '$prefix, $name!';
}

/// Exposes `GET /api/hello/{name}`.
@RestController('/api/hello')
class HelloController {
  final GreetingService _greetingService;

  const HelloController(this._greetingService);

  @GetMapping(path: '/{name}')
  Map<String, String> greet(@PathVariable(value: 'name') String name) {
    return {'message': _greetingService.greet(name)};
  }
}
```

Create the entry point `bin/main.dart`:

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:my_api/my_api.dart';

@JetleafEntry()
Future<void> main(List<String> args) async {
  await JetleafApplication.run(MyApplication(), args);
}
```

`@JetleafEntry()` is only needed for `jl dev`/`jl run` discovery; `dart run` works without it.

Add configuration in `resources/application.yaml`:

```yaml title="resources/application.yaml"
app:
  greeting: Welcome
server:
  port: 8080
jetleaf:
  profiles:
    active: dev
```

## 3. Run it

Start the resident development runtime, then run the entry in it:

```bash
jl dev                 # terminal 1: discovers entries and parks a VM
jl run bin/main.dart   # terminal 2: runs the entry
```

Or run the entry point directly, without the manager:

```bash
dart run bin/main.dart
```

Call the endpoint:

```bash
curl http://localhost:8080/api/hello/Ada
# {"message":"Welcome, Ada!"}
```

Try overriding the property from the command line:

```bash
dart run bin/main.dart --app.greeting=Howdy
```

Command-line arguments override file-based properties, so the same endpoint now responds with `Howdy, Ada!`.

## 4. Understand what happened

When the application booted, Jetleaf:

1. Scanned the package for components such as `@Service` and `@RestController`.
2. Registered `greetingService` and `helloController` as singleton pods.
3. Resolved `HelloController`'s constructor argument to `GreetingService`.
4. Injected the `app.greeting` property into `GreetingService.prefix`.
5. Discovered the `GET /api/hello/{name}` route and bound it to `HelloController.greet`.
6. Started the web server and began accepting requests.

No `dart:mirrors` call occurs at runtime. In development Jetleaf scans and regenerates the registry on demand; in a compiled production binary the generated registry in `lib/_jetleaf/` supplies constructor and method pointers statically.

## 5. Add a POST endpoint

Add a task model and a create endpoint. For now an in-memory list keeps the example self-contained.

```dart title="lib/my_api.dart"
class Task {
  final String id;
  final String title;

  const Task({required this.id, required this.title});

  Map<String, dynamic> toJson() => {'id': id, 'title': title};

  static Task fromJson(Map<String, dynamic> json) => Task(
    id: json['id'] as String,
    title: json['title'] as String,
  );
}

@Service()
class TaskService {
  final List<Task> _tasks = [];

  List<Task> list() => List.unmodifiable(_tasks);

  Task create(Task task) {
    _tasks.add(task);
    return task;
  }
}

@RestController('/api/tasks')
class TaskController {
  final TaskService _tasks;

  const TaskController(this._tasks);

  @GetMapping()
  List<Task> listTasks() => _tasks.list();

  @PostMapping()
  Task createTask(@RequestBody() Task task) => _tasks.create(task);
}
```

Restart and test:

```bash
curl -X POST http://localhost:8080/api/tasks \
  -H 'Content-Type: application/json' \
  -d '{"id":"t1","title":"Write docs"}'

curl http://localhost:8080/api/tasks
```

## 6. Handle errors

A thrown domain exception should become a defined response. Add advice to the same library:

```dart title="lib/my_api.dart"
@RestControllerAdvice()
class ApiExceptionHandler {
  @ExceptionHandler([ClassType<NotFoundException>()])
  ResponseBody<Map<String, Object?>> notFound(NotFoundException ex) =>
      ResponseBody.of(HttpStatus.NOT_FOUND, {
        'error': 'not_found',
        'message': ex.message,
      });
}
```

Then a handler can throw instead of returning `null`:

```dart title="lib/my_api.dart"
@GetMapping(path: '/{id}')
Task getTask(@PathVariable(value: 'id') String id) =>
    _tasks.find(id) ?? (throw NotFoundException('Task $id not found'));
```

Add `find` to `TaskService` as a small loop over the in-memory list:

```dart title="lib/my_api.dart"
Task? find(String id) {
  for (final task in _tasks) {
    if (task.id == id) return task;
  }
  return null;
}
```

The advice is discovered as a pod and applies to every REST controller. One place, one error shape.

## 7. Test it

Tests start the real application on an ephemeral port and call it over HTTP:

```dart title="test/api_test.dart"
import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/context.dart';
import 'package:my_api/_jetleaf/main.dart' show registerGeneratedArtifacts;
import 'package:my_api/my_api.dart';
import 'package:test/test.dart';

void main() {
  late ConfigurableApplicationContext context;
  late Uri base;

  setUpAll(() async {
    final app = JetleafApplication(MyApplication())
      ..setBannerMode(BannerMode.OFF)
      ..setAotRegistrar(registerGeneratedArtifacts);

    context = (await app.create(['--server.port=0']))!;
    base = (context as ServerWebApplicationContext).getWebServer().getUri()!;
  });

  tearDownAll(() => context.close());

  test('greets', () async {
    final client = HttpClient();
    final request = await client.getUrl(base.resolve('/api/hello/Ada'));
    final response = await request.close();

    expect(response.statusCode, 200);
    client.close();
  });
}
```

Run it with `dart test` after `jl build` (the test imports the main registry). To use the warm test runner instead, mark the test's `main` with `@JetleafTest()` and run `jl test --all` with `jl dev` active; `jl build --test` then produces `lib/_jetleaf/test.dart` and `registerTestGeneratedArtifacts`, which the test should import.

## 8. Build for production

Generate the production manifest and compile a native executable:

```bash
jl build
```

Update `bin/main.dart` to pass the generated registrar:

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:my_api/_jetleaf/main.dart';
import 'package:my_api/my_api.dart';

Future<void> main(List<String> args) async {
  await JetleafApplication.run(
    MyApplication(),
    args,
    aotRegistrar: registerGeneratedArtifacts,
  );
}
```

Compile and run:

```bash
dart compile exe bin/main.dart -o build/my_api
./build/my_api --server.port=9090
```

## Project layout

```text title="project layout"
my_api/
├── bin/main.dart
├── lib/
│   ├── my_api.dart
│   └── _jetleaf/          # generated, do not edit
├── resources/application.yaml
├── test/api_test.dart
└── pubspec.yaml
```

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| Port already in use | Another server is running | Change `server.port` or stop it |
| 404 for a route | Stale generated registry | Restart with `jl build` |
| `lib/_jetleaf/` missing | Build was not run | Run `jl build` |
| Startup fails with `Failed to resolve environment placeholder` | The property is missing and has no default | Add a default `#{key:fallback}` or the property |
| 500 instead of a domain error | No matching advice | Add `@ExceptionHandler` |
| The wrong handler serves a path | Two handlers map the same method and path; the later one replaced the earlier | Remove or narrow one |
