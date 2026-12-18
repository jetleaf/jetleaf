---
title: Build a blog API
description: Build a complete REST API end to end — entities, repositories, transactions, validated controllers, exception advice, Jetson serialization, and migrations.
---

# Build a blog API

This tutorial builds a complete JSON API for a small blog: articles stored in a database, comments attached to articles, request validation, transactional writes, consistent error responses, and migrations. It brings together the web, data, validation, and core modules.

## What you will build

| Endpoint | Purpose |
| --- | --- |
| `GET /api/articles` | List articles, newest first, with `page` and `size` query parameters. |
| `GET /api/articles/{slug}` | Fetch one article by its URL slug. |
| `POST /api/articles` | Create an article after validating the request body. |
| `PUT /api/articles/{slug}` | Update title, body, or publish state. |
| `DELETE /api/articles/{slug}` | Delete an article and its comments. |
| `GET /api/articles/{slug}/comments` | List comments for an article. |
| `POST /api/articles/{slug}/comments` | Add a comment to an article. |

The layers you will create:

```text
lib/
├── blog_api.dart              # Barrel file
└── src/
    ├── config/database_config.dart
    ├── controllers/article_controller.dart
    ├── controllers/api_exception_handler.dart
    ├── models/article.dart
    ├── models/comment.dart
    ├── models/article_dto.dart
    ├── models/article_page.dart
    ├── repositories/article_repository.dart
    ├── repositories/comment_repository.dart
    └── services/blog_service.dart
bin/main.dart
resources/application.yaml
```

## 1. Create the project

```bash
mkdir blog_api && cd blog_api
dart create -t console blog_api
```

Add the dependencies:

```yaml title="pubspec.yaml"
name: blog_api
description: A blog API built with Jetleaf.
version: 0.1.0

environment:
  sdk: ^3.13.0

dependencies:
  jetleaf: ^2.1.2
  jetleaf_web: ^2.1.2
  jetleaf_data: ^2.1.2
  jetleaf_validation: ^2.1.2

dev_dependencies:
  jetleaf_tools: ^1.1.3
  test: ^1.29.0
```

```bash
dart pub get
```

Create the entry point:

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:blog_api/blog_api.dart';

Future<void> main(List<String> args) async {
  await JetleafApplication.run(BlogApplication(), args);
}
```

And the barrel file:

```dart title="lib/blog_api.dart"
library;

export 'src/blog_application.dart';
export 'src/config/database_config.dart';
export 'src/controllers/api_exception_handler.dart';
export 'src/controllers/article_controller.dart';
export 'src/models/article.dart';
export 'src/models/article_dto.dart';
export 'src/models/article_page.dart';
export 'src/models/comment.dart';
export 'src/repositories/article_repository.dart';
export 'src/repositories/comment_repository.dart';
export 'src/services/blog_service.dart';
```

## 2. Define the entities

Create `Article` and `Comment`. Entities are plain Dart classes with mutable fields; Jetleaf derives table metadata from the annotations.

```dart title="lib/src/models/article.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

@Entity()
@Table(name: 'articles')
@Indexes([
  Index(columnList: 'slug', unique: true),
  Index(columnList: 'published, created_at'),
])
class Article {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(nullable: false, length: 200)
  String title = '';

  @Column(nullable: false, unique: true, length: 220)
  String slug = '';

  @Column(nullable: false, columnDefinition: 'TEXT')
  String body = '';

  @Column(nullable: false)
  bool published = false;

  @CreatedDate()
  DateTime? createdAt;

  @LastModifiedDate()
  DateTime? updatedAt;

  @DataVersion()
  int? version;

  Article();

  Article.draft({
    required this.title,
    required this.slug,
    required this.body,
    this.published = false,
  });
}
```

```dart title="lib/src/models/comment.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

@Entity()
@Table(name: 'comments')
@Indexes([Index(columnList: 'article_id, created_at')])
class Comment {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(name: 'article_id', nullable: false, length: 36)
  String articleId = '';

  @Column(nullable: false, length: 120)
  String author = '';

  @Column(nullable: false, columnDefinition: 'TEXT')
  String body = '';

  @CreatedDate()
  DateTime? createdAt;

  Comment();
}
```

`@CreatedDate`, `@LastModifiedDate`, and `@DataVersion` are filled in by the runtime when entities are saved, so you never set them by hand. `@DataVersion` also protects concurrent updates with optimistic locking.

## 3. Write validated request DTOs

Keep HTTP payloads separate from entities. Request DTOs use `final` fields and validation constraints from `jetleaf_validation`.

```dart title="lib/src/models/article_dto.dart"
import 'package:jetleaf_validation/jetleaf_validation.dart';

class CreateArticle {
  @NotBlank()
  @Size(min: 3, max: 200)
  final String title;

  @NotBlank()
  @Size(min: 3, max: 220)
  @Pattern(
    r'^[a-z0-9]+(?:-[a-z0-9]+)*$',
    message: 'Use lowercase letters, digits, and single dashes',
  )
  final String slug;

  @NotBlank()
  @Size(min: 1, max: 20000)
  final String body;

  final bool published;

  const CreateArticle({
    required this.title,
    required this.slug,
    required this.body,
    this.published = false,
  });
}

class UpdateArticle {
  @Size(min: 3, max: 200)
  final String? title;

  @Size(min: 1, max: 20000)
  final String? body;

  final bool? published;

  const UpdateArticle({this.title, this.body, this.published});
}

class CreateComment {
  @NotBlank()
  @Size(min: 1, max: 120)
  final String author;

  @NotBlank()
  @Size(min: 1, max: 2000)
  final String body;

  const CreateComment({required this.author, required this.body});
}
```

In the controller, `@RequestBody() @Validated()` validates the deserialized DTO before the handler method runs. A violation throws `ConstraintViolationException`, which you will map in the exception advice.

Define a serializable page envelope for list responses instead of returning `Page` directly:

```dart title="lib/src/models/article_page.dart"
import 'package:jetleaf_data/jetleaf_data.dart';
import 'article.dart';

class ArticlePage {
  final List<Article> content;
  final int page;
  final int size;
  final int totalElements;
  final int totalPages;

  const ArticlePage({
    required this.content,
    required this.page,
    required this.size,
    required this.totalElements,
    required this.totalPages,
  });

  factory ArticlePage.from(Page<Article> source) => ArticlePage(
        content: source.getContent(),
        page: source.getNumber(),
        size: source.getSize(),
        totalElements: source.getTotalElements(),
        totalPages: source.getTotalPages(),
      );
}
```

## 4. Declare repositories

Repositories extend `JetleafRepository<T, ID>`. Custom query methods are derived from their names, and methods call `query()` or `queryList()`.

```dart title="lib/src/repositories/article_repository.dart"
import 'package:jetleaf_data/jetleaf_data.dart';
import '../models/article.dart';

@Repository()
class ArticleRepository extends JetleafRepository<Article, String> {
  Future<Article?> findBySlug(String slug) async => query();

  Future<bool> existsBySlug(String slug) async => query();

  Future<List<Article>> findByPublishedTrueOrderByCreatedAtDesc() async =>
      queryList();

  @Query('UPDATE articles SET published = :published WHERE id = :id', nativeQuery: true)
  @Modifying(clearAutomatically: true)
  Future<int> setPublished(
    @Param('id') String id,
    @Param('published') bool published,
  ) async =>
      query();
}
```

```dart title="lib/src/repositories/comment_repository.dart"
import 'package:jetleaf_data/jetleaf_data.dart';
import '../models/comment.dart';

@Repository()
class CommentRepository extends JetleafRepository<Comment, String> {
  Future<List<Comment>> findByArticleIdOrderByCreatedAtAsc(String articleId) async =>
      queryList();
}
```

Inherited methods such as `save`, `findById`, `findPage`, `deleteById`, and `count` come from `JetleafRepository`, so you only declare the queries specific to your domain.

## 5. Put use cases in a service

The service owns business rules and transaction boundaries. Controllers stay thin.

```dart title="lib/src/services/blog_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

import '../models/article.dart';
import '../models/article_dto.dart';
import '../models/comment.dart';
import '../repositories/article_repository.dart';
import '../repositories/comment_repository.dart';

@Service()
class BlogService {
  final ArticleRepository _articles;
  final CommentRepository _comments;

  BlogService(this._articles, this._comments);

  Future<Page<Article>> list(Pageable pageable) => _articles.findPage(pageable);

  Future<List<Article>> published() =>
      _articles.findByPublishedTrueOrderByCreatedAtDesc();

  Future<Article> getBySlug(String slug) async {
    final article = await _articles.findBySlug(slug);
    if (article == null) {
      throw NotFoundException('No article with slug "$slug"');
    }
    return article;
  }

  @Transactional()
  Future<Article> create(CreateArticle draft) async {
    if (await _articles.existsBySlug(draft.slug)) {
      throw ConflictException('Slug "${draft.slug}" is already taken');
    }

    final article = Article.draft(
      title: draft.title,
      slug: draft.slug,
      body: draft.body,
      published: draft.published,
    );
    return _articles.save(article);
  }

  @Transactional()
  Future<Article> update(String slug, UpdateArticle draft) async {
    final article = await getBySlug(slug);
    article.title = draft.title ?? article.title;
    article.body = draft.body ?? article.body;
    article.published = draft.published ?? article.published;
    return _articles.save(article);
  }

  @Transactional()
  Future<void> delete(String slug) async {
    final article = await getBySlug(slug);
    final comments = await _comments.findByArticleIdOrderByCreatedAtAsc(article.id!);
    if (comments.isNotEmpty) {
      await _comments.deleteAll(comments);
    }
    await _articles.deleteById(article.id!);
  }

  Future<List<Comment>> comments(String slug) async {
    final article = await getBySlug(slug);
    return _comments.findByArticleIdOrderByCreatedAtAsc(article.id!);
  }

  @Transactional()
  Future<Comment> addComment(String slug, CreateComment draft) async {
    final article = await getBySlug(slug);
    final comment = Comment()
      ..articleId = article.id!
      ..author = draft.author
      ..body = draft.body;
    return _comments.save(comment);
  }
}
```

- Writes are wrapped in `@Transactional()` so the lookup, uniqueness check, and save commit or roll back as one unit.
- Reads that do not write can be marked `@Transactional(readOnly: true)` when they issue multiple queries.
- Throwing an `HttpException` (such as `NotFoundException` or `ConflictException`) rolls the transaction back and lets the exception advice choose the response.

## 6. Write the controller

```dart title="lib/src/controllers/article_controller.dart"
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_validation/jetleaf_validation.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import '../models/article.dart';
import '../models/article_dto.dart';
import '../models/article_page.dart';
import '../models/comment.dart';
import '../services/blog_service.dart';

@RestController('/api/articles')
class ArticleController {
  final BlogService _blog;

  const ArticleController(this._blog);

  @GetMapping()
  Future<ArticlePage> list(
    @RequestParam(value: 'page', required: false, defaultValue: '0') int page,
    @RequestParam(value: 'size', required: false, defaultValue: '20') int size,
  ) async {
    final safeSize = size < 1 ? 1 : (size > 100 ? 100 : size);
    final pageable = PageRequest(
      page < 0 ? 0 : page,
      safeSize,
      Sort.by([SortOrder.desc('createdAt')]),
    );
    return ArticlePage.from(await _blog.list(pageable));
  }

  @GetMapping(path: '/published')
  Future<List<Article>> published() => _blog.published();

  @GetMapping(path: '/{slug}')
  Future<Article> get(@PathVariable(value: 'slug') String slug) =>
      _blog.getBySlug(slug);

  @PostMapping()
  Future<ResponseBody<Article>> create(
    @RequestBody() @Validated() CreateArticle draft,
  ) async {
    final article = await _blog.create(draft);
    return ResponseBody.of(HttpStatus.CREATED, article);
  }

  @PutMapping(path: '/{slug}')
  Future<Article> update(
    @PathVariable(value: 'slug') String slug,
    @RequestBody() @Validated() UpdateArticle draft,
  ) =>
      _blog.update(slug, draft);

  @DeleteMapping(path: '/{slug}')
  @ResponseStatus(HttpStatus.NO_CONTENT)
  Future<void> delete(@PathVariable(value: 'slug') String slug) =>
      _blog.delete(slug);

  @GetMapping(path: '/{slug}/comments')
  Future<List<Comment>> comments(@PathVariable(value: 'slug') String slug) =>
      _blog.comments(slug);

  @PostMapping(path: '/{slug}/comments')
  Future<ResponseBody<Comment>> addComment(
    @PathVariable(value: 'slug') String slug,
    @RequestBody() @Validated() CreateComment draft,
  ) async {
    final comment = await _blog.addComment(slug, draft);
    return ResponseBody.of(HttpStatus.CREATED, comment);
  }
}
```

Returned entities are serialized to JSON by Jetson through the web module's `HttpMessageConverter`s. `ResponseBody<T>` gives explicit control over the status code, and `@ResponseStatus` sets a default status for handlers that return a plain value.

## 7. Handle errors in one place

Map domain and framework exceptions to stable JSON payloads with `@RestControllerAdvice`.

```dart title="lib/src/controllers/api_exception_handler.dart"
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_validation/jetleaf_validation.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@RestControllerAdvice()
class ApiExceptionHandler {
  @ExceptionHandler([ClassType<NotFoundException>()])
  ResponseBody<Map<String, Object?>> notFound(NotFoundException ex) =>
      ResponseBody.of(HttpStatus.NOT_FOUND, {
        'error': 'not_found',
        'message': ex.message,
      });

  @ExceptionHandler([ClassType<ConflictException>()])
  ResponseBody<Map<String, Object?>> conflict(ConflictException ex) =>
      ResponseBody.of(HttpStatus.CONFLICT, {
        'error': 'conflict',
        'message': ex.message,
      });

  @ExceptionHandler([ClassType<ConstraintViolationException>()])
  ResponseBody<Map<String, Object?>> validation(ConstraintViolationException ex) =>
      ResponseBody.of(HttpStatus.UNPROCESSABLE_ENTITY, {
        'error': 'validation_failed',
        'violations': ex.report
            .getViolations()
            .map((violation) => violation.getMessage())
            .toList(),
      });
}
```

Every error response now has a stable shape. Add handlers for new domain exceptions here rather than repeating status logic in controllers.

## 8. Configure the database

Add the `DatabaseDialect` and a `DatabaseClient` (or `ConnectionPool`) as pods. The adapter that opens connections depends on your driver; here it is a PostgreSQL client built on a pool as shown in [Dialects](../data/dialects.md).

```dart title="lib/src/config/database_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data/postgres.dart';

@Configuration()
class DatabaseConfig {
  @Pod()
  DatabaseDialect dialect() => const PostgreSqlDialect();

  @Pod()
  ConnectionPool connectionPool() => DefaultConnectionPool(
        clientFactory: () async => PgDatabaseClient(await openConnection()),
        configuration: const PoolConfiguration(
          maxConnections: 20,
          connectionTimeout: Duration(seconds: 10),
        ),
      );
}
```

`PgDatabaseClient` and `openConnection()` represent your driver adapter (see [Dialects](../data/dialects.md#implementing-databaseclient)). Any `DatabaseClient` implementation works; the dialect decides how SQL is rendered for that engine.

Register the application class and start it:

```dart title="lib/src/blog_application.dart"
import 'package:jetleaf/jetleaf.dart';

@JetleafApplicationStarter()
class BlogApplication {}
```

The barrel file above already exports `blog_application.dart`. `@JetleafApplicationStarter()` enables component scanning for `@RestController`, `@Service`, `@Repository`, and `@Configuration` classes under the package.

Configure the application in `resources/application.yaml`:

```yaml title="resources/application.yaml"
server:
  port: 8080

jetleaf:
  profiles:
    active: dev
  data:
    ddl-auto: update
  jetson:
    pretty-print: true
```

For local development `ddl-auto: update` creates missing tables and indexes on startup. Use versioned migrations instead for production, as shown in the next step.

## 9. Replace automatic DDL with migrations

Once the schema stabilizes, turn off automatic DDL in production and apply versioned migrations:

```dart title="lib/src/migrations/create_blog_tables.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

final class CreateBlogTables extends Migration {
  const CreateBlogTables();

  @override
  MigrationVersion getVersion() => MigrationVersion.parse('V1__create_blog_tables');

  @override
  Future<void> up(MigrationOperations operations) async {
    await operations.execute('''
      CREATE TABLE articles (
        id VARCHAR(36) PRIMARY KEY,
        title VARCHAR(200) NOT NULL,
        slug VARCHAR(220) NOT NULL UNIQUE,
        body TEXT NOT NULL,
        published BOOLEAN NOT NULL DEFAULT FALSE,
        created_at TIMESTAMP,
        updated_at TIMESTAMP,
        version INTEGER DEFAULT 0
      )
    ''');
    await operations.execute('CREATE INDEX idx_articles_published_created_at ON articles (published, created_at)');

    await operations.execute('''
      CREATE TABLE comments (
        id VARCHAR(36) PRIMARY KEY,
        article_id VARCHAR(36) NOT NULL,
        author VARCHAR(120) NOT NULL,
        body TEXT NOT NULL,
        created_at TIMESTAMP
      )
    ''');
    await operations.execute('CREATE INDEX idx_comments_article_id_created_at ON comments (article_id, created_at)');
  }
}
```

Run migrations from a startup runner or an admin task using `MigrationRunner` with a `DatabaseClient` and the same dialect, then switch production configuration to:

```yaml title="resources/application-prod.yaml"
jetleaf:
  data:
    ddl-auto: validate
```

See [Migrations and schema management](../data/migrations.md) for `MigrationRunner.migrate`, checksum validation, and `SqlMigration`.

## 10. Run and exercise the API

Start the development manager:

```bash
jl dev
```

Or run the entry point directly:

```bash
dart run bin/main.dart
```

Create an article:

```bash
curl -i -X POST http://localhost:8080/api/articles \
  -H 'Content-Type: application/json' \
  -d '{"title":"Hello Jetleaf","slug":"hello-jetleaf","body":"Our first post.","published":true}'
```

```http
HTTP/1.1 201 Created
Content-Type: application/json

{"id":"...","title":"Hello Jetleaf","slug":"hello-jetleaf","body":"Our first post.","published":true,"createdAt":"...","updatedAt":"...","version":0}
```

List and fetch:

```bash
curl 'http://localhost:8080/api/articles?page=0&size=10'
curl http://localhost:8080/api/articles/hello-jetleaf
```

Trigger validation and conflict errors:

```bash
# 422 Unprocessable Entity — slug has uppercase letters and spaces
curl -i -X POST http://localhost:8080/api/articles \
  -H 'Content-Type: application/json' \
  -d '{"title":"Bad Slug","slug":"Not A Slug","body":"x"}'

# 409 Conflict — slug already exists
curl -i -X POST http://localhost:8080/api/articles \
  -H 'Content-Type: application/json' \
  -d '{"title":"Duplicate","slug":"hello-jetleaf","body":"duplicate"}'

# 404 Not Found
curl -i http://localhost:8080/api/articles/missing
```

Add a comment:

```bash
curl -i -X POST http://localhost:8080/api/articles/hello-jetleaf/comments \
  -H 'Content-Type: application/json' \
  -d '{"author":"Ada","body":"Great first post!"}'
```

## 11. Build for production AOT

Generate the production registry and wire the registrar into the entry point:

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:blog_api/_jetleaf/main.dart';
import 'package:blog_api/blog_api.dart';

Future<void> main(List<String> args) async {
  await JetleafApplication.run(
    BlogApplication(),
    args,
    aotRegistrar: registerGeneratedArtifacts,
  );
}
```

```bash
jl build
dart compile exe bin/main.dart -o build/blog_api
./build/blog_api --server.port=8080
```

## Next steps

- [Authentication](./authentication.md) — protect write endpoints with roles and JWT bearer tokens.
- [Testing](./testing.md) — write unit and end-to-end tests for the service and controller layers.
- [Deployment](./deployment.md) — profiles, containers, and production hardening.
- [Error handling](../web/error-handling.md) — exception resolvers, HTML error pages, and custom handlers.
- [Jetson](../ecosystem/jetson.md) — customize JSON field names and output.
