# Full-Stack Dart Weekend Hack Guide: Build an AI-Powered Task Engine with Jetleaf & Flutter

---

## FORMAT A: X (Twitter) Mega-Thread

### 1/11 🧵 Stop context-switching between Dart and Node/Go.

This weekend, build a complete AI-powered Task & Sprint Intelligence Platform using **100% pure Dart**—from database DTOs to the Flutter mobile UI.

Here is your step-by-step weekend hack guide powered by **Jetleaf** (Spring Boot for Dart). 👇

```
+-----------------------------------------------------------+
|                   Flutter Desktop/Mobile                  |
+-----------------------------------------------------------+
                             |  Shared DTOs (Typed JSON)
                             v
+-----------------------------------------------------------+
|                   Jetleaf Backend Server                  |
|  [@RestController] -> [@Pod Service] -> [Jetleaf Actuator]|
+-----------------------------------------------------------+
                             |
                             v
                    [AI Model Provider]
```

---

### 2/11 ⚡ Step 1: Bootstrap the Backend with the `jl` CLI

Skip manual boilerplate. Jetleaf provides sub-second isolate pre-warming and hot reload via `jl dev`.

Run this in your terminal:

```bash
# Install the Jetleaf CLI
dart pub global activate jetleaf_tools

# Scaffold a production-grade Web + Actuator project
jl create task_engine --template=web
cd task_engine
jl dev
```

Your server is live at `http://localhost:8080` with sub-second hot reload enabled! 🔥

---

### 3/11 📦 Step 2: Define Shared Data Models (Backend + Frontend)

Create `lib/shared/models/task_dto.dart`. This single file handles validation annotations for the backend AND JSON serialization for Flutter.

```dart
import 'package:jetson/jetson.dart';
import 'package:jetleaf_validation/jetleaf_validation.dart';

@JsonSerializable()
class CreateTaskRequest {
  @NotNull()
  @Size(min: 3, max: 100)
  final String title;

  @NotNull()
  final String description;

  @Min(1)
  @Max(5)
  final int priority;

  const CreateTaskRequest({
    required this.title,
    required this.description,
    required this.priority,
  });

  factory CreateTaskRequest.fromJson(Map<String, dynamic> json) => 
      _$CreateTaskRequestFromJson(json);
      
  Map<String, dynamic> toJson() => _$CreateTaskRequestToJson(this);
}
```

---

### 4/11 🧠 Step 3: Build the Business Logic Layer (`@Pod`)

Jetleaf uses Inversion of Control (IoC). Mark your service classes with `@Pod` to enable automatic constructor dependency injection and declarative fault tolerance.

```dart
import 'package:jetleaf_core/jetleaf_core.dart';
import 'package:jetleaf_retry/jetleaf_retry.dart';

@Pod()
class TaskAiService {
  
  @Retryable(maxAttempts: 3, backoff: Duration(milliseconds: 500))
  Future<String> generateTaskSummary(String title, String description) async {
    // Call AI engine (LLM Provider / Ollama / OpenAI)
    // Automatic exponential retry built-in via @Retryable
    return "AI Insight: Focus on breakdown for core modules in '$title'.";
  }
}
```

---

### 5/11 🌐 Step 4: Expose Typed REST Endpoints (`@RestController`)

Create your HTTP API using familiar Spring/NestJS-style declarative annotations. Body validation executes automatically before hitting your method!

```dart
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_validation/jetleaf_validation.dart';

@RestController('/api/v1/tasks')
class TaskController {
  final TaskAiService _aiService;

  // Constructor Injection via IoC Container
  TaskController(this._aiService);

  @PostMapping('/')
  Future<ResponseEntity<Map<String, dynamic>>> createTask(
    @Valid() @RequestBody() CreateTaskRequest request,
  ) async {
    final aiInsight = await _aiService.generateTaskSummary(
      request.title, 
      request.description,
    );

    return ResponseEntity.created(Uri.parse('/api/v1/tasks/1')).body({
      'id': 'task_99',
      'title': request.title,
      'priority': request.priority,
      'aiInsight': aiInsight,
      'createdAt': DateTime.now().toIso8601String(),
    });
  }
}
```

---

### 6/11 ⚙️ Step 5: Bootstrapping the Application

Initialize your Jetleaf server in `bin/main.dart` with environment-aware configurations:

```dart
import 'package:jetleaf/jetleaf.dart';
import 'package:task_engine/task_engine.dart';

void main(List<String> args) async {
  await JetleafApplication.run(
    TaskEngineApplication, 
    args,
    profiles: ['dev'],
  );
}
```

---

### 7/11 📊 Step 6: Instant Telemetry with `jetleaf_actuator`

Enterprise backend visibility out of the box. Add `jetleaf_actuator` to your dependencies and instantly monitor memory, isolate metrics, and app health.

```bash
curl http://localhost:8080/actuator/health
# {"status": "UP", "components": {"db": {"status": "UP"}}}

curl http://localhost:8080/actuator/metrics/isolate.memory.used
# {"name": "isolate.memory.used", "value": "18.4MB"}
```

---

### 8/11 🤖 Step 7: Vibecoding Ready with AI Agents (`jetleaf_mcp`)

Building with Cursor or Claude Desktop? Jetleaf exposes Model Context Protocol endpoints so AI agents can read routing tables, compile ASTs, and fix errors automatically.

```bash
# Start MCP context bridge for Cursor AI agent
jl mcp --port=9090
```

Now Cursor can autonomously inspect your `@Pod` dependency graph and write tests without breaking imports!

---

### 9/11 📱 Step 8: Connect Your Flutter App (Zero Code Duplication)

In your Flutter app, import the exact same `CreateTaskRequest` DTO!

```dart
import 'package:http/http.dart' as http;
import 'package:shared_models/task_dto.dart'; // Shared Dart package!

Future<void> submitTask() async {
  final payload = CreateTaskRequest(
    title: 'Deploy Jetleaf Backend',
    description: 'Hook up production database and Actuator metrics',
    priority: 5,
  );

  final res = await http.post(
    Uri.parse('http://localhost:8080/api/v1/tasks'),
    headers: {'Content-Type': 'application/json'},
    body: jsonEncode(payload.toJson()),
  );

  print('Server Response: ${res.body}');
}
```

---

### 10/11 🧪 Step 9: Isolated Testing with `jl test`

Run tests on warm isolates with maximum execution speed:

```bash
jl test
```

```dart
void main() {
  jetleafTest('Should accept valid task creation payload', (tester) async {
    final response = await tester.post('/api/v1/tasks', body: {
      'title': 'Build with Jetleaf',
      'description': 'Full-stack Dart rocks!',
      'priority': 5,
    });

    expect(response.statusCode, equals(201));
    expect(response.json['aiInsight'], contains('AI Insight'));
  });
}
```

---

### 11/11 🚀 Build your next enterprise system in 100% Dart!

Jetleaf brings IoC, validation, telemetry, and sub-second developer tooling to backend Dart.

🌐 Docs: https://jetleaf.hapnium.com  
📦 Packages: pub.dev/packages/jetleaf  
⭐ Star on GitHub: https://github.com/hapnium/jetleaf  

Like & Retweet the first tweet if you are building in Full-Stack Dart! 🎯

---

## FORMAT B: Technical Step-by-Step Tutorial (Medium / Dev.to / Blog)

# Full-Stack Dart Weekend Hack Guide: Building an AI-Powered Task Engine with Jetleaf and Flutter

Context switching between frontend Dart/Flutter and backend Node.js, Go, or Python introduces friction: duplicated data interfaces, disparate validation engines, and fragmented tooling. 

With **Jetleaf**, the enterprise-grade backend framework for Dart, you can build production-ready REST APIs using familiar Spring Boot patterns—Inversion of Control (IoC), declarative metadata annotations, strict validation, and production observability.

In this tutorial, we will build an **AI-Powered Task & Sprint Intelligence Platform** in a single weekend using Full-Stack Dart.

---

## System Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                      Flutter Frontend                       │
│           (Shared Task DTOs + UI State Management)          │
└──────────────────────────────┬──────────────────────────────┘
                               │ HTTP JSON RPC / REST
                               ▼
┌─────────────────────────────────────────────────────────────┐
│                   Jetleaf HTTP Web Layer                    │
│                 (@RestController / @Valid)                  │
└──────────────────────────────┬──────────────────────────────┘
                               │ Inject via IoC (@Pod)
                               ▼
┌─────────────────────────────────────────────────────────────┐
│               TaskAiService (@Pod + @Retryable)             │
│        (Interacts with AI Provider & Database Layer)        │
└──────────────────────────────┬──────────────────────────────┘
                               │
                               ▼
┌─────────────────────────────────────────────────────────────┐
│             Jetleaf Actuator Telemetry System               │
│          (/actuator/health, /actuator/metrics)              │
└─────────────────────────────────────────────────────────────┘
```

---

## Prerequisites

- **Dart SDK**: ^3.5.0 or later
- **Flutter SDK**: ^3.24.0 or later
- **Jetleaf CLI**: Installed via `dart pub global activate jetleaf_tools`

---

## Step 1: Initialize the Backend Project

Execute the `jl` CLI to scaffold a backend project configured with Jetleaf Web and Actuator dependencies.

```bash
jl create task_engine --template=web
cd task_engine
```

Project Directory Layout:

```
task_engine/
├── bin/
│   └── main.dart
├── lib/
│   ├── src/
│   │   ├── controllers/
│   │   ├── services/
│   │   └── dto/
│   └── task_engine.dart
├── pubspec.yaml
└── application.yaml
```

Run `jl dev` to boot up the resident `JetleafVM` daemon. This daemon provides hot reload and pre-warmed isolate execution.

```bash
$ jl dev
[INFO] JetleafVM Daemon initialized ( Isolate #1 pre-warmed ).
[INFO] Jetleaf 1.0.0 started on http://localhost:8080 in 240ms (profile: dev)
```

---

## Step 2: Define Shared Data Transfer Objects (DTOs)

Create `lib/src/dto/task_dto.dart`. This DTO will be shared across both the Jetleaf backend and the Flutter client app.

```dart
import 'package:jetson/jetson.dart';
import 'package:jetleaf_validation/jetleaf_validation.dart';

@JsonSerializable()
class CreateTaskRequest {
  @NotNull(message: "Title must not be null")
  @Size(min: 3, max: 100, message: "Title length must be between 3 and 100 chars")
  final String title;

  @NotNull(message: "Description is required")
  final String description;

  @Min(value: 1, message: "Priority minimum is 1")
  @Max(value: 5, message: "Priority maximum is 5")
  final int priority;

  const CreateTaskRequest({
    required this.title,
    required this.description,
    required this.priority,
  });

  factory CreateTaskRequest.fromJson(Map<String, dynamic> json) => 
      _$CreateTaskRequestFromJson(json);

  Map<String, dynamic> toJson() => _$CreateTaskRequestToJson(this);
}
```

---

## Step 3: Implement the Business Logic Layer (`@Pod`)

Create `lib/src/services/task_ai_service.dart`. Mark this class with `@Pod()` so Jetleaf's IoC container manages its lifecycle and injects it into dependent web components.

```dart
import 'package:jetleaf_core/jetleaf_core.dart';
import 'package:jetleaf_retry/jetleaf_retry.dart';

@Pod()
class TaskAiService {
  
  /// Computes AI recommendations for tasks. 
  /// Automatically retries up to 3 times on network failure.
  @Retryable(
    maxAttempts: 3,
    backoff: Duration(milliseconds: 500),
  )
  Future<String> analyzeTaskComplexity(String title, String description) async {
    // Simulating call to external LLM service
    await Future.delayed(const Duration(milliseconds: 150));
    
    if (title.toLowerCase().contains("bug")) {
      return "High Priority: Automated regression suite execution recommended.";
    }
    return "Standard Feature: Break down implementation into sub-modules.";
  }
}
```

---

## Step 4: Expose REST Endpoints (`@RestController`)

Create `lib/src/controllers/task_controller.dart`. Annotate the controller class with `@RestController` and method parameters with `@Valid` and `@RequestBody`.

```dart
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_validation/jetleaf_validation.dart';
import '../dto/task_dto.dart';
import '../services/task_ai_service.dart';

@RestController('/api/v1/tasks')
class TaskController {
  final TaskAiService _taskAiService;

  // Constructor Injection by Jetleaf IoC
  TaskController(this._taskAiService);

  @PostMapping('/')
  Future<ResponseEntity<Map<String, dynamic>>> createTask(
    @Valid() @RequestBody() CreateTaskRequest request,
  ) async {
    final aiInsight = await _taskAiService.analyzeTaskComplexity(
      request.title, 
      request.description,
    );

    final responsePayload = {
      'id': 'task_${DateTime.now().millisecondsSinceEpoch}',
      'title': request.title,
      'description': request.description,
      'priority': request.priority,
      'aiInsight': aiInsight,
      'createdAt': DateTime.now().toIso8601String(),
    };

    return ResponseEntity.created(Uri.parse('/api/v1/tasks')).body(responsePayload);
  }
}
```

---

## Step 5: Application Entrypoint

In `bin/main.dart`, pass your root application class to `JetleafApplication.run`.

```dart
import 'package:jetleaf/jetleaf.dart';
import 'package:task_engine/task_engine.dart';

void main(List<String> args) async {
  await JetleafApplication.run(TaskEngineApplication, args);
}
```

---

## Step 6: Verify Telemetry with `jetleaf_actuator`

Jetleaf provides built-in enterprise observability endpoints via the `jetleaf_actuator` package.

Check operational health:
```bash
$ curl http://localhost:8080/actuator/health
{
  "status": "UP",
  "components": {
    "isolate": { "status": "UP", "details": { "count": 4 } },
    "memory": { "status": "UP", "details": { "heapUsedMB": 22.4 } }
  }
}
```

Check Isolate Memory Metrics:
```bash
$ curl http://localhost:8080/actuator/metrics/isolate.memory.used
{
  "name": "isolate.memory.used",
  "baseUnit": "bytes",
  "measurements": [
    { "statistic": "VALUE", "value": 23488102 }
  ]
}
```

---

## Step 7: Connect the Flutter Frontend

In your Flutter app (`main.dart`), import the exact same data transfer model `CreateTaskRequest`.

```dart
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:task_engine/shared/dto/task_dto.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text("Full-Stack Dart Task Board")),
        body: Center(
          child: ElevatedButton(
            onPressed: sendTaskToServer,
            child: const Text("Create AI-Analyzed Task"),
          ),
        ),
      ),
    );
  }

  Future<void> sendTaskToServer() async {
    final payload = CreateTaskRequest(
      title: 'Fix Auth Isolate Leak',
      description: 'Audit memory pool during JWT refresh cycles',
      priority: 5,
    );

    final res = await http.post(
      Uri.parse('http://localhost:8080/api/v1/tasks/'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(payload.toJson()),
    );

    print("Server Response Status: ${res.statusCode}");
    print("Payload: ${res.body}");
  }
}
```

---

## Step 8: Automated Integration Testing with `jl test`

Jetleaf tests execute against pre-warmed isolates to ensure fast feedback loops.

Create `test/task_controller_test.dart`:

```dart
import 'package:jetleaf_tools/jetleaf_test.dart';
import 'package:test/test.dart';

void main() {
  jetleafTest('POST /api/v1/tasks validates invalid payloads', (tester) async {
    final response = await tester.post('/api/v1/tasks/', body: {
      'title': 'A', // Violates @Size(min: 3)
      'description': 'Valid description',
      'priority': 10, // Violates @Max(5)
    });

    expect(response.statusCode, equals(400));
    expect(response.json['errors'], contains('Title length must be between 3 and 100 chars'));
  });
}
```

Execute tests:
```bash
jl test
```

---

## Conclusion & Resources

By unifying your stack under Dart and Jetleaf, you get:
1. **Single Language Advantage**: Zero context-switching between backend APIs and mobile screens.
2. **Enterprise Standards**: IoC dependency injection, declarative `@RestController`, and built-in validation.
3. **Sub-second Developer Velocity**: Fast iteration with the `jl dev` daemon.

### Links
- **Documentation**: [https://jetleaf.hapnium.com](https://jetleaf.hapnium.com)
- **GitHub Repository**: [github.com/hapnium/jetleaf](https://github.com/hapnium/jetleaf)
- **Pub.dev Package**: [pub.dev/packages/jetleaf](https://pub.dev/packages/jetleaf)

---

## FORMAT C: Community Announcement (Reddit `r/FlutterDev` & `r/dartlang` / Discord)

**Title**: I built a full-stack AI Task Engine this weekend using 100% Dart (Jetleaf Backend + Flutter). Here is the code & project guide!

**Body**:

Hey everyone! 👋

For a long time, building backends as a Flutter developer meant picking up Node/TypeScript, Go, or Python, or resorting to Firebase. While Node and Go are great, context-switching between frontend UI models and backend DTOs continuously costs time and breaks type safety.

This past weekend, I set out to build an **AI-Powered Task Engine API & Dashboard using 100% pure Dart** using **Jetleaf** — an enterprise-grade backend framework for Dart heavily inspired by Spring Boot and NestJS.

Here is what the architecture looks like and what I learned:

### 🛠️ The Tech Stack
* **Backend**: Dart + `jetleaf` (Core, Web, Validation, Actuator)
* **Frontend**: Flutter Desktop & Mobile
* **Tooling**: `jl` CLI (`jl dev` sub-second hot reload daemon)
* **DTO Serialization**: Shared `jetson` annotated models

---

### 💡 Highlight 1: Shared Models & Zero Duplication
Because both frontend and backend are written in Dart, the `CreateTaskRequest` class lives in a shared module. The backend uses annotations like `@NotNull()` and `@Size(min: 3, max: 100)` for dynamic HTTP body validation, while Flutter uses the exact same model for form state and network calls:

```dart
@JsonSerializable()
class CreateTaskRequest {
  @NotNull()
  @Size(min: 3, max: 100)
  final String title;

  @NotNull()
  final String description;

  @Min(1) @Max(5)
  final int priority;

  const CreateTaskRequest({
    required this.title, 
    required this.description, 
    required this.priority
  });
}
```

---

### 💡 Highlight 2: Declarative Controllers with IoC
No manual HTTP routing tables or middleware chains. You declare controllers using Spring-style annotations (`@RestController`, `@PostMapping`, `@Valid`), and dependencies are automatically injected via `@Pod`:

```dart
@RestController('/api/v1/tasks')
class TaskController {
  final TaskAiService _aiService;

  TaskController(this._aiService); // Auto-injected IoC dependency!

  @PostMapping('/')
  Future<ResponseEntity<Map<String, dynamic>>> createTask(
    @Valid() @RequestBody() CreateTaskRequest request,
  ) async {
    final aiInsight = await _aiService.generateSummary(request.title);
    return ResponseEntity.created(Uri.parse('/api/v1/tasks')).body({
      'title': request.title,
      'aiInsight': aiInsight,
    });
  }
}
```

---

### 💡 Highlight 3: Production Telemetry (`jetleaf_actuator`)
Out of the box, hit `/actuator/health` or `/actuator/metrics` to get real-time isolate memory footprint, CPU stats, and component status without configuring custom prometheus scrapers manually:

```bash
curl http://localhost:8080/actuator/metrics/isolate.memory.used
```

---

### 👨‍💻 Step-by-Step Code & Tutorial
I wrote a detailed step-by-step hack guide covering:
1. Setting up the `jl` CLI daemon
2. Injecting Services (`@Pod`) and implementing retry policies (`@Retryable`)
3. Wiring up validation & REST controllers
4. Integrating the Flutter frontend client
5. Testing endpoints using `jl test`

📖 Read the full guide & explore the code:  
🔗 **Documentation & Guide**: https://jetleaf.hapnium.com  
🐙 **GitHub Repo**: https://github.com/hapnium/jetleaf  

I'd love to hear your thoughts! Are you building backend services in Dart today? What feature would you like to see next in the Jetleaf ecosystem? 🎯
