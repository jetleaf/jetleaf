---
title: Your first application
description: Build and run a complete Jetleaf JSON API with controllers, services, injection, configuration, and AOT compilation.
---

# Your first application

This tutorial builds a small JSON API from scratch: a controller, an injected service, a configuration property, and a production AOT build.

## 1. Create the project

If you used the [Project Builder](https://create.jetleaf.hapnium.com), you can skip to step 2. Otherwise create the files and add dependencies:

```bash
mkdir my_api && cd my_api
dart create -t console my_api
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

Future<void> main(List<String> args) async {
  await JetleafApplication.run(MyApplication(), args);
}
```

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

Start the resident development runtime:

```bash
jl dev
```

Or run the entry point directly:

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

No `dart:mirrors` call occurs at runtime. The generated registry in `lib/_jetleaf/` supplies constructor and method pointers statically.

## 5. Add a POST endpoint

Add a task model and a create endpoint. For now an in-memory list keeps the example self-contained.

```dart title="lib/my_api.dart"
class Task {
  final String id;
  final String title;

  const Task({required this.id, required this.title});

  Map<String, dynamic> toJson() => {'id': id, 'title': title};

  factory Task.fromJson(Map<String, dynamic> json) => Task(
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

## 6. Build for production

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

## Next steps

- [Project structure](./project-structure.md) — conventions that keep larger apps organized.
- [Dependency injection](../core-concepts/dependency-injection.md) — qualifiers, scopes, and optional dependencies.
- [Web controllers](../web/controllers.md) — path variables, validation, headers, and responses.
- [Build a blog API](../guides/build-a-blog-api.md) — a full tutorial with persistence and error handling.
