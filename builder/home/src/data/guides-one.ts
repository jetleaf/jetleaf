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
      {
        id: 'http',
        title: 'Assert over HTTP',
        body: [
          'Once the context is up, call the endpoint like a client would and assert the status, headers and body.',
        ],
        code: {
          filename: 'test/article_api_test.dart',
          code: `final client = HttpClient();
final request = await client.getUrl(uri.resolve('/api/articles'));
final response = await request.close();

expect(response.statusCode, 200);`,
        },
      },
      {
        id: 'profiles',
        title: 'Test profiles',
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
        id: 'ci',
        title: 'In CI',
        body: [
          'Generate test metadata, then run the suite with the production compiler.',
        ],
        code: {
          filename: 'terminal',
          language: 'bash',
          code: `jl build --test
dart test`,
        },
        note: 'If you use `jl test`, start `jl dev` first.',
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
      {
        id: 'args',
        title: 'Read the arguments',
        body: [
          'The runner receives the arguments after the executable name. Validate them before doing work and fail with a useful message.',
        ],
        code: {
          filename: 'lib/report_service.dart',
          code: `Future<void> generate(List<String> args) async {
  if (args.isEmpty) {
    throw ArgumentError('Usage: my_tool <file> [--dry-run]');
  }

  final dryRun = args.contains('--dry-run');
  // ...
}`,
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
      {
        id: 'client',
        title: 'Bring a client',
        body: [
          'The dialect renders SQL; the client executes it. Register a DatabaseClient or ConnectionPool from the driver you use, such as a package client for PostgreSQL, MySQL or SQLite. Jetleaf does not ship one.',
        ],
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
      {
        id: 'storage',
        title: 'Use shared storage in production',
        body: [
          'The default cache and rate-limit storage live in the process. With more than one instance, back them with a shared store such as Redis through the configurer hooks.',
        ],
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
        id: 'data',
        title: 'Pass the data',
        body: [
          'The model you give the view is a map of names to values. Keep it flat, and let the template do presentation only. Business decisions belong in the controller or service.',
        ],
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
    ],
    seeAlso: [{ label: 'Web', to: '/web' }],
  },
  {
    slug: 'scheduling-tasks',
    title: 'Scheduling tasks',
    desc: 'Enable scheduling and run a method every five seconds with @Scheduled.',
    tags: ['Scheduling'],
    time: '15m',
    level: 'Beginner',
    sections: [
      {
        id: 'build',
        title: 'What you will build',
        body: [
          'An application that prints the current time every five seconds with `@Scheduled`. It runs as a CLI application, so no web server is involved.',
        ],
      },
      {
        id: 'enable',
        title: 'Enable scheduling',
        body: [
          'Scheduling is not on by default. Annotate the application class with `@EnableScheduling()`. The scheduler starts with the context, in a web service or a CLI app alike.',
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
          'Add a service with one method annotated with `@Scheduled`. The method can be synchronous or return a `Future`.',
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
