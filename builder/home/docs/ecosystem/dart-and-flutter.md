---
title: Dart and Flutter
description: "Share models, DTOs, validation and pure logic between a Jetleaf server and a Flutter app, and keep platform-specific code on the right side."
---

# Dart and Flutter

A Jetleaf API and a Flutter app are both written in Dart, but they run on different platforms with different libraries. The server has `dart:io`, file systems and database drivers. A Flutter app has widgets, platform channels and, on the web, `dart:html` or `dart:js_interop` instead of `dart:io`.

Sharing code is useful exactly where it does not depend on either platform.

![Jetleaf logo](/img/logo.png) ![Dart logo](/img/dart.svg) ![Flutter logo](/img/flutter.svg)

*One language, three marks: the framework, the language and the UI toolkit.*

## The dependency direction

```text title="workspace layout"
workspace/
├── shared/    # pure Dart: no dart:io, no Flutter
├── server/    # Jetleaf
└── app/       # Flutter
```

`shared` depends on nothing of yours. `server` and `app` both depend on `shared`. Never let `shared` import Jetleaf or Flutter, or it stops being shareable.

## What can be shared

- Models and DTOs with `fromJson` and `toJson`.
- Validation rules written in plain Dart.
- The API contract: request and response shapes, error envelope, status codes.
- Pure business logic: pricing, parsing, formatting, calculations.
- Enums, constants and route names.
- A platform-agnostic API client using `package:http`.

## What must stay apart

| Concern | Server | App |
| --- | --- | --- |
| Controllers and routing | `@RestController` | Widgets and navigation |
| Persistence | Repositories, `DatabaseClient` | Local storage, platform plugins |
| Security configuration | Filter chains, password hashing | Token storage, secure storage plugins |
| Configuration | Profiles and environment | Build flavors and app config |
| Files | `dart:io` | Platform-specific file APIs |

Anything that imports `dart:io`, `dart:html`, `dart:js_interop`, a Flutter widget or a plugin belongs to one side.

## A shared model

```dart title="shared/lib/article.dart"
class Article {
  final String id;
  final String title;
  final String slug;

  const Article({
    required this.id,
    required this.title,
    required this.slug,
  });

  factory Article.fromJson(Map<String, Object?> json) => Article(
        id: json['id'] as String,
        title: json['title'] as String,
        slug: json['slug'] as String,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'slug': slug,
      };
}
```

No imports, so it compiles for both targets.

## A shared API client

```dart title="shared/lib/article_api.dart"
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'article.dart';

class ArticleApi {
  final http.Client _client;
  final Uri _base;

  ArticleApi(this._client, this._base);

  Future<List<Article>> latest() async {
    final response = await _client.get(_base.resolve('/api/articles'));
    final data = jsonDecode(response.body) as List;
    return data
        .map((item) => Article.fromJson(item as Map<String, Object?>))
        .toList();
  }
}
```

`package:http` works on the server and in Flutter, so the client can live in shared. Keep the base URL a parameter so the app, the tests and the server can point at different hosts.

## Testing shared code

```bash title="terminal"
cd shared
dart test
```

If the shared tests need Flutter, the code is not shared code. That is the test.

## When sharing goes wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| The Flutter web build fails on `dart:io` | Server-only import in shared | Move it to the server |
| The server fails on a Flutter import | Widget or plugin in shared | Move it to the app |
| Version conflict between app and server | Different SDK constraints | Align the workspace constraints |
| Model drift | Duplicated classes | One model in shared |
| JSON shape mismatch | Server and app define it differently | Generate or hand-write one parser |
| Shared tests are slow | They pull in Flutter | Remove the dependency |

The user-facing overview of this relationship is on the [Dart and Flutter page](/flutter). For the server side of the contract, see [Request handling](../web/request-handling.md) and [Responses](../web/responses.md).
