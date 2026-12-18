import type { Guide } from './guide-types';

export const guidesOne: Guide[] = [
  {
    slug: 'testing',
    title: 'Testing a Jetleaf application',
    desc: 'The three levels of Jetleaf tests: unit, container and HTTP, with complete files and the generated AOT registrar.',
    tags: ['Testing'],
    time: '40m',
    level: 'Intermediate',
    sections: [
      {
        id: 'what',
        title: 'What you are testing',
        body: [
          'A Jetleaf application can be tested at three levels. A unit test builds one class with fakes and checks its logic. A container test starts the real ApplicationContext and checks that pods wire together. An HTTP test calls a running server and checks the route, status and body.',
          'Each level catches a different mistake. Unit tests catch logic errors, container tests catch missing or ambiguous dependencies, and HTTP tests catch routing, serialization and filter problems. Use all three, but not for the same thing.',
        ],
      },
      {
        id: 'unit',
        title: 'Unit test',
        body: [
          'Constructor injection means you can build the object yourself. The fake is a small class that implements the dependency interface.',
        ],
        code: {
          filename: 'test/greeting_service_test.dart',
          code: `import 'package:my_app/greeting_service.dart';
import 'package:test/test.dart';

class FakeFormatter implements NameFormatter {
  @override
  String format(String name) => name;
}

void main() {
  test('greets with the configured prefix', () {
    final service = GreetingService(FakeFormatter());

    expect(service.greet('Ada'), 'Hello, Ada!');
  });
}`,
        },
        note:
          'If the test needs half the container to run, it is an integration test. Move it to the next level.',
      },
      {
        id: 'container',
        title: 'Container and HTTP test',
        body: [
          'Start the real application on an ephemeral port. Port 0 lets the operating system choose one, so parallel runs do not collide. Pass the generated registrar exactly as production does, then call the endpoint like a client.',
          'Always close the client and the context in tearDownAll, or the test process will stay alive.',
        ],
        code: {
          filename: 'test/article_api_test.dart',
          code: `import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/context.dart';
import 'package:my_app/_jetleaf/main.dart' show registerGeneratedArtifacts;
import 'package:my_app/main.dart' show MyApplication;
import 'package:test/test.dart';

void main() {
  late ConfigurableApplicationContext context;
  late Uri base;
  late HttpClient client;

  setUpAll(() async {
    final app = JetleafApplication(MyApplication())
      ..setBannerMode(BannerMode.OFF)
      ..setApplicationType(ApplicationType.WEB)
      ..setAotRegistrar(registerGeneratedArtifacts);

    context = (await app.create([
      '--server.host=127.0.0.1',
      '--server.port=0',
    ]))!;

    base = (context as ServerWebApplicationContext)
        .getWebServer()
        .getUri()!;
    client = HttpClient();
  });

  tearDownAll(() async {
    client.close();
    await context.close();
  });

  test('lists articles', () async {
    final request = await client.getUrl(base.resolve('/api/articles'));
    final response = await request.close();

    expect(response.statusCode, 200);
  });
}`,
        },
      },
      {
        id: 'profiles',
        title: 'Test profiles and data',
        body: [
          'Use a test profile and a disposable database. Override properties through the argument list, the same way production does.',
        ],
        code: {
          filename: 'test/profile_test.dart',
          code: `final context = await app.create([
  '--jetleaf.profiles.active=test',
  '--database.url=postgres://localhost:5432/app_test',
]);`,
        },
      },
      {
        id: 'generated',
        title: 'Tests need generated metadata',
        body: [
          'Annotations, proxies and constructor registries are generated. A test run without them fails in confusing ways, usually with a missing type or an uninstrumented method.',
        ],
        note:
          'Run `jl build --test` before `dart test`, or use `jl dev` and `jl test --all`.',
      },
      {
        id: 'ci',
        title: 'In CI',
        body: [
          'Generate test metadata, then run the suite. Treat a failed generation as a failed build, not as a flaky test.',
        ],
        code: {
          filename: 'terminal',
          language: 'bash',
          code: `jl build --test
dart test`,
        },
      },
    ],
    seeAlso: [
      { label: 'Lifecycle', to: '/docs/core-concepts/lifecycle' },
      { label: 'Configuration', to: '/guides/guide/configuration-profiles' },
    ],
  },
  {
    slug: 'cli-tool',
    title: 'Build a command-line tool',
    desc: 'Build a word-count CLI: ApplicationType.NONE, a runner, argument validation, exit codes and a native binary.',
    tags: ['CLI'],
    time: '25m',
    level: 'Beginner',
    sections: [
      {
        id: 'build',
        title: 'What you will build',
        body: [
          'A tool that reads a text file and prints the ten most common words. Running it without a file prints usage and exits with code 64.',
        ],
      },
      {
        id: 'entry',
        title: 'The entry point',
        body: [
          'A CLI app is a Jetleaf application without a web server. Implement CommandLineRunner and the arguments arrive as a list.',
          'ApplicationType is detected: WEB when jetleaf_web is present, NONE otherwise. You do not set it by hand unless you force a mode.',
        ],
        code: {
          filename: 'bin/main.dart',
          code: `import 'package:jetleaf/jetleaf.dart';

import '../lib/word_counter.dart';

@JetleafApplicationStarter()
class WordCountApplication implements CommandLineRunner {
  final WordCounter _counter;

  WordCountApplication(this._counter);

  @override
  Future<void> run(List<String> args) async {
    await _counter.run(args);
  }
}

void main(List<String> args) async {
  await JetleafApplication.run(WordCountApplication(), args);
}`,
        },
      },
      {
        id: 'command',
        title: 'The command',
        body: [
          'Validate arguments before doing work, and write errors to stderr.',
          'Use dart:io exitCode for a simple process result, or collect ExitCodeGenerator values through JetleafApplication.exit when you want the framework to compute it.',
        ],
        code: {
          filename: 'lib/word_counter.dart',
          code: `import 'dart:io';

import 'package:jetleaf/jetleaf.dart';

@Service()
class WordCounter {
  Future<void> run(List<String> args) async {
    if (args.isEmpty) {
      stderr.writeln('Usage: word_count <file>');
      exitCode = 64;
      return;
    }

    final text = await File(args.first).readAsString();
    final counts = <String, int>{};

    for (final word in text.toLowerCase().split(RegExp(r'[^a-z0-9]+'))) {
      if (word.isEmpty) continue;
      counts.update(word, (count) => count + 1, ifAbsent: () => 1);
    }

    final top = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    for (final entry in top.take(10)) {
      print('\${entry.value.toString().padLeft(4)}  \${entry.key}');
    }
  }
}`,
        },
      },
      {
        id: 'run',
        title: 'Run it',
        body: ['During development, use the resident manager or dart run.'],
        code: {
          filename: 'terminal',
          language: 'bash',
          code: `jl dev
jl run bin/main.dart README.md

# or
dart run bin/main.dart README.md`,
        },
      },
      {
        id: 'package',
        title: 'Package a binary',
        body: [
          'Generate the AOT registries, then compile. The binary runs without the Dart SDK.',
        ],
        code: {
          filename: 'terminal',
          language: 'bash',
          code: `jl build
dart compile exe bin/main.dart -o build/word_count
./build/word_count README.md`,
        },
      },
    ],
    seeAlso: [{ label: 'Tooling', to: '/tooling' }],
  },
  {
    slug: 'database-setup',
    title: 'Connect a database',
    desc: 'Register a dialect and a client, choose a ddl-auto mode, map an entity and use a transaction.',
    tags: ['Data'],
    time: '35m',
    level: 'Intermediate',
    sections: [
      {
        id: 'dialect',
        title: 'Register the dialect',
        body: [
          'Jetleaf Data ships dialects, not database drivers. Register a DatabaseDialect as a pod, and import only the dialect library you use.',
          'Dialects are isolated by import. A MongoDB app never sees PostgreSQL symbols.',
        ],
        code: {
          filename: 'lib/database_config.dart',
          code: `import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data/postgres.dart';

@Configuration()
class DatabaseConfig {
  @Pod()
  DatabaseDialect dialect() => const PostgreSqlDialect();
}`,
        },
      },
      {
        id: 'client',
        title: 'Bring a client',
        body: [
          'The dialect renders SQL; the client executes it. Register a DatabaseClient or ConnectionPool from the driver you use, such as a package client for PostgreSQL, MySQL or SQLite. Jetleaf does not ship one.',
          'When a ConnectionFactory pod exists, Jetleaf creates a DataSourceTransactionManager automatically. Otherwise register a PlatformTransactionManager yourself.',
        ],
      },
      {
        id: 'schema',
        title: 'Choose a schema mode',
        body: [
          'Set `jetleaf.data.ddl-auto` explicitly. The effective default is `update` when a client and dialect exist, which is convenient locally and unsafe in production.',
          'Use `validate` or `none` in production, and apply versioned migrations as a release step.',
        ],
        code: {
          filename: 'resources/application.yaml',
          language: 'yaml',
          code: `jetleaf:
  data:
    ddl-auto: validate`,
        },
      },
      {
        id: 'entity',
        title: 'Map an entity and a repository',
        body: [
          'Repositories derive queries from method names. Call `query()` or `queryList()` in the method body.',
          'Inherited methods cover save, findById, paging, deletion and counts.',
        ],
        code: {
          filename: 'lib/user_repository.dart',
          code: `import 'package:jetleaf_data/jetleaf_data.dart';

@Entity()
@Table(name: 'users')
class User {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(nullable: false, unique: true)
  String email = '';
}

@Repository()
class UserRepository extends JetleafRepository<User, String> {
  Future<User?> findByEmail(String email) async => query();
}`,
        },
      },
      {
        id: 'transaction',
        title: 'Wrap writes in a transaction',
        body: [
          'A repository call is one statement. A use case that reads, decides and writes needs a transaction boundary.',
        ],
        code: {
          filename: 'lib/user_service.dart',
          code: `import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

@Service()
class UserService {
  final UserRepository _users;

  UserService(this._users);

  @Transactional()
  Future<User> register(String email) async {
    final existing = await _users.findByEmail(email);
    if (existing != null) throw ConflictException(email);
    return _users.save(User()..email = email);
  }
}`,
        },
      },
    ],
    seeAlso: [{ label: 'Data', to: '/data' }],
  },
  {
    slug: 'caching-rate-limiting',
    title: 'Caching and rate limiting',
    desc: 'Enable jetleaf_resource, cache a lookup, evict on writes and limit an endpoint.',
    tags: ['Ecosystem'],
    time: '30m',
    level: 'Intermediate',
    sections: [
      {
        id: 'enable',
        title: 'Enable the module',
        body: [
          'The annotations do nothing until the module is enabled. @EnableResource() imports its configuration.',
          'Because the interceptors are generated, run jl build after enabling it or changing an annotation.',
        ],
        code: {
          filename: 'lib/app.dart',
          code: `import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_resource/jetleaf_resource.dart';

@EnableResource()
@JetleafApplicationStarter()
class App {}`,
        },
      },
      {
        id: 'cache',
        title: 'Cache a lookup',
        body: [
          'Annotate the method that computes the value. The cache name is the first argument, and ttl bounds how long an entry lives.',
          'The key is derived from the method and its arguments by default. Register a custom KeyGenerator when that is not specific enough.',
        ],
        code: {
          filename: 'lib/product_service.dart',
          code: `import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_resource/jetleaf_resource.dart';

@Service()
class ProductService {
  final ProductRepository _repository;

  ProductService(this._repository);

  @Cacheable({'products'}, ttl: Duration(minutes: 10))
  Future<Product?> find(String id) => _repository.findById(id);

  @CacheEvict({'products'}, allEntries: true)
  Future<void> save(Product product) => _repository.save(product);
}`,
        },
      },
      {
        id: 'rate',
        title: 'Limit a call',
        body: [
          'The limit applies per identifier in a fixed window. Handle RateLimitExceededException in your advice for a custom response.',
        ],
        code: {
          filename: 'lib/public_api.dart',
          code: `@RateLimit({'public-api'}, limit: 100, window: Duration(minutes: 1))
Future<Page<Product>> list(Pageable pageable) => _repository.findAll(pageable);`,
        },
      },
      {
        id: 'storage',
        title: 'Use shared storage in production',
        body: [
          'The default cache and rate-limit storage live in the process. With more than one instance, each has its own counters and cache.',
          'Back them with a shared store such as Redis through CacheConfigurer and RateLimitConfigurer.',
        ],
      },
      {
        id: 'verify',
        title: 'Verify it',
        body: [
          'Call the cached method twice and watch the first call hit the repository. Then clear the cache and confirm it is queried again. For the limit, send requests until the window rejects one.',
        ],
      },
    ],
    seeAlso: [{ label: 'Resource reference', to: '/docs/ecosystem/resource' }],
  },
  {
    slug: 'flutter-sharing',
    title: 'Share code with Flutter',
    desc: 'A workspace where a Jetleaf API and a Flutter app share models, an API client and contracts.',
    tags: ['Dart', 'Flutter'],
    time: '25m',
    level: 'Beginner',
    sections: [
      {
        id: 'layout',
        title: 'Use a workspace',
        body: [
          'Put the shared code in its own package. The server and the app both depend on it, and neither depends on the other.',
          'A Dart pub workspace keeps one lockfile and one resolution across all three.',
        ],
        code: {
          filename: 'workspace layout',
          language: 'bash',
          code: `workspace/
├── shared/    # pure Dart
├── server/    # Jetleaf
└── app/       # Flutter`,
        },
      },
      {
        id: 'model',
        title: 'Share the model',
        body: [
          'A plain Dart class with no framework imports works on both sides. The JSON shape is defined once, so a field rename breaks both builds.',
        ],
        code: {
          filename: 'shared/lib/article.dart',
          code: `class Article {
  final String id;
  final String title;

  const Article({required this.id, required this.title});

  factory Article.fromJson(Map<String, Object?> json) => Article(
        id: json['id'] as String,
        title: json['title'] as String,
      );

  Map<String, Object?> toJson() => {'id': id, 'title': title};
}`,
        },
      },
      {
        id: 'client',
        title: 'Share the API client',
        body: [
          'If the client only uses a platform-agnostic HTTP package, it can live in shared too. Keep the base URL a parameter so the app and tests can point elsewhere.',
        ],
        code: {
          filename: 'shared/lib/article_api.dart',
          code: `import 'dart:convert';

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
}`,
        },
      },
      {
        id: 'test',
        title: 'Test it without Flutter',
        body: [
          'A shared package is testable with plain dart test. That is the proof it does not depend on Flutter or Jetleaf.',
        ],
        code: {
          filename: 'shared/test/article_test.dart',
          language: 'bash',
          code: `cd shared
dart test`,
        },
      },
      {
        id: 'rule',
        title: 'The rule',
        body: [
          'Shared code must not know which side it is on. If it needs a database, a file system, a widget or a plugin, it belongs to the server or the app.',
          'Check it by asking whether the package could run in a pure Dart test with no Flutter and no Jetleaf dependency. If not, it is in the wrong place.',
        ],
      },
    ],
    seeAlso: [{ label: 'Dart and Flutter', to: '/flutter' }],
  },
  {
    slug: 'configuration-profiles',
    title: 'Configuration and profiles',
    desc: 'Layer application.yaml with profile files, bind typed properties, inject them and override them from the command line.',
    tags: ['Configuration'],
    time: '30m',
    level: 'Beginner',
    sections: [
      {
        id: 'build',
        title: 'What you will build',
        body: [
          'A service that reads `app.name`, `app.page-size` and a database URL from configuration, with different values in dev and prod.',
        ],
      },
      {
        id: 'files',
        title: 'Files and profiles',
        body: [
          'Keep shared keys in `application.yaml` and per-environment keys in `application-<profile>.yaml`. Activate a profile from the file or the command line.',
          'Profile files are merged over the base file key by key. They do not replace the whole document.',
        ],
        code: {
          filename: 'resources/application.yaml',
          language: 'yaml',
          code: `server:
  port: 8080

app:
  name: Jetleaf API
  page-size: 20

jetleaf:
  profiles:
    active: dev`,
        },
      },
      {
        id: 'binding',
        title: 'Bind and inject typed properties',
        body: [
          'Group related keys in a `@ConfigurationProperty` class. Fields bind to kebab-case keys by convention, and relaxed matching accepts camelCase or snake_case.',
          'Set `validate: true` when a missing value should fail startup instead of producing a null at request time.',
        ],
        code: {
          filename: 'lib/app_properties.dart',
          code: `import 'package:jetleaf/jetleaf.dart';

@ConfigurationProperty(prefix: 'app', validate: true)
class AppProperties {
  late String name;
  int pageSize = 20;
}

@Service()
class ArticleService {
  final AppProperties _config;
  final ArticleRepository _repository;

  ArticleService(this._config, this._repository);

  Future<Page<Article>> latest() =>
      _repository.latest(_config.pageSize);
}`,
        },
      },
      {
        id: 'precedence',
        title: 'Know the precedence',
        body: [
          'Command-line arguments win, then system properties, then environment variables, then profile files, then the base file, then defaults.',
          'When a value surprises you, override it explicitly once instead of guessing which source won.',
        ],
        code: {
          filename: 'terminal',
          language: 'bash',
          code: `dart run bin/main.dart \
  --app.page-size=2 \
  --jetleaf.profiles.active=prod`,
        },
      },
      {
        id: 'secrets',
        title: 'Keep secrets out of files',
        body: [
          'API keys and database passwords belong in the environment, read with `Env<T>` or injected through `@Value`. A committed application-prod.yaml with a password is a leak.',
        ],
      },
      {
        id: 'testing',
        title: 'Override in tests',
        body: [
          'Command-line arguments have the highest precedence, so a test can override any property without a new file.',
        ],
        code: {
          filename: 'test/config_test.dart',
          code: `final context = await app.create([
  '--server.port=0',
  '--app.page-size=5',
]);`,
        },
      },
    ],
    seeAlso: [{ label: 'Platform overview', to: '/platform' }],
  },
  {
    slug: 'jtl-views',
    title: 'Server-rendered pages with JTL',
    desc: 'Build a page from a controller through a PageView to a JTL template, with the template, the controller and the escaping rules.',
    tags: ['Web', 'Templates'],
    time: '35m',
    level: 'Intermediate',
    sections: [
      {
        id: 'build',
        title: 'What you will build',
        body: [
          'A page at `/articles` that lists the latest articles. A controller fetches them, a PageView names the template and passes the model, and a JTL template renders the HTML.',
          'Templates live under `resources/templates` in this example. The template path in PageView is what the engine resolves.',
        ],
      },
      {
        id: 'template',
        title: 'The template',
        body: [
          '`{{ value }}` interpolates and HTML-escapes. `{{#each list}}` loops and `{{#if flag}}` branches. Inside a loop, `@index`, `@first` and `@last` are available.',
          'Keep templates presentational. Compute decisions in the controller and pass the result.',
        ],
        code: {
          filename: 'resources/templates/articles.jtl',
          language: 'html',
          code: `<!DOCTYPE html>
<html>
<head><title>{{title}}</title></head>
<body>
  <h1>{{title}}</h1>
  <ul>
  {{#each articles}}
    <li><a href="/articles/{{id}}">{{title}}</a></li>
  {{/each}}
  </ul>
</body>
</html>`,
        },
      },
      {
        id: 'controller',
        title: 'The controller',
        body: [
          '`@Controller` marks a view-returning handler. PageView takes the template path, and addAttribute fills the model.',
          'Use `@RestController` when the client expects serialized data instead. Choose the controller type by the response, not by habit.',
        ],
        code: {
          filename: 'lib/article_controller.dart',
          code: `import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@Controller()
class ArticleController {
  final ArticleService _articles;

  ArticleController(this._articles);

  @GetMapping(path: '/articles')
  Future<PageView> list() async {
    final articles = await _articles.latest(limit: 5);
    return PageView('templates/articles')
      ..addAttribute('title', 'Articles')
      ..addAttribute('articles', articles);
  }
}`,
        },
      },
      {
        id: 'webview',
        title: 'Or map a view class',
        body: [
          'A `@WebView` class owns its route. Extend RenderableWebView when the page is backed by a template, or RenderableView when you want to return HTML directly.',
          'The route is mapped with GET by default. Pass the method as the third argument for anything else.',
        ],
        code: {
          filename: 'lib/forgot_password_view.dart',
          code: `@WebView('/forgot-password/{email}')
final class ForgotPasswordView extends RenderableWebView {
  @override
  Future<PageView> render(ViewContext context) async {
    final email = context.getPathVariable('email') ?? '';
    return PageView('templates/forgot-password')
      ..addAttribute('email', email);
  }
}`,
        },
      },
      {
        id: 'security',
        title: 'Escaping, filters and assets',
        body: [
          'Values are HTML-escaped by default. Do not bypass that for untrusted input.',
          'Filters transform values, for example `{{ price | currency }}`. Register custom filters on the template engine.',
          'Static CSS and images are served from your resources or a reverse proxy, not through a view.',
        ],
      },
    ],
    seeAlso: [{ label: 'Web', to: '/web' }],
  },
  {
    slug: 'rest-client',
    title: 'Consume another API',
    desc: 'Inject RestClient, call an API with URL templates, map errors and decide where retries belong.',
    tags: ['Web', 'Integration'],
    time: '20m',
    level: 'Intermediate',
    sections: [
      {
        id: 'build',
        title: 'What you will build',
        body: [
          'A client for a directory API that looks up a user by id and returns null for a missing user.',
        ],
      },
      {
        id: 'client',
        title: 'The client',
        body: [
          'Inject RestClient and build a request. Template variables are named, and the extractor decides how the response becomes a value.',
          'Keep one class per remote service. That is where the base URL, headers and error mapping live.',
        ],
        code: {
          filename: 'lib/directory_client.dart',
          code: `import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@Service()
class DirectoryClient {
  final RestClient _rest;

  DirectoryClient(this._rest);

  Future<DirectoryUser?> lookup(String id) async {
    return _rest.get()
        .uri('https://directory.internal/users/{id}', variables: {'id': id})
        .execute((response) async =>
            DirectoryUser.fromJson(await response.json()));
  }
}`,
        },
      },
      {
        id: 'errors',
        title: 'Handle non-2xx responses',
        body: [
          'Do not assume a successful response. Map the status and the body to a domain exception, and decide whether the call is retryable.',
          'A 500 from a flaky dependency is retryable. A 400 from your own bad payload is not.',
        ],
      },
      {
        id: 'retry',
        title: 'Retry at the right layer',
        body: [
          'Put `@Retryable` on the service method, not on the HTTP client, and only for idempotent operations. Retrying a payment without an idempotency key is how you charge twice.',
        ],
      },
      {
        id: 'config',
        title: 'Timeouts and defaults',
        body: [
          '`RestConfig` controls connection timeout, idle timeout, user agent and the maximum connections per host. Register your own RestClient pod if the defaults are wrong for the service.',
        ],
      },
    ],
    seeAlso: [{ label: 'Web', to: '/web' }],
  },
  {
    slug: 'scheduling-tasks',
    title: 'Scheduling tasks',
    desc: 'Enable scheduling and run a method every five seconds with @Scheduled.',
    tags: ['Scheduling'],
    time: '20m',
    level: 'Beginner',
    sections: [
      {
        id: 'build',
        title: 'What you will build',
        body: [
          'An application that prints the current time every five seconds with @Scheduled. It runs as a CLI application, so no web server is involved.',
          'The same annotation works in a web service. Scheduling is a container feature, not a web feature.',
        ],
      },
      {
        id: 'project',
        title: 'Set up the project',
        body: ['Create a console package and add Jetleaf with the scheduling module.'],
        code: {
          filename: 'terminal',
          language: 'bash',
          code: `dart create -t console scheduling_tasks
cd scheduling_tasks
dart pub add jetleaf jetleaf_scheduling`,
        },
      },
      {
        id: 'enable',
        title: 'Enable scheduling',
        body: [
          'Scheduling is not on by default. Annotate the application class with @EnableScheduling(). The scheduler starts with the context.',
        ],
        code: {
          filename: 'bin/main.dart',
          code: `import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_scheduling/jetleaf_scheduling.dart';

@EnableScheduling()
@JetleafApplicationStarter()
class SchedulingApplication {}

void main(List<String> args) async {
  await JetleafApplication.run(SchedulingApplication(), args);
}`,
        },
      },
      {
        id: 'task',
        title: 'Create a scheduled task',
        body: [
          'Add a service with one method annotated with @Scheduled. The method can be synchronous or return a Future.',
          'fixedRate measures the interval between the start of one run and the start of the next, regardless of how long the method takes.',
        ],
        code: {
          filename: 'lib/scheduled_tasks.dart',
          code: `@Service()
class ScheduledTasks {
  final Log _log = LogFactory.getLog('scheduled-tasks');

  @Scheduled(fixedRate: Duration(seconds: 5))
  void reportCurrentTime() {
    _log.info('The time is now \${DateTime.now().toIso8601String()}');
  }
}`,
        },
        note:
          'Exactly one of `fixedRate`, `fixedDelay`, `cron` or `type` must be set. Add `zone` when a cron expression should use a specific IANA timezone.',
      },
      {
        id: 'run',
        title: 'Run the application',
        body: ['Run the entry point directly, or use the resident manager.'],
        code: {
          filename: 'terminal',
          language: 'bash',
          code: `jl dev
jl run bin/main.dart

# or without the resident manager
dart run bin/main.dart`,
        },
      },
      {
        id: 'triggers',
        title: 'Choose a trigger',
        body: ['The annotation accepts the same options as the scheduler.'],
        table: {
          head: ['Option', 'Meaning'],
          rows: [
            ['fixedRate', 'Interval between the start of one run and the start of the next.'],
            ['fixedDelay', 'Interval after the previous run finishes.'],
            ['cron', 'Six-field cron expression: second, minute, hour, day, month, weekday.'],
            ['type', 'A predefined CronType such as hourly or daily.'],
            ['zone', 'IANA timezone used to evaluate the schedule.'],
          ],
        },
      },
      {
        id: 'overlap',
        title: 'Overlap and multiple instances',
        body: [
          'fixedRate does not wait for the previous run to finish. If a run can take longer than the interval, use fixedDelay or guard the work with a lock.',
          'In a multi-replica deployment every instance schedules the same task unless you coordinate it. Run the scheduler on one instance or take a database lock.',
        ],
        note:
          'For one-at-a-time work, a database lock or an external queue is safer than hoping the runs do not overlap.',
      },
    ],
    seeAlso: [
      { label: 'Scheduling reference', to: '/docs/ecosystem/scheduling' },
      { label: 'Retry', to: '/docs/ecosystem/retry' },
    ],
  },
];
