import type { Guide } from './guide-types';

export const guidesOne: Guide[] = [
  {
    slug: 'testing',
    title: 'Testing a Jetleaf application',
    desc: 'Unit tests, container tests and real HTTP tests, with the generated AOT registrar.',
    tags: ['Testing'],
    time: '30m',
    level: 'Intermediate',
    sections: [
      {
        id: 'unit',
        title: 'Unit tests',
        body: [
          'Constructor injection means most components can be tested without a container. Build the object with fakes and call it.',
        ],
        code: {
          filename: 'test/greeting_service_test.dart',
          code: `test('greets with the configured prefix', () {
  final service = GreetingService(FakeFormatter());

  expect(service.greet('Ada'), 'Hello, Ada!');
});`,
        },
      },
      {
        id: 'container',
        title: 'Container and HTTP tests',
        body: [
          'For wiring and routing, start the real application on an ephemeral port and call it over HTTP.',
        ],
        code: {
          filename: 'test/app_test.dart',
          code: `final app = JetleafApplication(MyApplication())
  ..setBannerMode(BannerMode.OFF)
  ..setAotRegistrar(registerGeneratedArtifacts);

final context = await app.create([
  '--server.host=127.0.0.1',
  '--server.port=0',
]);

final uri = (context as ServerWebApplicationContext)
    .getWebServer()
    .getUri();`,
        },
        note:
          'Tests need the generated metadata. Run `jl build --test` before `dart test`, or use `jl dev` and `jl test --all`.',
      },
    ],
    seeAlso: [{ label: 'Lifecycle', to: '/docs/core-concepts/lifecycle' }],
  },
  {
    slug: 'cli-tool',
    title: 'Build a command-line tool',
    desc: 'Use ApplicationType.NONE, run arguments through a runner, return exit codes and compile a native binary.',
    tags: ['CLI'],
    time: '20m',
    level: 'Beginner',
    sections: [
      {
        id: 'entry',
        title: 'The entry point',
        body: [
          'A CLI app is a Jetleaf application without a web server. Implement `CommandLineRunner`, and the parsed arguments arrive as a list.',
        ],
        code: {
          filename: 'bin/main.dart',
          code: `@JetleafApplicationStarter()
class MyApplication implements CommandLineRunner {
  final ReportService _reports;

  MyApplication(this._reports);

  @override
  Future<void> run(List<String> args) async {
    await _reports.generate(args);
  }
}

void main(List<String> args) async {
  await JetleafApplication.run(MyApplication(), args);
}`,
        },
      },
      {
        id: 'exit',
        title: 'Exit codes',
        body: [
          'Return a non-zero code when the job fails. `ExitCodeGenerator` results are collected by `JetleafApplication.exit`.',
        ],
        code: {
          filename: 'lib/import_failure.dart',
          code: `class ImportFailure implements ExitCodeGenerator {
  @override
  int getExitCode() => 2;
}

// await JetleafApplication.exit(context, [ImportFailure()]);`,
        },
      },
      {
        id: 'build',
        title: 'Build the binary',
        body: [
          'Generate the AOT registries, then compile a self-contained executable.',
        ],
        code: {
          filename: 'terminal',
          language: 'bash',
          code: `jl build
dart compile exe bin/main.dart -o build/my_tool
./build/my_tool --help`,
        },
      },
    ],
    seeAlso: [{ label: 'Tooling', to: '/tooling' }],
  },
  {
    slug: 'database-setup',
    title: 'Connect a database',
    desc: 'Register a dialect and a client, choose a ddl-auto mode, and run your first repository.',
    tags: ['Data'],
    time: '30m',
    level: 'Intermediate',
    sections: [
      {
        id: 'pods',
        title: 'Register the dialect and client',
        body: [
          'Jetleaf Data ships dialects, not database drivers. Register a `DatabaseDialect` and a `DatabaseClient` or `ConnectionPool` from your driver as pods.',
        ],
        code: {
          filename: 'lib/database_config.dart',
          code: `@Configuration()
class DatabaseConfig {
  @Pod()
  DatabaseDialect dialect() => const PostgreSqlDialect();
}`,
        },
        note:
          'Most applications import one dialect library: `package:jetleaf_data/postgres.dart`, `mysql.dart`, `sqlite.dart` or `mongo.dart`.',
      },
      {
        id: 'schema',
        title: 'Choose a schema mode',
        body: [
          'Set `jetleaf.data.ddl-auto` explicitly. The effective default is `update` when a client and dialect exist, which is convenient locally and unsafe in production.',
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
        id: 'repository',
        title: 'Use a repository',
        body: [
          'Repositories derive queries from method names. Call `query()` or `queryList()` in the method body.',
        ],
        code: {
          filename: 'lib/user_repository.dart',
          code: `@Repository()
class UserRepository extends JetleafRepository<User, String> {
  Future<User?> findByEmail(String email) async => query();
}`,
        },
      },
    ],
    seeAlso: [{ label: 'Dialects', to: '/data' }],
  },
  {
    slug: 'caching-rate-limiting',
    title: 'Caching and rate limiting',
    desc: 'Enable jetleaf_resource, then use @Cacheable, @CachePut, @CacheEvict and @RateLimit.',
    tags: ['Ecosystem'],
    time: '25m',
    level: 'Intermediate',
    sections: [
      {
        id: 'enable',
        title: 'Enable the module',
        body: [
          'The annotations do nothing until the module is enabled. `@EnableResource()` imports its configuration.',
        ],
        code: {
          filename: 'lib/app.dart',
          code: `@EnableResource()
@JetleafApplicationStarter()
class App {}`,
        },
      },
      {
        id: 'cache',
        title: 'Cache a result',
        body: [
          'Annotate the method that computes the value. Evict when the underlying data changes.',
        ],
        code: {
          filename: 'lib/product_service.dart',
          code: `@Cacheable({'products'}, ttl: Duration(minutes: 10))
Future<Product> find(String id) async => _repository.findById(id);

@CacheEvict({'products'}, allEntries: true)
Future<void> save(Product product) async => _repository.save(product);`,
        },
      },
      {
        id: 'rate',
        title: 'Limit a call',
        body: [
          'The limit applies per identifier in a fixed window. Handle `RateLimitExceededException` in your advice if you want a custom response.',
        ],
        code: {
          filename: 'lib/public_api.dart',
          code: `@RateLimit({'public-api'}, limit: 100, window: Duration(minutes: 1))
Future<Page<Product>> list(Pageable pageable) async => _repository.findAll(pageable);`,
        },
        note:
          'Both features need generated metadata. Run `jl build` after adding or changing the annotations.',
      },
    ],
    seeAlso: [{ label: 'Resource reference', to: '/docs/ecosystem/resource' }],
  },
  {
    slug: 'flutter-sharing',
    title: 'Share code with Flutter',
    desc: 'Structure a workspace so a Jetleaf API and a Flutter app share models, validation and contracts.',
    tags: ['Dart', 'Flutter'],
    time: '20m',
    level: 'Beginner',
    sections: [
      {
        id: 'layout',
        title: 'Use a workspace',
        body: [
          'Put the shared code in its own package. The server and the app both depend on it, and neither depends on the other.',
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
          'A plain Dart class with no framework imports works on both sides.',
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
}`,
        },
      },
      {
        id: 'rule',
        title: 'The rule',
        body: [
          'Shared code must not know which side it is on. If it needs a database, a file system, a widget or a plugin, it belongs to the server or the app.',
        ],
      },
    ],
    seeAlso: [{ label: 'Dart and Flutter', to: '/flutter' }],
  },
  {
    slug: 'configuration-profiles',
    title: 'Configuration and profiles',
    desc: 'Layer application.yaml with profile files, bind typed properties and override them from the command line.',
    tags: ['Configuration'],
    time: '25m',
    level: 'Beginner',
    sections: [
      {
        id: 'files',
        title: 'Files and profiles',
        body: [
          'Keep shared keys in `application.yaml` and per-environment keys in `application-<profile>.yaml`. Activate a profile from the file or the command line.',
        ],
        code: {
          filename: 'resources/application.yaml',
          language: 'yaml',
          code: `server:
  port: 8080

jetleaf:
  profiles:
    active: dev`,
        },
      },
      {
        id: 'binding',
        title: 'Bind typed properties',
        body: [
          'Group related keys in a `@ConfigurationProperty` class. Fields bind to kebab-case keys by convention.',
        ],
        code: {
          filename: 'lib/app_properties.dart',
          code: `@ConfigurationProperty(prefix: 'app')
class AppProperties {
  late String name;
  int pageSize = 20;
}`,
        },
      },
      {
        id: 'precedence',
        title: 'Know the precedence',
        body: [
          'Command-line arguments win, then system properties, then environment variables, then profile files, then the base file, then defaults.',
        ],
        note:
          "Inject single values with `@Value('#{app.name:Jetleaf}')` when a whole class is overkill.",
      },
    ],
    seeAlso: [{ label: 'Platform overview', to: '/platform' }],
  },
  {
    slug: 'jtl-views',
    title: 'Server-rendered pages with JTL',
    desc: 'Return HTML from a Jetleaf controller with the Jetleaf Template Language.',
    tags: ['Web', 'Templates'],
    time: '30m',
    level: 'Intermediate',
    sections: [
      {
        id: 'template',
        title: 'Write the template',
        body: [
          'JTL uses double braces for values, `{{#if}}` for conditionals and `{{#each}}` for loops. Inside a loop, `@index`, `@first` and `@last` are available.',
        ],
        code: {
          filename: 'templates/articles.jtl',
          language: 'html',
          code: `<h1>{{title}}</h1>

<ul>
  {{#each articles}}
    <li><a href="/articles/{{slug}}">{{title}}</a></li>
  {{/each}}
</ul>`,
        },
      },
      {
        id: 'controller',
        title: 'Return a view',
        body: [
          'Use `@Controller` for handlers that return views, and `@WebView(route, ignoreContextPath, method)` to map the route. Return a view name or a renderable value.',
        ],
        note:
          '`@RestController` serializes its return value instead. Choose the controller type by what the client expects.',
      },
      {
        id: 'filters',
        title: 'Filters and escaping',
        body: [
          'JTL supports filters registered on its filter registry. Register your own formatter if the built-in set is not enough.',
        ],
      },
    ],
    seeAlso: [{ label: 'Web', to: '/web' }],
  },
  {
    slug: 'rest-client',
    title: 'Consume another API',
    desc: 'Use the injected RestClient with URL templates, interceptors, timeouts and explicit error handling.',
    tags: ['Web', 'Integration'],
    time: '20m',
    level: 'Intermediate',
    sections: [
      {
        id: 'call',
        title: 'Make the call',
        body: [
          'Inject `RestClient` and build a request. The template variables are named, and the extractor decides how the response becomes a value.',
        ],
        code: {
          filename: 'lib/directory_client.dart',
          code: `@Service()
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
        id: 'config',
        title: 'Timeouts and defaults',
        body: [
          '`RestConfig` controls connection timeout, idle timeout, user agent and the maximum connections per host. Register your own `RestClient` pod if the defaults are wrong for the service.',
        ],
      },
      {
        id: 'errors',
        title: 'Handle non-2xx responses',
        body: [
          'Do not assume a successful response. Map the status and the body to a domain exception, and decide whether the call is retryable.',
        ],
        note:
          'For transient failures, put `@Retryable` on the service method, not on the HTTP client.',
      },
    ],
    seeAlso: [{ label: 'Web', to: '/web' }],
  },
];
